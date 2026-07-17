import 'dart:convert'; // 解析 JSON
import 'dart:ui';      // 引入 PlatformDispatcher 來抓取帳號本身的語系與地區
import 'package:flutter/services.dart'; // 讀取本地資產檔
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import '../services/preference_service.dart';
import 'start_screen.dart';
import 'set_country_screen.dart';
import 'set_language_screen.dart';
import 'custom_bottom_dock.dart'; // 引入共用導覽列
import 'package:cloud_firestore/cloud_firestore.dart';
import 'set_ingredient_preference_screen.dart';
import 'ai_food_adviser_screen.dart';
import 'menu_scanner_screen.dart';
import 'restaurant_map_screen.dart';

// 💡 用於控制目前下方清單要顯示 favorite 還是 hated
  String _activePreferenceView = 'favorite'; 
  final PreferenceService _preferenceService = PreferenceService();

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 3; // 預設亮首頁燈
  String _currentCountry = 'United States';
  String _currentLanguage = 'English';

  Map<String, dynamic> _localizedTexts = {};
  bool _isLangLoading = true; // 載入狀態防呆

  @override
  void initState() {
    super.initState();
    _loadUserSettingsAndTranslations(); // 初始化時自動加載
  }

  // 核心偵測邏輯：讀取快取，若為第一次登入則動態偵測帳號自身的語系與國家
  Future<void> _loadUserSettingsAndTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      if (!prefs.containsKey('user_language') || !prefs.containsKey('user_country')) {
        final Locale accountLocale = PlatformDispatcher.instance.locale;
        
        if (!prefs.containsKey('user_language')) {
          String detectedLang = _mapLanguageCode(accountLocale.languageCode);
          await prefs.setString('user_language', detectedLang);
        }
        
        if (!prefs.containsKey('user_country')) {
          String detectedCountry = _mapCountryCode(accountLocale.countryCode ?? 'US');
          await prefs.setString('user_country', detectedCountry);
        }
      }

      // 讀取最終設定值
      _currentCountry = prefs.getString('user_country') ?? 'United States';
      _currentLanguage = prefs.getString('user_language') ?? 'English';

      // 讀取並解析資產夾中的 JSON 語系字典檔
      final String jsonContent = await rootBundle.loadString('assets/lang/translations.json');
      final Map<String, dynamic> decodedData = json.decode(jsonContent);

      setState(() {
        _localizedTexts = decodedData;
        _isLangLoading = false;
      });
    } catch (e) {
      print("❌ 載入帳號語系設定或 JSON 失敗: $e");
      setState(() {
        _isLangLoading = false;
      });
    }
  }

  // 帳號語言代碼 -> 轉換為我們 JSON 字典支援的完整名稱
  String _mapLanguageCode(String code) {
    switch (code.toLowerCase()) {
      case 'zh': return 'Traditional Chinese';
      case 'vi': return 'Vietnamese';
      case 'ja': return 'Japanese';
      case 'ko': return 'Korean';
      case 'th': return 'Thai';
      case 'id': return 'Indonesian';
      case 'ms': return 'Malay';
      case 'tl':
      case 'fil': return 'Filipino';
      case 'es': return 'Spanish';
      case 'fr': return 'French';
      case 'de': return 'German';
      case 'hi': return 'Hindi';
      default: return 'English';
    }
  }

  // 帳號國家地區代碼 -> 轉換為我們支援的全球完整國家名稱
  String _mapCountryCode(String code) {
    switch (code.toUpperCase()) {
      case 'TW': return 'Taiwan';
      case 'CA': return 'Canada';
      case 'US': return 'United States';
      case 'VN': return 'Vietnam';
      case 'JP': return 'Japan';
      case 'KR': return 'Korea, South';
      case 'TH': return 'Thailand';
      case 'ID': return 'Indonesia';
      case 'MY': return 'Malaysia';
      case 'PH': return 'Philippines';
      case 'GB': return 'United Kingdom';
      case 'AU': return 'Australia';
      case 'CN': return 'China';
      case 'IN': return 'India';
      case 'SG': return 'Singapore';
      default: return 'United States';
    }
  }

  // 翻譯工具防呆函式
  String _t(String key) {
    if (_isLangLoading || _localizedTexts.isEmpty) return '...';
    return _localizedTexts[_currentLanguage]?[key] ?? _localizedTexts['English']?[key] ?? key;
  }

  // 支援全螢幕 SetLanguageScreen 跳轉與開箱回傳的全新方法
  void _showLanguagePicker() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SetLanguageScreen(selectedLanguage: _currentLanguage),
      ),
    ).then((result) {
      if (result != null && result is Map<String, dynamic>) {
        setState(() {
          if (result['language'] != null) {
            _currentLanguage = result['language'];
          }
          if (result['switchTab'] != null) {
            _selectedIndex = result['switchTab']; 
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // 即時偵測目前鍵盤是否開啟
    final bool isKeyboardOpen = MediaQuery.of(context).viewInsets.bottom > 0;

    return Scaffold(
      resizeToAvoidBottomInset: false, // 鎖定 Scaffold，嚴禁原生推擠
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE8F0FE),
              Color(0xFFFFF5E6),
              Color(0xFFEAFCEF),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Stack(
            children: [
              // ----------------------------------------------------
              // 📺 1. 主要內容分頁層 (填滿畫面，且底部高度完全固定)
              // ----------------------------------------------------
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 83), // 永遠保留 83 像素給導覽列，使地圖尺寸絕對不變
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: [
                      const AiFoodAdviserScreen(),  // Index 0: AI 聊天
                      // 💡 關鍵修正：將當前分頁是否啟動的狀態傳給相機，避免切換分頁時相機在背景狂燒電
                      MenuScannerScreen(isActive: _selectedIndex == 1), // Index 1: 菜單掃描
                      const RestaurantMapScreen(),   // Index 2: OSM 地圖
                      _buildProfileHome(),           // Index 3: 原始個人設定主頁
                    ],
                  ),
                ),
              ),

              // ----------------------------------------------------
              // 🟣 2. 共用導覽列層 (懸浮在最底部)
              // ----------------------------------------------------
              if (!isKeyboardOpen) // 當鍵盤亮起時，導覽列隱形，且完全不影響主要分頁的尺寸！
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: _buildBottomDock(),
                ),
            ],
          ),
        ),
      ),
    );
  }

// ==========================================
  // 👤 Index 3: Profile Home 頁面 (完全正規化對照版)
  // ==========================================
  Widget _buildProfileHome() {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final AuthService authService = AuthService();

    if (currentUser == null) {
      return const Center(child: Text("Please Login"));
    }

    // 🌟 第一層：先一鍵抓取食材大總表，在記憶體中建立高速對照字典
    return FutureBuilder<QuerySnapshot>(
      future: FirebaseFirestore.instance.collection('ingredient').get(),
      builder: (context, ingSnapshot) {
        if (!ingSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        // 把食材 doc 轉換為 Map<ingredient_id, Map<欄位, 資料>>
        final Map<String, Map<String, dynamic>> ingredientLookup = {
          for (var doc in ingSnapshot.data!.docs)
            doc.id: doc.data() as Map<String, dynamic>
        };

        // 🌟 第二層：即時監聽獨立的 'user_preference' 資料表
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _preferenceService.streamUserPreferences(currentUser.uid),
          builder: (context, prefSnapshot) {
            final List<Map<String, dynamic>> allPrefs = prefSnapshot.data ?? [];

            // 分流
            final favPrefs = allPrefs.where((p) => p['preference_type'] == 'favorite').toList();
            final hatedPrefs = allPrefs.where((p) => p['preference_type'] == 'hated').toList();

            final activePrefs = _activePreferenceView == 'favorite' ? favPrefs : hatedPrefs;

            // 🌟 核心魔法：動態將 ID 對照組員要的獨立總表，拼湊出包含名稱的 List，完美銜接妳原有的 UI
            final List<Map<String, dynamic>> displayList = [];
            for (var pref in activePrefs) {
              final String ingId = pref['ingredient_id'] ?? '';
              if (ingredientLookup.containsKey(ingId)) {
                final ingData = ingredientLookup[ingId]!;
                displayList.add({
                  'ingredient_id': ingId,
                  'name_zh': ingData['name_zh'],
                  'name_en': ingData['name_en'],
                  'preference_type': pref['preference_type'],
                });
              }
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // HEADER: Google 頭像名稱區
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: const Color(0xFF5F33E1),
                        backgroundImage: currentUser.photoURL != null ? NetworkImage(currentUser.photoURL!) : null,
                        child: currentUser.photoURL == null ? const Icon(Icons.person, color: Colors.white, size: 26) : null,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _t('hello'),
                              style: const TextStyle(fontSize: 15, color: Colors.black54, fontWeight: FontWeight.w500),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    currentUser.displayName ?? 'User',
                                    style: const TextStyle(fontSize: 22, color: Colors.black87, fontWeight: FontWeight.bold),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.logout, color: Color(0xFF5F33E1)),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () async {
                                    await authService.signOut();
                                    if (context.mounted) {
                                      Navigator.pushReplacement(
                                        context,
                                        MaterialPageRoute(builder: (context) => const StartScreen()),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 24),

                  // COUNTRY 國家
                  _buildInfoRow(
                    _t('country'),
                    _currentCountry,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => SetCountryScreen(selectedCountry: _currentCountry),
                        ),
                      ).then((result) {
                        if (result != null && result is Map<String, dynamic>) {
                          setState(() {
                            if (result['country'] != null) _currentCountry = result['country'];
                            if (result['switchTab'] != null) _selectedIndex = result['switchTab'];
                          });
                        }
                      });
                    }
                  ),
                  const SizedBox(height: 14),

                  // LANGUAGE 語言
                  _buildInfoRow(
                    _t('language'),
                    _currentLanguage,
                    onTap: _showLanguagePicker,
                  ),
                  const SizedBox(height: 28),

                  // EATING PREFERENCES
                  Text(
                    _t('eating_pref'),
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.black),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      _buildPreferenceCard(
                        favPrefs.length.toString(), 
                        _t('favorite'), 
                        const Color(0xFF86F3C4), 
                        const Color(0xFF0D7752),
                        isActive: _activePreferenceView == 'favorite',
                        onTap: () => setState(() => _activePreferenceView = 'favorite'),
                      ),
                      const SizedBox(width: 16),
                      _buildPreferenceCard(
                        hatedPrefs.length.toString(), 
                        _t('hated'), 
                        const Color(0xFFFDE2DC), 
                        const Color(0xFFD33925),
                        isActive: _activePreferenceView == 'hated',
                        onTap: () => setState(() => _activePreferenceView = 'hated'),
                      ),
                    ],
                  ),

                  const SizedBox(height: 28),

                  // 食材名單動態標題
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        _activePreferenceView == 'favorite' ? _t('fav_ingredients') : _t('hated_ingredients'),
                        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Colors.black),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => SetIngredientPreferenceScreen(
                                preferenceType: _activePreferenceView,
                                currentLanguage: _currentLanguage,
                              ),
                            ),
                          );
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color: _activePreferenceView == 'favorite' 
                                ? const Color.fromRGBO(30, 158, 113, 1)
                                : const Color(0xFFD33925), 
                            shape: BoxShape.circle
                          ),
                          padding: const EdgeInsets.all(3),
                          child: const Icon(Icons.add, color: Colors.white, size: 20),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 直接丟入組裝好的資料，防爆縮小機制完全保留！
                  _buildIngredientsContainer(displayList),
                ],
              ),
            );
          },
        );
      },
    ); 
  }

  // 擴充：加入點擊效果與當前選取外觀樣式
  Widget _buildPreferenceCard(String count, String label, Color bgColor, Color textColor, {required bool isActive, required VoidCallback onTap}) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: bgColor, 
            borderRadius: BorderRadius.circular(24),
            border: isActive ? Border.all(color: textColor, width: 2.5) : null, // 點取高亮框
          ),
          child: Column(
            children: [
              Text(count, style: TextStyle(fontSize: 38, fontWeight: FontWeight.bold, color: textColor)),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Colors.black87)),
            ],
          ),
        ),
      ),
    );
  }

  // 修改：支援傳入來自 Firestore 的反正規化食材物件
// 💡 將原本的 List<String> items 改為 List<Map<String, dynamic>> items
Widget _buildIngredientsContainer(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(24),
        ),
        child: const Center(
          child: Text(
            "No items set yet.", 
            style: TextStyle(color: Colors.black45, fontWeight: FontWeight.w500)
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _activePreferenceView == 'favorite'
            ? const Color.fromRGBO(226, 246, 232, 1).withValues(alpha: 0.6)
            : const Color(0xFFFEECE9).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: items.map((item) {
          // 💡 智慧語系決策：如果使用者當前介面是中文，就秀 name_zh，否則一律秀 name_en
          final String displayName = _currentLanguage == 'Traditional Chinese' 
              ? (item['name_zh'] ?? item['name_en'] ?? '')
              : (item['name_en'] ?? item['name_zh'] ?? '');

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
            child: Row(
              children: [
                Container(
                  width: 32, height: 32,
                  decoration: BoxDecoration(
                    color: _activePreferenceView == 'favorite'
                        ? const Color.fromRGBO(70, 198, 149, 1)
                        : const Color(0xFFFC8383),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 16),
                
                // 🌟 核心修正：在這裡加上了 Expanded 與 FittedBox 護航！
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,       // 空間不夠時，字體會自動等比例縮小
                    alignment: Alignment.centerLeft, // 確保縮小時依然靠左對齊，不會飄到中間
                    child: Text(
                      displayName, 
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87),
                    ),
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildInfoRow(String title, String value, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: const Color.fromRGBO(95, 51, 225, 1),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              decoration: BoxDecoration(
                color: const Color.fromRGBO(236, 231, 255, 1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                value,
                style: const TextStyle(color: Color.fromRGBO(95, 51, 225, 1), fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomDock() {
    return CustomBottomDock(
      currentIndex: _selectedIndex,
      onTap: (index) {
        setState(() {
          _selectedIndex = index; 
        });
      },
    );
  }
}