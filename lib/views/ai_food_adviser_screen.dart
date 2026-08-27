import 'dart:convert';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'menu_scanner_screen.dart'; // 引入以讀取共享的 geminiApiKey
import '../utils/language_helper.dart';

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
  Map<String, dynamic> _localizedStrings = {};

  bool _isAnalyzing = false;
  List<Map<String, dynamic>> _messages = [];

  List<String> _cachedFavorites = [];
  List<String> _cachedHated = [];

  @override
  void initState() {
    super.initState();
    _loadTranslations().then((_) {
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
    try {
      final String jsonContent = await DefaultAssetBundle.of(context).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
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

  Future<void> _preloadUserPreferences() async {
    try {
      final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isEmpty) return;

      final ingSnapshot = await FirebaseFirestore.instance.collection('ingredient').get();
      final Map<String, Map<String, dynamic>> ingredientLookup = {
        for (var doc in ingSnapshot.docs) doc.id: doc.data() as Map<String, dynamic>
      };

      final prefSnapshot = await FirebaseFirestore.instance
          .collection('user_preference')
          .where('user_id', isEqualTo: uid)
          .get();

      for (var doc in prefSnapshot.docs) {
        final data = doc.data();
        final String ingId = data['ingredient_id'] ?? '';
        final String type = data['preference_type'] ?? '';

        if (ingredientLookup.containsKey(ingId)) {
          final ingData = ingredientLookup[ingId]!;
          final String name = LanguageHelper.getIngredientName(ingData, _currentLanguage);
          
          if (type == 'favorite') {
            _cachedFavorites.add(name);
          } else if (type == 'hated') {
            _cachedHated.add(name);
          }
        }
      }
    } catch (e) {
      debugPrint("預載偏好失敗: $e");
    }
  }

  // ==================== 🧠 核心 1: 菜單掃描分析邏輯 ====================
  Future<void> _runMenuAnalysis() async {
    setState(() { _isAnalyzing = true; });
    widget.onAnalysisClear?.call();

    try {
      final String uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (uid.isEmpty) return;

      final ingSnapshot = await FirebaseFirestore.instance.collection('ingredient').get();
      final Map<String, Map<String, dynamic>> ingredientLookup = {
        for (var doc in ingSnapshot.docs) doc.id: doc.data() as Map<String, dynamic>
      };

      final prefSnapshot = await FirebaseFirestore.instance
          .collection('user_preference')
          .where('user_id', isEqualTo: uid)
          .get();

      _cachedFavorites.clear();
      _cachedHated.clear();

      for (var doc in prefSnapshot.docs) {
        final data = doc.data();
        final String ingId = data['ingredient_id'] ?? '';
        final String type = data['preference_type'] ?? '';

        if (ingredientLookup.containsKey(ingId)) {
          final ingData = ingredientLookup[ingId]!;
          final String name = LanguageHelper.getIngredientName(ingData, _currentLanguage);
          
          if (type == 'favorite') {
            _cachedFavorites.add(name);
          } else if (type == 'hated') {
            _cachedHated.add(name);
          }
        }
      }

      final List<String> dishesPromptList = [];
      for (var dish in widget.scannedDishes!) {
        final bool inDb = widget.dishInDatabase?[dish] ?? false;
        if (inDb) {
          final List<dynamic> dbIngIds = widget.databaseDishIngredients?[dish] ?? [];
          final List<String> ingNames = dbIngIds.map<String>((ingId) {
            if (ingId is String && ingredientLookup.containsKey(ingId)) {
              return LanguageHelper.getIngredientName(ingredientLookup[ingId]!, _currentLanguage);
            } else if (ingId is Map<String, dynamic>) {
              return LanguageHelper.getIngredientName(ingId, _currentLanguage);
            }
            return ingId.toString();
          }).where((name) => name.isNotEmpty).toList();

          dishesPromptList.add('- "$dish" (Verified in Database. Exact ingredients: ${ingNames.join(', ')})');
        } else {
          dishesPromptList.add('- "$dish" (NOT in Database. AI must predict its ingredients based on standard Taiwanese culinary tradition.)');
        }
      }

      final String prompt = """
You are an AI Dining Assistant. The user's interface language is "$_currentLanguage".
The user has the following food preferences:
- Favorite Ingredients: ${_cachedFavorites.isEmpty ? 'None' : _cachedFavorites.join(', ')}
- Hated / Allergic Ingredients: ${_cachedHated.isEmpty ? 'None' : _cachedHated.join(', ')}

Please perform a personalized ingredient safety check on the following scanned dishes:
${dishesPromptList.join('\n')}

Strict Instructions:
1. Match Percentage (0-100%): Calculate a compatibility score. If a dish contains any hated ingredients, drop the score significantly.
2. Ingredients Summary: Briefly list the key ingredients in the user's preferred language.
3. Warning message: If dangerous, write a clear warning (e.g., 'Contains Peanuts!'). Otherwise, keep it empty.

You MUST strictly output a JSON object with this exact schema:
{
  "analysis_intro": "Write a warm, appetizing 2-sentence menu overview analyzing their options based on their likes and dislikes.",
  "recommendations": [
    {"dish_name": "Dish name", "match_percentage": 95, "ingredients_summary": "Ingredients list", "warning_msg": "Warning text if any"}
  ]
}
""";

      final List<String> candidateModels = [
        'gemini-2.0-flash',
        'gemini-2.0-flash-lite',
        'gemini-1.5-flash-latest',
        'gemini-3.6-flash',
      ];

      http.Response? response;
      String lastErrorMessage = '';

      for (String model in candidateModels) {
        final Uri url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${MenuScannerScreen.geminiApiKey}',
        );

        int retryCount = 0;
        const int maxRetries = 2;

        while (retryCount <= maxRetries) {
          try {
            response = await http.post(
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

            if (response.statusCode == 200) break;

            if (response.statusCode == 503) {
              retryCount++;
              debugPrint("⚠️ 菜單分析模型 $model 遇 503 負載過高，等待重試第 $retryCount 次...");
              await Future.delayed(Duration(milliseconds: 2000 * retryCount));
              continue;
            }

            lastErrorMessage = "${response.statusCode} -${response.body}";
            break;
          } catch (netErr) {
            lastErrorMessage = netErr.toString();
            retryCount++;
            await Future.delayed(const Duration(milliseconds: 1000));
          }
        }

        if (response != null && response.statusCode == 200) {
          debugPrint("✅ 菜單分析成功使用模型: $model");
          break;
        }
      }

      if (response == null || response.statusCode != 200) {
        throw Exception("API 連線錯誤: $lastErrorMessage");
      }

      final Map<String, dynamic> responseData = jsonDecode(utf8.decode(response.bodyBytes));
      final candidates = responseData['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) throw Exception("無有效 AI 回應");

      String contentStr = candidates[0]['content']['parts'][0]['text'].toString().trim();

      if (contentStr.startsWith("```")) {
        contentStr = contentStr.replaceAll(RegExp(r'^```json\s*|```$'), '');
      }

      final Map<String, dynamic> parsedResult = jsonDecode(contentStr.trim());

      if (mounted) {
        setState(() {
          _messages.add({
            "text": "Please analyze this scanned menu for me based on my allergy and food preferences.",
            "isUser": true,
          });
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
      debugPrint("❌ AI 菜單分析失敗: $e");
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("${_t('analysis_failed')}: 伺服器目前繁忙，請稍後再試。"),
            backgroundColor: const Color(0xFFD33925),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() { _isAnalyzing = false; });
    }
  }

  // ==================== 🧠 核心 2: 擁有完整對話記憶的手動對話 ====================
  Future<void> _runManualChatAnalysis(String userText) async {
    if (_cachedFavorites.isEmpty && _cachedHated.isEmpty) {
      await _preloadUserPreferences();
    }

    try {
      Map<String, Map<String, dynamic>> ingredientLookup = {};
      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        final ingSnap = await FirebaseFirestore.instance.collection('ingredient').get();
        for (var doc in ingSnap.docs) {
          ingredientLookup[doc.id] = doc.data() as Map<String, dynamic>;
        }
      }

      final StringBuffer systemContext = StringBuffer();
      systemContext.writeln('You are an AI Food Advisor. The user\'s interface language is "$_currentLanguage".');
      systemContext.writeln('User Preferences:');
      systemContext.writeln('- Favorites: ${_cachedFavorites.isEmpty ? 'None' : _cachedFavorites.join(', ')}');
      systemContext.writeln('- Hated/Allergic: ${_cachedHated.isEmpty ? 'None' : _cachedHated.join(', ')}');

      if (widget.scannedDishes != null && widget.scannedDishes!.isNotEmpty) {
        systemContext.writeln('\nCURRENT SCANNED MENU DISHES IN THIS SESSION:');
        for (var dish in widget.scannedDishes!) {
          final bool inDb = widget.dishInDatabase?[dish] ?? false;
          if (inDb) {
            final List<dynamic> dbIngs = widget.databaseDishIngredients?[dish] ?? [];
            final List<String> ingNames = dbIngs.map<String>((e) {
              if (e is String && ingredientLookup.containsKey(e)) {
                return LanguageHelper.getIngredientName(ingredientLookup[e]!, _currentLanguage);
              } else if (e is Map<String, dynamic>) {
                return LanguageHelper.getIngredientName(e, _currentLanguage);
              }
              return e.toString();
            }).where((name) => name.isNotEmpty).toList();

            systemContext.writeln('- "$dish": Exact ingredients = ${ingNames.join(', ')}');
          } else {
            systemContext.writeln('- "$dish": (Not in DB, predict standard ingredients)');
          }
        }
      }
      systemContext.writeln('''

STRICT INSTRUCTIONS FOR MANUAL CHAT:
1. STRICT RELEVANCE GUARDRAIL: If the user's question is NOT related to food, dishes, cooking, nutrition, or dining safety, politely refuse to answer in "$_currentLanguage".
2. CONTEXT MEMORY (CRITICAL): Use the scanned menu dishes and past conversation history provided below to answer follow-up questions accurately (e.g., "Which dish keeps me full longer?", "Tell me more about Dish A").
3. ALWAYS respond in the user's interface language: "$_currentLanguage".
4. Output standard conversational plain text responses. Do NOT output JSON. Keep the answer concise (under 3-4 sentences).
''');

      final List<Map<String, dynamic>> apiContents = [];
      for (var msg in _messages) {
        final String role = (msg['isUser'] == true) ? 'user' : 'model';

        if (msg['isAnalysis'] == true) {
          final StringBuffer analysisText = StringBuffer();
          analysisText.writeln(msg['text'] ?? '');
          final recs = msg['recommendations'] as List<dynamic>? ?? [];
          if (recs.isNotEmpty) {
            analysisText.writeln("Analyzed Dishes Details:");
            for (var r in recs) {
              analysisText.writeln('- Dish: ${r['dish_name']}, Match: ${r['match_percentage']}%, Ingredients: ${r['ingredients_summary']}, Warning: ${r['warning_msg']}');
            }
          }
          apiContents.add({
            "role": role,
            "parts": [{"text": analysisText.toString()}]
          });
        } else {
          apiContents.add({
            "role": role,
            "parts": [{"text": msg['text'] ?? ''}]
          });
        }
      }

      final List<String> candidateModels = [
        'gemini-2.0-flash',
        'gemini-2.0-flash-lite',
        'gemini-1.5-flash-latest',
        'gemini-3.6-flash',
      ];

      http.Response? response;
      String lastErrorMessage = '';

      for (String model in candidateModels) {
        final Uri url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${MenuScannerScreen.geminiApiKey}',
        );

        int retryCount = 0;
        const int maxRetries = 2;

        while (retryCount <= maxRetries) {
          try {
            response = await http.post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                "system_instruction": {
                  "parts": [{"text": systemContext.toString()}]
                },
                "contents": apiContents,
              }),
            ).timeout(const Duration(seconds: 30));

            if (response.statusCode == 200) break;

            if (response.statusCode == 503) {
              retryCount++;
              debugPrint("⚠️ 手動聊天模型 $model 遇 503 負載過高，等待重試第 $retryCount 次...");
              await Future.delayed(Duration(milliseconds: 2000 * retryCount));
              continue;
            }

            lastErrorMessage = "${response.statusCode} - ${response.body}";
            break;
          } catch (netErr) {
            lastErrorMessage = netErr.toString();
            retryCount++;
            await Future.delayed(const Duration(milliseconds: 1000));
          }
        }

        if (response != null && response.statusCode == 200) {
          debugPrint("✅ 手動對話成功使用模型: $model");
          break;
        }
      }

      if (response == null || response.statusCode != 200) {
        throw Exception("API 連線錯誤: $lastErrorMessage");
      }

      final Map<String, dynamic> responseData = jsonDecode(utf8.decode(response.bodyBytes));
      final candidates = responseData['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) throw Exception("無有效 AI 回應");

      final String replyText = candidates[0]['content']['parts'][0]['text'];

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
        setState(() {
          _messages.add({
            "text": "Sorry, I encountered an error connecting to the AI advisor. Please try again.",
            "isUser": false,
          });
        });
      }
    } finally {
      if (mounted) setState(() { _isAnalyzing = false; });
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
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      appBar: isModalMode 
          ? AppBar(
              title: Text(_t('ai_advisor_title'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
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
          child: Padding(
            padding: EdgeInsets.only(
              left: 24.0, right: 24.0, 
              top: isKeyboardOpen ? 6.0 : 16.0, 
              bottom: isKeyboardOpen ? 6.0 : 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Visibility(
                  visible: !isModalMode && !isKeyboardOpen,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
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
                  ),
                ),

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
                        Expanded(
                          child: _isAnalyzing && _messages.isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const CircularProgressIndicator(color: Color(0xFF5F33E1)),
                                      const SizedBox(height: 16),
                                      Text(_t('ai_analyzing_hint'), style: const TextStyle(color: Colors.black54, fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                )
                              : ListView.builder(
                                  controller: _scrollController,
                                  itemCount: _messages.length + (_isAnalyzing ? 1 : 0),
                                  itemBuilder: (context, index) {
                                    if (index == _messages.length) {
                                      return _buildChatBubble("Thinking...", isUser: false);
                                    }
                                    final msg = _messages[index];
                                    if (msg['isAnalysis'] == true) {
                                      return _buildAnalysisBubble(msg['text'], msg['recommendations']);
                                    }
                                    return _buildChatBubble(msg['text'], isUser: msg['isUser']);
                                  },
                                ),
                        ),
                        
                        Visibility(
                          visible: !isKeyboardOpen,
                          child: Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                            margin: const EdgeInsets.only(top: 12, bottom: 4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB).withValues(alpha: 0.95),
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
                                    _t('disclaimer_watermark'),
                                    style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w600, height: 1.4),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        
                        const SizedBox(height: 8),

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
                                  focusNode: _chatFocusNode, 
                                  controller: _messageController,
                                  enabled: !_isAnalyzing, 
                                  style: const TextStyle(fontFamily: 'Lexend Deca', fontSize: 14),
                                  decoration: InputDecoration(
                                    border: InputBorder.none,
                                    hintText: _t('ask_input_hint'), 
                                    hintStyle: const TextStyle(color: Colors.grey, fontSize: 14),
                                  ),
                                  onSubmitted: _isAnalyzing ? null : (_) => _handleSendMessage(),
                                ),
                              ),
                              GestureDetector(
                                onTap: _isAnalyzing ? null : _handleSendMessage,
                                child: Icon(
                                  Icons.send_rounded, 
                                  color: _isAnalyzing ? Colors.grey : const Color(0xFF5F33E1), 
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
            topLeft: const Radius.circular(16), topRight: const Radius.circular(16),
            bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
            bottomRight: isUser ? Radius.zero : const Radius.circular(16),
          ),
        ),
        child: text == "Thinking..." && !isUser
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Color(0xFF5F33E1), strokeWidth: 2))
            : Text(text, style: TextStyle(fontFamily: 'Lexend Deca', color: isUser ? Colors.white : const Color(0xFF24252C), fontSize: 14, height: 1.3)),
      ),
    );
  }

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

          Color cardBg; Color titleColor; Color descColor; Color badgeColor;

          if (warning.isNotEmpty || matchPercentage < 60) {
            cardBg = const Color(0xFFFFF1F0); titleColor = const Color(0xFFA8071A); descColor = const Color(0xFFCF1322); badgeColor = const Color(0xFFF5222D);
          } else if (matchPercentage >= 90) {
            cardBg = const Color(0xFFECFDF5); titleColor = const Color(0xFF065F46); descColor = const Color(0xFF059669); badgeColor = const Color(0xFF10B981);
          } else {
            cardBg = const Color(0xFFFFFBEB); titleColor = const Color(0xFF92400E); descColor = const Color(0xFFB4540A); badgeColor = const Color(0xFFF59E0B);
          }

          return Container(
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(18), border: Border.all(color: badgeColor.withValues(alpha: 0.15)), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 10, offset: const Offset(0, 4))]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(child: Text(dishName, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: titleColor), overflow: TextOverflow.ellipsis)),
                    Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), decoration: BoxDecoration(color: badgeColor, borderRadius: BorderRadius.circular(6)), child: Text("$matchPercentage% Match", style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold))),
                  ],
                ),
                const SizedBox(height: 8),
                Text(ingredients, style: TextStyle(fontSize: 13, color: descColor, height: 1.4)),
                if (warning.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: const Color(0xFFE02424), borderRadius: BorderRadius.circular(8)),
                    child: Row(children: [const Icon(Icons.error_outline_rounded, color: Colors.white, size: 16), const SizedBox(width: 6), Expanded(child: Text(warning, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)))]),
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