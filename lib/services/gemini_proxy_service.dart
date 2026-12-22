import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class GeminiProxyService {
  // 替換成你在方法 1 部署完成後拿到的 Worker 網址（結尾不要加斜線）
  static const String _workerBaseUrl =
      'https://foreign-diet-gemini-proxy.c414tw.workers.dev';

  static Future<http.Response> generateContent({
    required String model,
    required Map<String, dynamic> requestBody,
    int timeoutSec = 60, // 略長於 Worker 的 55 秒上游逾時
  }) async {
    final User? user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('請先登入 Google 帳號後再使用 AI 功能');
    }

    final Uri url = Uri.parse(
      '$_workerBaseUrl/v1beta/models/$model:generateContent',
    );

    Future<http.Response> send(String idToken) {
      return http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $idToken',
            },
            body: jsonEncode(requestBody),
          )
          .timeout(Duration(seconds: timeoutSec));
    }

    String? idToken = await user.getIdToken();
    if (idToken == null || idToken.isEmpty) {
      throw Exception('無法取得登入憑證，請重新登入');
    }

    http.Response response = await send(idToken);

    // 若 Token 剛好過期（401），強制重新取得一次 Token 再重試
    if (response.statusCode == 401) {
      idToken = await user.getIdToken(true);
      if (idToken != null && idToken.isNotEmpty) {
        response = await send(idToken);
      }
    }

    return response;
  }
}