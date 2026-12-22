import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/gemini_proxy_service.dart';
import '../utils/language_helper.dart';

typedef _JsonMap = Map<String, dynamic>;
typedef _IngredientLookup = Map<String, _JsonMap>;

class AiFoodAdviserScreen extends StatefulWidget {
  final List<String>? scannedDishes;
  final Map<String, bool>? dishInDatabase;
  final Map<String, List<dynamic>>? databaseDishIngredients;
  final VoidCallback? onAnalysisClear;
  final VoidCallback? onBackPressed;

  const AiFoodAdviserScreen({
    super.key,
    this.scannedDishes,
    this.dishInDatabase,
    this.databaseDishIngredients,
    this.onAnalysisClear,
    this.onBackPressed,
  });

  @override
  State<AiFoodAdviserScreen> createState() => _AiFoodAdviserScreenState();
}

class _AiFoodAdviserScreenState extends State<AiFoodAdviserScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _chatFocusNode = FocusNode();

  String _currentLanguage = 'English';
  _JsonMap _localizedStrings = {};

  bool _isAnalyzing = false;
  final List<_JsonMap> _messages = [];

  final List<String> _cachedFavorites = [];
  final List<String> _cachedHated = [];

  static const List<String> _candidateModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-2.5-flash-lite',
  ];

  @override
  void initState() {
    super.initState();
    _loadTranslations().then((_) {
      if (!mounted) return;
      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        _runMenuAnalysis();
      } else {
        setState(() {
          _messages.add({
            "text": _t('welcome_msg'),
            "isUser": false,
          });
        });
        _preloadUserPreferences();
      }
    });
  }

  @override
  void didUpdateWidget(covariant AiFoodAdviserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scannedDishes != null &&
        widget.scannedDishes!.isNotEmpty &&
        widget.scannedDishes != oldWidget.scannedDishes) {
      _runMenuAnalysis();
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _chatFocusNode.dispose();
    super.dispose();
  }

  Future<void> _loadTranslations() async {
    final prefs = await SharedPreferences.getInstance();
    _currentLanguage = prefs.getString('user_language') ?? 'English';
    if (!mounted) return;
    try {
      final String jsonContent = await DefaultAssetBundle.of(
        context,
      ).loadString('assets/lang/translations.json');
      final _JsonMap totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入 AI 特助頁翻譯失敗: $e");
    }
  }

  String _t(String key) => _localizedStrings[key] ?? key;

  Future<String> _callGeminiApi(
    _JsonMap requestBody, {
    int timeoutSec = 35,
  }) async {
    String lastErrorMessage = '';

    for (String model in _candidateModels) {
      for (int retry = 0; retry <= 2; retry++) {
        late final int statusCode;
        late final String rawBody;
        late final List<int> bodyBytes;
        late final String? retryAfter;

        try {
          final response = await GeminiProxyService.generateContent(
            model: model,
            requestBody: requestBody,
            timeoutSec: timeoutSec,
          );
          statusCode = response.statusCode;
          rawBody = response.body;
          bodyBytes = response.bodyBytes;
          retryAfter = response.headers['retry-after'];
        } catch (e) {
          // 登入狀態錯誤直接中止，避免無效重複重試
          if (e is FirebaseAuthException ||
              e.toString().contains('請先登入') ||
              e.toString().contains('無法取得登入憑證')) {
            rethrow;
          }
          lastErrorMessage = e.toString();
          await Future.delayed(const Duration(milliseconds: 1000));
          continue;
        }

        if (statusCode == 200) {
          final _JsonMap data = jsonDecode(utf8.decode(bodyBytes));
          final candidates = data['candidates'] as List<dynamic>?;
          if (candidates != null && candidates.isNotEmpty) {
            final text = candidates[0]['content']?['parts']?[0]?['text'];
            if (text != null) return text.toString().trim();
          }
          throw Exception("AI 未能產出有效文字");
        }

        if (statusCode == 503) {
          debugPrint(
            "⚠️ 模型 $model 遇到 503 負載過高，等待 ${2000 * (retry + 1)}ms 後重試...",
          );
          await Future.delayed(Duration(milliseconds: 2000 * (retry + 1)));
          continue;
        }

        // 401、413 與 Worker 端 UID 限流（帶 Retry-After）換模型也不會成功，直接中止
        if (statusCode == 401) {
          throw Exception("登入憑證已失效，請重新登入後再試");
        }
        if (statusCode == 413) {
          throw Exception("請求資料過大，請精簡後再試");
        }
        if (statusCode == 429 &&
            (retryAfter != null || rawBody.contains('Rate limit exceeded'))) {
          throw Exception("操作過於頻繁，請稍候再試");
        }

        lastErrorMessage = "$statusCode -$rawBody";
        break;
      }
    }
    throw Exception("所有候選模型連線失敗: $lastErrorMessage");
  }

  Future<_IngredientLookup> _fetchUserPreferences() async {
    final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final ingSnapshot =
        await FirebaseFirestore.instance.collection('ingredient').get();
    final Map<String, _JsonMap> ingredientLookup = {
      for (var doc in ingSnapshot.docs) doc.id: doc.data(),
    };

    _cachedFavorites.clear();
    _cachedHated.clear();

    if (uid.isEmpty) return ingredientLookup;

    final prefSnapshot = await FirebaseFirestore.instance
        .collection('user_preference')
        .where('user_id', isEqualTo: uid)
        .limit(1)
        .get();

    if (prefSnapshot.docs.isNotEmpty) {
      final data = prefSnapshot.docs.first.data();
      final List<dynamic> favIds = data['favorite'] ?? [];
      final List<dynamic> hatedIds = data['hated'] ?? [];

      for (var ingId in favIds) {
        final idStr = ingId.toString();
        if (ingredientLookup.containsKey(idStr)) {
          _cachedFavorites.add(
            LanguageHelper.getIngredientName(
              ingredientLookup[idStr]!,
              _currentLanguage,
            ),
          );
        }
      }

      for (var ingId in hatedIds) {
        final idStr = ingId.toString();
        if (ingredientLookup.containsKey(idStr)) {
          _cachedHated.add(
            LanguageHelper.getIngredientName(
              ingredientLookup[idStr]!,
              _currentLanguage,
            ),
          );
        }
      }
    }

    return ingredientLookup;
  }

  Future<void> _preloadUserPreferences() async {
    try {
      await _fetchUserPreferences();
    } catch (e) {
      debugPrint("預載偏好失敗: $e");
    }
  }

  // ==================== 🧠 核心 1: 菜單掃描分析邏輯 ====================
  Future<void> _runMenuAnalysis() async {
    setState(() {
      _isAnalyzing = true;
    });
    widget.onAnalysisClear?.call();

    try {
      final Map<String, _JsonMap> ingredientLookup =
          await _fetchUserPreferences();

      final List<String> dishesPromptList = [];
      for (var dish in widget.scannedDishes!) {
        final bool inDb = widget.dishInDatabase?[dish] ?? false;
        if (inDb) {
          final List<dynamic> dbIngIds =
              widget.databaseDishIngredients?[dish] ?? [];
          final List<String> ingNames = dbIngIds
              .map<String>((ingId) {
                if (ingId is String && ingredientLookup.containsKey(ingId)) {
                  return LanguageHelper.getIngredientName(
                    ingredientLookup[ingId]!,
                    _currentLanguage,
                  );
                } else if (ingId is _JsonMap) {
                  return LanguageHelper.getIngredientName(
                    ingId,
                    _currentLanguage,
                  );
                }
                return ingId.toString();
              })
              .where((name) => name.isNotEmpty)
              .toList();

          dishesPromptList.add(
            '- "$dish" (Verified in Database. Exact ingredients: ${ingNames.join(', ')})',
          );
        } else {
          dishesPromptList.add(
            '- "$dish" (NOT in Database. Predict standard ingredients)',
          );
        }
      }

      final int totalDishesCount = widget.scannedDishes!.length;
      final String prompt = """
You are an AI Dining Assistant. The user's interface language is "$_currentLanguage".
The user has the following food preferences:
- Favorite Ingredients: ${_cachedFavorites.isEmpty ? 'None' : _cachedFavorites.join(', ')}
- Hated Ingredients: ${_cachedHated.isEmpty ? 'None' : _cachedHated.join(', ')}

Please evaluate ALL $totalDishesCount dishes below based ONLY on the user's taste and favorite/hated food preferences:${dishesPromptList.join('\n')}

Strict Instructions:
1. COMPLETENESS (CRITICAL): There are exactly $totalDishesCount dishes in the input list. Your "recommendations" array MUST contain ALL $totalDishesCount dishes in the EXACT SAME ORDER (from first to last). NEVER skip, merge, or truncate any dish. Keep each "ingredients_summary" concise (5-8 words max) so all $totalDishesCount items fit cleanly.
2. STRICT SAFETY GUARDRAIL: Focus strictly on culinary match, flavor profiles, and preference compatibility. NEVER guarantee that any dish is 100% safe, allergen-free, or completely free of a hated ingredient, and NEVER use reassuring phrases like "安心享用", "放心吃", "完全沒問題", "已排除所有...", or "保證不含...". Unverified dishes are only estimates, and actual recipes, sauces, fried batters, creamers, or shared equipment may vary.
3. HONEST INGREDIENT GROUNDING: Only mention the user's favorite ingredients if they are verified in the database or genuinely standard for that dish. NEVER invent or force favorite ingredients (e.g., garlic, rice wine) onto unrelated dishes.
4. Match Percentage (0-100%, MUST align with UI colors):
   - 90-100%: Contains NO hated ingredients AND includes one or more favorite ingredients.
   - 60-89%: Neutral match — contains NO hated ingredients (even if it contains no favorite ingredients, e.g., plain tea or fruit tea, keep the score >= 60).
   - 0-49%: Contains or likely contains any hated ingredient (including common hidden ingredients such as milk/butter/creamer in bread, fried batter, creamy sauces, or milk tea, and wheat in noodles or soy sauce).
5. Ingredients Summary: Briefly list key ingredients in "$_currentLanguage".
6. Warning message: If "match_percentage" is below 50 (contains or likely contains a hated ingredient), state so politely in "$_currentLanguage" (e.g., 'Contains Peanuts' or 'May contain Milk'). If "match_percentage" is 60 or above, MUST return an empty string "".

Output exact JSON schema (all text values MUST be in "$_currentLanguage"):
{
  "analysis_intro": "2-sentence menu overview in $_currentLanguage based on likes/dislikes, briefly noting that actual ingredients may vary and should be confirmed with staff without making safety guarantees.",
  "recommendations": [
    {"dish_name": "Exact dish name with letter code", "match_percentage": 95, "ingredients_summary": "Short ingredients list", "warning_msg": ""}
  ]
}
""";

      final String rawJsonText = await _callGeminiApi({
        "contents": [
          {
            "parts": [
              {"text": prompt},
            ],
          },
        ],
        "generationConfig": {
          "maxOutputTokens": 8192,
          "thinkingConfig": {"thinkingBudget": 0},
          "responseMimeType": "application/json",
          "responseSchema": {
            "type": "OBJECT",
            "properties": {
              "analysis_intro": {"type": "STRING"},
              "recommendations": {
                "type": "ARRAY",
                "items": {
                  "type": "OBJECT",
                  "properties": {
                    "dish_name": {"type": "STRING"},
                    "match_percentage": {"type": "INTEGER"},
                    "ingredients_summary": {"type": "STRING"},
                    "warning_msg": {"type": "STRING"},
                  },
                  "required": [
                    "dish_name",
                    "match_percentage",
                    "ingredients_summary",
                    "warning_msg",
                  ],
                },
              },
            },
            "required": ["analysis_intro", "recommendations"],
          },
        },
      }, timeoutSec: 60);

      String cleanedJson = rawJsonText;
      if (cleanedJson.startsWith("```")) {
        cleanedJson = cleanedJson.replaceAll(RegExp(r'^```json\s*|```$'), '');
      }

      final _JsonMap parsedResult = jsonDecode(cleanedJson.trim());

      final String rawIntro =
          (parsedResult['analysis_intro'] ?? '').toString().trim();
      final String letterHint = _t('ask_dish_by_letter_hint');
      final String fullIntro =
          rawIntro.isNotEmpty ? "$rawIntro\n\n$letterHint" : letterHint;

      if (mounted) {
        final List<dynamic> recs = parsedResult['recommendations'] ?? [];
        setState(() {
          _messages.add({
            "text":
                "Please analyze this scanned menu for me based on my food preferences.",
            "isUser": true,
          });
          _messages.add({
            "text": fullIntro,
            "isUser": false,
            "isAnalysis": true,
            "recommendations": recs,
          });
          // 每道菜拆為獨立項目，讓 ListView.builder 動態虛擬化回收
          for (var rec in recs) {
            _messages.add({
              "isDishCard": true,
              "rec": rec,
            });
          }
        });
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint("❌ AI 菜單分析失敗: $e");
      if (mounted) {
        final String msg = e.toString().replaceFirst('Exception: ', '');
        final bool isKnownUserMsg =
            msg.contains('請先登入') ||
            msg.contains('登入憑證') ||
            msg.contains('操作過於頻繁') ||
            msg.contains('請求資料過大');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "${_t('analysis_failed')}: ${isKnownUserMsg ? msg : '伺服器目前繁忙，請稍後再試。'}",
            ),
            backgroundColor: const Color(0xFFD33925),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }

  // ==================== 🧠 核心 2: 手動多輪對話 ====================
  Future<void> _runManualChatAnalysis(String userText) async {
    if (_cachedFavorites.isEmpty && _cachedHated.isEmpty) {
      await _preloadUserPreferences();
    }

    try {
      Map<String, _JsonMap> ingredientLookup = {};
      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        final ingSnap =
            await FirebaseFirestore.instance.collection('ingredient').get();
        for (var doc in ingSnap.docs) {
          ingredientLookup[doc.id] = doc.data();
        }
      }

      final StringBuffer systemContext = StringBuffer();
      systemContext.writeln(
        'You are an AI Food Advisor. The user\'s interface language is "$_currentLanguage".',
      );
      systemContext.writeln('User Preferences:');
      systemContext.writeln(
        '- Favorites: ${_cachedFavorites.isEmpty ? 'None' : _cachedFavorites.join(', ')}',
      );
      systemContext.writeln(
        '- Hated Ingredients: ${_cachedHated.isEmpty ? 'None' : _cachedHated.join(', ')}',
      );

      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        systemContext.writeln('\nCURRENT SCANNED MENU DISHES:');
        for (var dish in widget.scannedDishes!) {
          final bool inDb = widget.dishInDatabase?[dish] ?? false;
          if (inDb) {
            final List<dynamic> dbIngs =
                widget.databaseDishIngredients?[dish] ?? [];
            final List<String> ingNames = dbIngs
                .map<String>((e) {
                  if (e is String && ingredientLookup.containsKey(e)) {
                    return LanguageHelper.getIngredientName(
                      ingredientLookup[e]!,
                      _currentLanguage,
                    );
                  } else if (e is _JsonMap) {
                    return LanguageHelper.getIngredientName(
                      e,
                      _currentLanguage,
                    );
                  }
                  return e.toString();
                })
                .where((name) => name.isNotEmpty)
                .toList();

            systemContext.writeln(
              '- "$dish": Verified ingredients = ${ingNames.join(', ')}',
            );
          } else {
            systemContext.writeln(
              '- "$dish": (Not in DB, predict standard ingredients)',
            );
          }
        }
      }

      systemContext.writeln('''
STRICT INSTRUCTIONS:
1. STRICT ALLERGY / SAFETY GUARDRAIL: Under NO circumstances should you mention "allergies", "allergic reactions", "medical safety", or state that a dish is "100% safe to eat/order without worry" (because restaurant preparation may vary). Base all feedback purely on user taste preferences (likes, dislikes, flavors, portion, texture).
2. RELEVANCE: If the query is not related to food, cooking, nutrition, or dining, politely refuse in "$_currentLanguage".
3. CONTEXT MEMORY: Use scanned dishes & history to answer follow-up questions accurately.
4. Always respond in "$_currentLanguage".
5. Output plain text under 3-4 sentences.
''');

      final List<_JsonMap> apiContents = [];
      for (var msg in _messages) {
        if (msg['isDishCard'] == true) continue;

        final String role = (msg['isUser'] == true) ? 'user' : 'model';

        if (msg['isAnalysis'] == true) {
          final StringBuffer analysisText = StringBuffer();
          analysisText.writeln(msg['text'] ?? '');
          final recs = msg['recommendations'] as List<dynamic>? ?? [];
          for (var r in recs) {
            analysisText.writeln(
              '- ${r['dish_name']}: ${r['match_percentage']}%, ${r['ingredients_summary']}, Warning: ${r['warning_msg']}',
            );
          }
          apiContents.add({
            "role": role,
            "parts": [
              {"text": analysisText.toString()},
            ],
          });
        } else {
          apiContents.add({
            "role": role,
            "parts": [
              {"text": msg['text'] ?? ''},
            ],
          });
        }
      }

      final String replyText = await _callGeminiApi({
        "system_instruction": {
          "parts": [
            {"text": systemContext.toString()},
          ],
        },
        "contents": apiContents,
      }, timeoutSec: 30);

      if (mounted) {
        setState(() {
          _messages.add({
            "text": replyText.trim(),
            "isUser": false,
          });
        });
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint("❌ AI 手動回應失敗: $e");
      if (mounted) {
        final String raw = e.toString().replaceFirst('Exception: ', '');
        final bool isKnownUserMsg =
            raw.contains('請先登入') ||
            raw.contains('登入憑證') ||
            raw.contains('操作過於頻繁') ||
            raw.contains('請求資料過大');
        setState(() {
          _messages.add({
            "text": isKnownUserMsg
                ? raw
                : "Sorry, I encountered an error connecting to the AI advisor. Please try again.",
            "isUser": false,
          });
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAnalyzing = false;
        });
      }
    }
  }

  void _handleSendMessage() {
    if (_isAnalyzing) return;
    final String text = _messageController.text.trim();
    if (text.isEmpty) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _messages.add({"text": text, "isUser": true});
      _messageController.clear();
      _isAnalyzing = true;
    });
    _scrollToBottom();

    _runManualChatAnalysis(text);
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isModalMode = widget.scannedDishes != null;
    // 對應 HomeScreen 中預留給底部導航列的 83px 高度
    const double homeBottomDockHeight = 83.0;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      backgroundColor: const Color(0xFFFFFFFF),
      appBar: isModalMode
          ? AppBar(
              title: Text(
                _t('ai_advisor_title'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 19,
                ),
              ),
              centerTitle: true,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              elevation: 0.5,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () {
                  if (widget.onBackPressed != null) {
                    widget.onBackPressed!();
                  } else {
                    Navigator.maybePop(context);
                  }
                },
              ),
            )
          : null,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(255, 251, 242, 1),
              Color.fromRGBO(224, 250, 246, 0.8),
              Color.fromRGBO(255, 201, 235, 0.5),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. 頂部標題（局部監聽鍵盤，不觸發整頁與列表重繪）
                Builder(
                  builder: (context) {
                    final bool isKeyboardOpen =
                        MediaQuery.viewInsetsOf(context).bottom > 0;
                    if (isModalMode || isKeyboardOpen) {
                      return const SizedBox(height: 6.0);
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 16.0),
                        Text(
                          _t('ai_advisor_title'),
                          style: const TextStyle(
                            fontFamily: 'Lexend Deca',
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF24252C),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                    );
                  },
                ),

                // 2. 聊天對話主框
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: const Color(0xFFC7B3FF).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Column(
                      children: [
                        Expanded(
                          child: _isAnalyzing && _messages.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const CircularProgressIndicator(
                                        color: Color(0xFF5F33E1),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        _t('ai_analyzing_hint'),
                                        style: const TextStyle(
                                          color: Colors.black54,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : RepaintBoundary(
                                  child: ListView.builder(
                                    controller: _scrollController,
                                    itemCount: _messages.length +
                                        (_isAnalyzing ? 1 : 0),
                                    itemBuilder: (context, index) {
                                      if (index == _messages.length) {
                                        return _buildChatBubble(
                                          "Thinking...",
                                          isUser: false,
                                        );
                                      }
                                      final msg = _messages[index];
                                      if (msg['isDishCard'] == true) {
                                        return _buildSingleDishCard(msg['rec']);
                                      }
                                      return _buildChatBubble(
                                        msg['text'] ?? '',
                                        isUser: msg['isUser'] == true,
                                      );
                                    },
                                  ),
                                ),
                        ),

                        // 3. 免責聲明（鍵盤開啟時隱藏，按返回鍵關閉鍵盤立即恢復）
                        Builder(
                          builder: (context) {
                            final bool isKeyboardOpen =
                                MediaQuery.viewInsetsOf(context).bottom > 0;
                            if (isKeyboardOpen) return const SizedBox.shrink();
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              margin: const EdgeInsets.only(top: 12, bottom: 4),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB)
                                    .withValues(alpha: 0.95),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFFEF3C7),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Icon(
                                    Icons.warning_amber_rounded,
                                    color: Color(0xFFD97706),
                                    size: 18,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      _t('disclaimer_watermark'),
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Color(0xFFB45309),
                                        fontWeight: FontWeight.w600,
                                        height: 1.4,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 8),

                        // 4. 底部訊息輸入框
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  focusNode: _chatFocusNode,
                                  controller: _messageController,
                                  enabled: !_isAnalyzing,
                                  onTapOutside: (_) => _chatFocusNode.unfocus(),
                                  style: const TextStyle(
                                    fontFamily: 'Lexend Deca',
                                    fontSize: 14,
                                  ),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    hintText: _t('ask_input_hint'),
                                    hintStyle: const TextStyle(
                                      color: Colors.grey,
                                      fontSize: 14,
                                    ),
                                  ),
                                  onSubmitted: _isAnalyzing
                                      ? null
                                      : (_) => _handleSendMessage(),
                                ),
                              ),
                              GestureDetector(
                                onTap:
                                    _isAnalyzing ? null : _handleSendMessage,
                                child: Icon(
                                  Icons.send_rounded,
                                  color: _isAnalyzing
                                      ? Colors.grey
                                      : const Color(0xFF5F33E1),
                                  size: 22,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // 5. 底部動態間距：扣除父層已預留的 83px，消除鍵盤上方白色斷層
                Builder(
                  builder: (context) {
                    final double keyboardHeight =
                        MediaQuery.viewInsetsOf(context).bottom;
                    final double bottomSafePadding =
                        MediaQuery.paddingOf(context).bottom;

                    if (keyboardHeight > 0) {
                      final double effectiveInset =
                          (keyboardHeight - homeBottomDockHeight)
                              .clamp(0.0, double.infinity);
                      return SizedBox(height: effectiveInset + 8.0);
                    }
                    return SizedBox(height: bottomSafePadding + 16.0);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChatBubble(String text, {required bool isUser}) {
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: isUser ? const Color(0xFF5F33E1) : const Color(0xFFEBE5FF),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: text == "Thinking..." && !isUser
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  color: Color(0xFF5F33E1),
                  strokeWidth: 2,
                ),
              )
            : Text(
                text,
                style: TextStyle(
                  fontFamily: 'Lexend Deca',
                  color: isUser ? Colors.white : const Color(0xFF24252C),
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
      ),
    );
  }

  Widget _buildSingleDishCard(dynamic rec) {
    final String dishName = (rec['dish_name'] ?? '').toString().trim();
    final int matchPercentage = rec['match_percentage'] ?? 0;
    final String ingredients =
        (rec['ingredients_summary'] ?? '').toString().trim();
    final String warning = (rec['warning_msg'] ?? '').toString().trim();

    Color cardBg;
    Color titleColor;
    Color descColor;
    Color badgeColor;

    if (warning.isNotEmpty || matchPercentage < 60) {
      cardBg = const Color(0xFFFFF1F0);
      titleColor = const Color(0xFFA8071A);
      descColor = const Color(0xFFCF1322);
      badgeColor = const Color(0xFFF5222D);
    } else if (matchPercentage >= 90) {
      cardBg = const Color(0xFFECFDF5);
      titleColor = const Color(0xFF065F46);
      descColor = const Color(0xFF059669);
      badgeColor = const Color(0xFF10B981);
    } else {
      cardBg = const Color(0xFFFFFBEB);
      titleColor = const Color(0xFF92400E);
      descColor = const Color(0xFFB4540A);
      badgeColor = const Color(0xFFF59E0B);
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: badgeColor.withValues(alpha: 0.15)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  dishName,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  "$matchPercentage% Match",
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            ingredients,
            style: TextStyle(fontSize: 13, color: descColor, height: 1.4),
          ),
          if (warning.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFE02424),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      warning,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}