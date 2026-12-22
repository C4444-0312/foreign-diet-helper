const GOOGLE_JWKS_URL =
  'https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com';

const ALLOWED_MODELS = new Set([
  'gemini-3.5-flash-lite',
  'gemini-3.1-flash-lite',
  'gemini-2.5-flash-lite',
]);

const ALLOWED_PAYLOAD_KEYS = [
  'contents',
  'system_instruction',
  'generationConfig',
  'safetySettings',
];

const MODEL_PATH_REGEX = /^\/v1beta\/models\/([a-zA-Z0-9._-]+):generateContent$/;
const LOCALHOST_ORIGIN_REGEX = /^https?:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

const MAX_BODY_BYTES = 10 * 1024 * 1024; // 10 MB（容納 Base64 菜單圖片）
const MAX_TOKEN_LENGTH = 4096;
const MAX_OUTPUT_TOKENS = 8192;
const CLOCK_SKEW_SEC = 30;
const UPSTREAM_TIMEOUT_MS = 55_000;
const JWKS_REFETCH_COOLDOWN_MS = 60_000;

const textEncoder = new TextEncoder();
const textDecoder = new TextDecoder();

// 模組層級快取（同一個 Worker Isolate 內重用已匯入的 CryptoKey）
let jwksCache = {
  keys: new Map(),
  expiresAt: 0,
  lastFetchedAt: 0,
};

export default {
  async fetch(request, env) {
    // 1. 處理 CORS 預檢請求（給 Flutter Web 使用）
    if (request.method === 'OPTIONS') {
      return handleCorsPreflight(request, env);
    }

    const corsHeaders = getCorsHeaders(request, env);

    // 2. 檢查必要環境設定是否存在
    if (!env.GEMINI_API_KEY || !env.FIREBASE_PROJECT_ID || !env.GEMINI_RATE_LIMITER) {
      console.error('Worker 缺少必要 Secret、環境變數或 Rate Limiting Binding');
      return jsonResponse({ error: 'Server configuration error' }, 500, corsHeaders);
    }

    // 3. 限制 HTTP 方法與路徑（模型白名單）
    if (request.method !== 'POST') {
      return jsonResponse({ error: 'Method not allowed' }, 405, corsHeaders);
    }

    const url = new URL(request.url);
    const pathMatch = MODEL_PATH_REGEX.exec(url.pathname);
    if (!pathMatch) {
      return jsonResponse({ error: 'Not found' }, 404, corsHeaders);
    }

    const model = pathMatch[1];
    if (!ALLOWED_MODELS.has(model)) {
      return jsonResponse({ error: 'Model not allowed' }, 403, corsHeaders);
    }

    // 4. 驗證 Firebase ID Token
    const authHeader = request.headers.get('Authorization') || '';
    const bearerMatch = /^Bearer\s+([^\s]+)$/i.exec(authHeader);
    if (!bearerMatch) {
      return jsonResponse({ error: 'Missing Authorization Bearer token' }, 401, corsHeaders);
    }

    const idToken = bearerMatch[1];
    if (idToken.length > MAX_TOKEN_LENGTH) {
      return jsonResponse({ error: 'Invalid token' }, 401, corsHeaders);
    }

    let uid;
    try {
      uid = await verifyFirebaseIdToken(idToken, env.FIREBASE_PROJECT_ID);
    } catch (err) {
      console.error('JWKS verification unavailable:', err?.name || 'Error');
      return jsonResponse({ error: 'Auth verification temporarily unavailable' }, 503, corsHeaders);
    }

    if (!uid) {
      return jsonResponse({ error: 'Invalid or expired token' }, 401, corsHeaders);
    }

    // 5. 依使用者 UID 限流（Cloudflare 原生 Rate Limiting 為各節點近似計數）
    const { success: withinLimit } = await env.GEMINI_RATE_LIMITER.limit({
      key: `uid:${uid}`,
    });
    if (!withinLimit) {
      return jsonResponse(
        { error: 'Rate limit exceeded. Please try again shortly.' },
        429,
        {
          ...corsHeaders,
          'Retry-After': '60',
        }
      );
    }

    // 6. 檢查請求大小並解析、過濾 JSON 欄位
    const contentLengthHeader = request.headers.get('Content-Length');
    if (contentLengthHeader) {
      const contentLength = Number(contentLengthHeader);
      if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
        return jsonResponse({ error: 'Payload too large' }, 413, corsHeaders);
      }
    }

    let bodyBuffer;
    try {
      bodyBuffer = await request.arrayBuffer();
    } catch {
      return jsonResponse({ error: 'Failed to read request body' }, 400, corsHeaders);
    }

    if (bodyBuffer.byteLength === 0) {
      return jsonResponse({ error: 'Empty request body' }, 400, corsHeaders);
    }
    if (bodyBuffer.byteLength > MAX_BODY_BYTES) {
      return jsonResponse({ error: 'Payload too large' }, 413, corsHeaders);
    }

    let parsedBody;
    try {
      parsedBody = JSON.parse(textDecoder.decode(bodyBuffer));
    } catch {
      return jsonResponse({ error: 'Invalid JSON body' }, 400, corsHeaders);
    }

    const sanitizedBody = sanitizeGeminiPayload(parsedBody);
    if (!sanitizedBody) {
      return jsonResponse({ error: 'Invalid Gemini payload' }, 400, corsHeaders);
    }

    // 7. 代理轉發給 Gemini API（金鑰放在 Header，不放在 URL Query）
    const geminiUrl = `https://generativelanguage.googleapis.com/v1beta/models/${encodeURIComponent(model)}:generateContent`;

    let upstreamRes;
    try {
      upstreamRes = await fetch(geminiUrl, {
        method: 'POST',
        headers: {
          'Content-Type': 'application/json',
          'x-goog-api-key': env.GEMINI_API_KEY,
        },
        body: JSON.stringify(sanitizedBody),
        signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
      });
    } catch (err) {
      const isTimeout = err?.name === 'TimeoutError' || err?.name === 'AbortError';
      return jsonResponse(
        { error: isTimeout ? 'Upstream request timed out' : 'Upstream request failed' },
        isTimeout ? 504 : 502,
        corsHeaders
      );
    }

    // 8. 處理回應：保留 HTTP 狀態碼（讓 Flutter 原本的 503 重試機制繼續運作），過濾敏感錯誤
    if (!upstreamRes.ok) {
      console.error('Gemini upstream error status:', upstreamRes.status);
      const status = upstreamRes.status;
      let message = 'Gemini request failed';
      if (status === 429) message = 'AI service quota exceeded, please retry later';
      if (status === 503) message = 'AI service temporarily overloaded';
      if (status === 400) message = 'Bad request sent to AI service';

      return jsonResponse({ error: message }, status, corsHeaders);
    }

    const upstreamText = await upstreamRes.text();
    if (upstreamText.includes(env.GEMINI_API_KEY)) {
      console.error('Blocked response containing secret value');
      return jsonResponse({ error: 'Internal server error' }, 500, corsHeaders);
    }

    return new Response(upstreamText, {
      status: upstreamRes.status,
      headers: {
        ...corsHeaders,
        'Content-Type': 'application/json; charset=utf-8',
      },
    });
  },
};

// ==================== 🔐 Firebase ID Token 驗證 ====================

async function verifyFirebaseIdToken(token, projectId) {
  const parts = token.split('.');
  if (parts.length !== 3) return null;

  const [headerB64, payloadB64, signatureB64] = parts;

  let header;
  let payload;
  let signatureBytes;
  try {
    header = JSON.parse(textDecoder.decode(base64UrlToUint8Array(headerB64)));
    payload = JSON.parse(textDecoder.decode(base64UrlToUint8Array(payloadB64)));
    signatureBytes = base64UrlToUint8Array(signatureB64);
  } catch {
    return null;
  }

  if (!header || typeof header !== 'object' || !payload || typeof payload !== 'object') {
    return null;
  }
  if (header.alg !== 'RS256' || typeof header.kid !== 'string' || !header.kid) {
    return null;
  }

  let keys = await getGoogleJwks(false);
  let cryptoKey = keys.get(header.kid);

  // 若找不到 kid，可能是 Google 剛輪替公鑰，嘗試強制重抓一次（有 60 秒冷卻）
  if (!cryptoKey) {
    keys = await getGoogleJwks(true);
    cryptoKey = keys.get(header.kid);
  }
  if (!cryptoKey) return null;

  // 先驗證 RS256 簽章，通過後才信任 payload 內的欄位
  const signedData = textEncoder.encode(`${headerB64}.${payloadB64}`);
  const isValidSignature = await crypto.subtle.verify(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    signatureBytes,
    signedData
  );
  if (!isValidSignature) return null;

  const nowSec = Math.floor(Date.now() / 1000);
  const expectedIssuer = `https://securetoken.google.com/${projectId}`;

  if (payload.aud !== projectId) return null;
  if (payload.iss !== expectedIssuer) return null;
  if (typeof payload.sub !== 'string' || payload.sub.length === 0 || payload.sub.length > 128) {
    return null;
  }
  if (typeof payload.exp !== 'number' || payload.exp <= nowSec) return null;
  if (typeof payload.iat !== 'number' || payload.iat > nowSec + CLOCK_SKEW_SEC) return null;
  if (typeof payload.auth_time !== 'number' || payload.auth_time > nowSec + CLOCK_SKEW_SEC) {
    return null;
  }

  return payload.sub;
}

async function getGoogleJwks(forceRefresh) {
  const now = Date.now();
  const hasCache = jwksCache.keys.size > 0;

  if (!forceRefresh && hasCache && now < jwksCache.expiresAt) {
    return jwksCache.keys;
  }
  if (forceRefresh && hasCache && now - jwksCache.lastFetchedAt < JWKS_REFETCH_COOLDOWN_MS) {
    return jwksCache.keys;
  }

  try {
    const res = await fetch(GOOGLE_JWKS_URL);
    if (!res.ok) {
      throw new Error(`Failed to fetch JWKS: ${res.status}`);
    }

    const data = await res.json();
    const jwkList = Array.isArray(data?.keys) ? data.keys : [];
    const importedKeys = new Map();

    for (const jwk of jwkList) {
      if (
        jwk &&
        jwk.kty === 'RSA' &&
        typeof jwk.kid === 'string' &&
        (!jwk.use || jwk.use === 'sig')
      ) {
        const key = await crypto.subtle.importKey(
          'jwk',
          jwk,
          { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
          false,
          ['verify']
        );
        importedKeys.set(jwk.kid, key);
      }
    }

    if (importedKeys.size === 0) {
      throw new Error('No usable RSA keys in JWKS response');
    }

    const cacheControl = res.headers.get('Cache-Control') || '';
    const maxAgeMatch = /max-age=(\d+)/i.exec(cacheControl);
    const rawMaxAgeSec = maxAgeMatch ? Number(maxAgeMatch[1]) : 3600;
    const clampedMaxAgeSec = Math.min(Math.max(rawMaxAgeSec, 300), 21600);

    jwksCache = {
      keys: importedKeys,
      expiresAt: now + clampedMaxAgeSec * 1000,
      lastFetchedAt: now,
    };

    return importedKeys;
  } catch (err) {
    // 若暫時抓不到新公鑰但手上有舊快取，先沿用舊快取避免整站癱瘓
    if (hasCache) {
      return jwksCache.keys;
    }
    throw err;
  }
}

function base64UrlToUint8Array(input) {
  const base64 = input.replace(/-/g, '+').replace(/_/g, '/');
  const remainder = base64.length % 4;
  if (remainder === 1) throw new Error('Invalid base64url length');
  const padded = remainder === 0 ? base64 : base64 + '='.repeat(4 - remainder);
  const binary = atob(padded);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

// ==================== 🛡️ Payload 清理與工具函式 ====================

function sanitizeGeminiPayload(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) return null;
  if (!Array.isArray(body.contents) || body.contents.length === 0) return null;

  const sanitized = {};
  for (const key of ALLOWED_PAYLOAD_KEYS) {
    if (Object.hasOwn(body, key) && body[key] !== undefined) {
      sanitized[key] = body[key];
    }
  }

  if (
    sanitized.generationConfig &&
    typeof sanitized.generationConfig === 'object' &&
    !Array.isArray(sanitized.generationConfig)
  ) {
    const config = { ...sanitized.generationConfig };
    if (config.maxOutputTokens !== undefined) {
      if (typeof config.maxOutputTokens !== 'number' || !Number.isFinite(config.maxOutputTokens)) {
        delete config.maxOutputTokens;
      } else {
        config.maxOutputTokens = Math.min(
          Math.max(Math.floor(config.maxOutputTokens), 1),
          MAX_OUTPUT_TOKENS
        );
      }
    }
    sanitized.generationConfig = config;
  }

  return sanitized;
}

function getCorsHeaders(request, env) {
  const origin = request.headers.get('Origin');
  if (!origin) return {};

  const allowedList = (env.ALLOWED_ORIGINS || '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);

  const allowLocalhost = env.ALLOW_LOCALHOST_CORS === 'true';
  const isAllowed =
    allowedList.includes(origin) ||
    (allowLocalhost && LOCALHOST_ORIGIN_REGEX.test(origin));

  if (!isAllowed) return {};

  return {
    'Access-Control-Allow-Origin': origin,
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization',
    'Access-Control-Expose-Headers': 'Retry-After',
    'Access-Control-Max-Age': '86400',
    Vary: 'Origin',
  };
}

function handleCorsPreflight(request, env) {
  const corsHeaders = getCorsHeaders(request, env);
  if (!corsHeaders['Access-Control-Allow-Origin']) {
    return new Response(null, { status: 403 });
  }
  return new Response(null, { status: 204, headers: corsHeaders });
}

function jsonResponse(body, status, extraHeaders = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      ...extraHeaders,
      'Content-Type': 'application/json; charset=utf-8',
    },
  });
}