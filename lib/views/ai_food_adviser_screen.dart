import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'menu_scanner_screen.dart'; // 🌟 引入以讀取共享的 geminiApiKey

class AiFoodAdviserScreen extends StatefulWidget {
  // 🌟 新增三個參數接收從相機掃描傳遞過來的菜色資料
  final List<String>? scannedDishes;
  final Map<String, bool>? dishInDatabase;
  final Map<String, List<dynamic>>? databaseDishIngredients;

  const AiFoodAdviserScreen({
    super.key,
    this.scannedDishes,
    this.dishInDatabase,
    this.databaseDishIngredients,
  });

  @override
  State<AiFoodAdviserScreen> createState() => _AiFoodAdviserScreenState();
}

class _AiFoodAdviserScreenState extends State<AiFoodAdviserScreen> {
  final TextEditingController _messageController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  // 🌟 多國語系核心變數
  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  bool _isAnalyzing = false;
  List<Map<String, dynamic>> _messages = [];

  @override
  void initState() {
    super.initState();
    _loadTranslations().then((_) {
      // 🌟 如果是從相機帶著資料跳轉過來的，自動觸發「AI 混合交叉分析大比對」！
      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        _runMenuAnalysis();
      } else {
        // 預設歡迎氣泡
        setState(() {
          _messages.add({
            "text": "Hello! I am your AI Food Advisor. Ask me anything about Taiwanese dishes, ingredients, or food safety!",
            "isUser": false,
          });
        });
      }
    });
  }

  // 載入多國語系字典檔
  Future<void> _loadTranslations() async {
    final prefs = await SharedPreferences.getInstance();
    _currentLanguage = prefs.getString('user_language') ?? 'English';
    try {
      final String jsonContent = await DefaultAssetBundle.of(context).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入 AI 特助頁翻譯失敗: $e");
    }
  }

  String _t(String key) {
    return _localizedStrings[key] ?? key;
  }

  // ==================== 🧠 核心：混合交叉比對分析邏輯 ====================
  Future<void> _runMenuAnalysis() async {
    setState(() {
      _isAnalyzing = true;
    });

    try {
      final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isEmpty) return;

      // 1. 一鍵獲取食材大總表，方便進行偏好對照 (O(1) 效能比對)
      final ingSnapshot = await FirebaseFirestore.instance.collection('ingredient').get();
      final Map<String, Map<String, dynamic>> ingredientLookup = {
        for (var doc in ingSnapshot.docs) doc.id: doc.data()
      };

      // 2. 獲取使用者當前喜愛與忌口的食材清單
      final prefSnapshot = await FirebaseFirestore.instance
          .collection('user_preference')
          .where('user_id', isEqualTo: uid)
          .get();

      List<String> favoritesList = [];
      List<String> hatedList = [];

      for (var doc in prefSnapshot.docs) {
        final data = doc.data();
        final String ingId = data['ingredient_id'] ?? '';
        final String type = data['preference_type'] ?? '';

        if (ingredientLookup.containsKey(ingId)) {
          final ingData = ingredientLookup[ingId]!;
          final String name = _currentLanguage == 'Traditional Chinese'
              ? (ingData['name_zh'] ?? ingData['name_en'] ?? '')
              : (ingData['name_en'] ?? ingData['name_zh'] ?? '');
          
          if (type == 'favorite') {
            favoritesList.add(name);
          } else if (type == 'hated') {
            hatedList.add(name);
          }
        }
      }

      // 3. 拼接菜單明細與資料庫比對資訊
      final List<String> dishesPromptList = [];
      for (var dish in widget.scannedDishes!) {
        final bool inDb = widget.dishInDatabase?[dish] ?? false;
        if (inDb) {
          // 🌟 核心：確保這行有宣告，才不會出現 Undefined name 'dbIngs'
          final List<dynamic> dbIngs = widget.databaseDishIngredients?[dish] ?? [];

          // 🌟 加上 <String> 完美解決型別推導問題
          final List<String> ingNames = dbIngs.map<String>((e) {
            return _currentLanguage == 'Traditional Chinese'
                ? (e['name_zh'] ?? e['name_en'] ?? '')
                : (e['name_en'] ?? e['name_zh'] ?? '');
          }).toList();

          dishesPromptList.add(
            '- "$dish" (Verified in Database. Exact ingredients: ${ingNames.join(', ')})'
          );
        } else {
          dishesPromptList.add(
            '- "$dish" (NOT in Database. AI must predict its ingredients based on standard Taiwanese culinary tradition.)'
          );
        }
      }

      // 4. 構建高精準 prompt 送去 Gemini 3.5 Flash
      final String prompt = """
You are an AI Dining Assistant. The user's interface language is "$_currentLanguage".
The user has the following food preferences:
- Favorite Ingredients (They LIKE these): ${favoritesList.isEmpty ? 'None' : favoritesList.join(', ')}
- Hated / Allergic Ingredients (They MUST AVOID these): ${hatedList.isEmpty ? 'None' : hatedList.join(', ')}

Please perform a personalized ingredient safety check on the following scanned dishes:
${dishesPromptList.join('\n')}

Strict Instructions:
1. Match Percentage (0-100%): For each dish, calculate a compatibility score. If a dish contains any hated/allergic ingredients (or has high risk of containing them for predicted dishes), drop the score significantly and raise a flag.
2. Ingredients Summary: Briefly list the key ingredients in the user's preferred language.
3. Warning message: If a dish is dangerous, write a clear warning (e.g., 'Contains Peanuts!'). Otherwise, keep it empty.

You MUST strictly output a JSON object with this exact schema:
{
  "analysis_intro": "Write a warm, appetizing 2-sentence menu overview analyzing their options based on their likes and dislikes (e.g., 'I\\'ve analyzed the menu... Based on your preferences...'). Make it friendly and helpful.",
  "recommendations": [
    {
      "dish_name": "Dish name in Traditional Chinese",
      "match_percentage": 95,
      "ingredients_summary": "Ingredients list here in user's language",
      "warning_msg": "Warning text if any hated ingredient is present, otherwise empty"
    }
  ]
}
""";

      final Uri url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash:generateContent?key=${MenuScannerScreen.geminiApiKey}'
      );

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "contents": [{"parts": [{"text": prompt}]}],
          "generationConfig": {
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
                      "warning_msg": {"type": "STRING"}
                    },
                    "required": ["dish_name", "match_percentage", "ingredients_summary", "warning_msg"]
                  }
                }
              },
              "required": ["analysis_intro", "recommendations"]
            }
          }
        }),
      ).timeout(const Duration(seconds: 40));

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = jsonDecode(utf8.decode(response.bodyBytes));
        final String contentStr = responseData['candidates'][0]['content']['parts'][0]['text'];
        final Map<String, dynamic> parsedResult = jsonDecode(contentStr);

        setState(() {
          // 先加一筆使用者的虛擬對話代表已啟動分析
          _messages.add({
            "text": "Please analyze this scanned menu for me based on my allergy and food preferences.",
            "isUser": true,
          });

          // 再加一筆 AI 分析結果氣泡 (內含多個卡片)
          _messages.add({
            "text": parsedResult['analysis_intro'] ?? '',
            "isUser": false,
            "isAnalysis": true,
            "recommendations": parsedResult['recommendations'] ?? [],
          });
        });
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint("❌ AI 比對與分析失敗: $e");
    } finally {
      setState(() {
        _isAnalyzing = false;
      });
    }
  }

  // 模擬正常發送手打訊息的方法
  void _handleSendMessage() {
    if (_messageController.text.trim().isEmpty) return;
    setState(() {
      _messages.add({"text": _messageController.text.trim(), "isUser": true});
      _messageController.clear();
    });
    _scrollToBottom();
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

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      // 🌟 如果是點 Ask AI 推送過來的就提供 AppBar 返回按鍵
      appBar: isModalMode 
          ? AppBar(
              title: Text(_t('ai_advisor_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
              centerTitle: true,
              backgroundColor: Colors.white,
              foregroundColor: Colors.black,
              elevation: 0.5,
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
          child: Padding(
            padding: const EdgeInsets.only(left: 24.0, right: 24.0, top: 16.0, bottom: 16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 頂部大標題 (非 Modal 模式時顯示)
                if (!isModalMode) ...[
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
                  const Text(
                    'Your personal culinary translator. Ask any questions about Taiwanese dishes or ingredients safely.',
                    style: TextStyle(fontFamily: 'Lexend Deca', fontSize: 14, color: Color(0xFF6E6A7C)),
                  ),
                  const SizedBox(height: 20),
                ],

                // 核心對話框容器
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFC7B3FF).withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      children: [
                        // 對話訊息捲動清單
                        Expanded(
                          child: _isAnalyzing
                              ? const Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      CircularProgressIndicator(color: Color(0xFF5F33E1)),
                                      SizedBox(height: 16),
                                      Text("AI is analyzing food ingredients safety...", style: TextStyle(color: Colors.black54, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  controller: _scrollController,
                                  itemCount: _messages.length,
                                  itemBuilder: (context, index) {
                                    final msg = _messages[index];
                                    if (msg['isAnalysis'] == true) {
                                      return _buildAnalysisBubble(msg['text'], msg['recommendations']);
                                    }
                                    return _buildChatBubble(msg['text'], isUser: msg['isUser']);
                                  },
                                ),
                        ),
                        const SizedBox(height: 12),

                        // 🌟 核心升級：浮水印免責聲明，在輸入框上方顯示，高亮過敏與參考警示
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFFBEB).withValues(alpha: 0.95), // 柔軟亮黃色背景
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFFEF3C7), width: 1.2),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: Color(0xFFD97706), size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _t('disclaimer_watermark'), // 🌟 動態多國語系化浮水印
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
                        ),

                        // 底部文字輸入與發送區
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [
                              BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 2)),
                            ],
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _messageController,
                                  style: const TextStyle(fontFamily: 'Lexend Deca', fontSize: 14),
                                  decoration: const InputDecoration(
                                    border: InputBorder.none,
                                    hintText: 'Type ingredients or ask about menus...',
                                    hintStyle: TextStyle(color: Colors.grey, fontSize: 14),
                                  ),
                                  onSubmitted: (_) => _handleSendMessage(),
                                ),
                              ),
                              GestureDetector(
                                onTap: _handleSendMessage,
                                child: const Icon(Icons.send_rounded, color: Color(0xFF5F33E1), size: 22),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // 正常文字氣泡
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
        child: Text(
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

  // 🌟 智慧推薦與成分比對卡片
  Widget _buildAnalysisBubble(String introText, List<dynamic> recommendations) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildChatBubble(introText, isUser: false),
        const SizedBox(height: 8),
        ...recommendations.map((rec) {
          final String dishName = rec['dish_name'] ?? '';
          final int matchPercentage = rec['match_percentage'] ?? 0;
          final String ingredients = rec['ingredients_summary'] ?? '';
          final String warning = rec['warning_msg'] ?? '';

          // 依據 Match 比例與是否有警示來定調卡片的背景與配色
          Color cardBg;
          Color titleColor;
          Color descColor;
          Color badgeColor;

          if (warning.isNotEmpty || matchPercentage < 60) {
            // ❌ 紅色警告卡片 (含有忌口食材)
            cardBg = const Color(0xFFFFF1F0);
            titleColor = const Color(0xFFA8071A);
            descColor = const Color(0xFFCF1322);
            badgeColor = const Color(0xFFF5222D);
          } else if (matchPercentage >= 90) {
            // 🟢 綠色超安全卡片
            cardBg = const Color(0xFFECFDF5);
            titleColor = const Color(0xFF065F46);
            descColor = const Color(0xFF059669);
            badgeColor = const Color(0xFF10B981);
          } else {
            // 🟡 橘黃色中等卡片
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
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                )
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
                          fontWeight: FontWeight.w800, // 🌟 核心修正：改成 w800 即可！
                          color: titleColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    // Match % 徽章
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(6)),
                      child: Text(
                        "$matchPercentage% Match",
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(ingredients, style: TextStyle(fontSize: 13, color: descColor, height: 1.4)),
                
                // 如果有過敏或忌口成分，秀出紅底白字的 Warning Banner！
                if (warning.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFE02424), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      children: [
                        const Icon(Icons.error_outline_rounded, color: Colors.white, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            warning,
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          );
        }),
      ],
    );
  }
}