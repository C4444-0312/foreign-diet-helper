import 'dart:convert'; // 解析 JSON
import 'dart:ui'; // 引入 PlatformDispatcher 來抓取帳號本身的語系與地區
import 'package:flutter/services.dart'; // 讀取本地資產檔
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/auth_service.dart';
import 'start_screen.dart';
import 'set_country_screen.dart';
import 'set_language_screen.dart';
import 'custom_bottom_dock.dart'; // 引入共用導覽列

// 完美引入三個獨立功能分頁，讓導覽列能切換至對應畫面
import 'ai_food_adviser_screen.dart';
import 'menu_scanner_screen.dart';
import 'restaurant_map_screen.dart';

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

      // 檢查是否為初次登入（尚未手動儲存過語系或國家）
      if (!prefs.containsKey('user_language') ||
          !prefs.containsKey('user_country')) {
        // 抓取帳號綁定系統的 Locale（包含語言代碼與國家代碼）
        final Locale accountLocale = PlatformDispatcher.instance.locale;

        // 智慧偵測並指派預設語言
        if (!prefs.containsKey('user_language')) {
          String detectedLang = _mapLanguageCode(accountLocale.languageCode);
          await prefs.setString('user_language', detectedLang);
        }

        // 智慧偵測並指派預設國家地區
        if (!prefs.containsKey('user_country')) {
          String detectedCountry = _mapCountryCode(
            accountLocale.countryCode ?? 'US',
          );
          await prefs.setString('user_country', detectedCountry);
        }
      }

      // 讀取最終設定值
      _currentCountry = prefs.getString('user_country') ?? 'United States';
      _currentLanguage = prefs.getString('user_language') ?? 'English';

      // 讀取並解析資產夾中的 JSON 語系字典檔
      final String jsonContent = await rootBundle.loadString(
        'assets/lang/translations.json',
      );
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
      case 'zh':
        return 'Traditional Chinese';
      case 'vi':
        return 'Vietnamese';
      case 'ja':
        return 'Japanese';
      case 'ko':
        return 'Korean';
      case 'th':
        return 'Thai';
      case 'id':
        return 'Indonesian';
      case 'ms':
        return 'Malay';
      case 'tl':
      case 'fil':
        return 'Filipino';
      case 'es':
        return 'Spanish';
      case 'fr':
        return 'French';
      case 'de':
        return 'German';
      case 'hi':
        return 'Hindi';
      default:
        return 'English';
    }
  }

  // 帳號國家地區代碼 -> 轉換為我們支援的全球完整國家名稱
  String _mapCountryCode(String code) {
    switch (code.toUpperCase()) {
      case 'TW':
        return 'Taiwan';
      case 'CA':
        return 'Canada';
      case 'US':
        return 'United States';
      case 'VN':
        return 'Vietnam';
      case 'JP':
        return 'Japan';
      case 'KR':
        return 'Korea, South';
      case 'TH':
        return 'Thailand';
      case 'ID':
        return 'Indonesia';
      case 'MY':
        return 'Malaysia';
      case 'PH':
        return 'Philippines';
      case 'GB':
        return 'United Kingdom';
      case 'AU':
        return 'Australia';
      case 'CN':
        return 'China';
      case 'IN':
        return 'India';
      case 'SG':
        return 'Singapore';
      default:
        return 'United States';
    }
  }

  // 翻譯工具防呆函式
  String _t(String key) {
    if (_isLangLoading || _localizedTexts.isEmpty) return '...';
    return _localizedTexts[_currentLanguage]?[key] ??
        _localizedTexts['English']?[key] ??
        key;
  }

  // 支援全螢幕 SetLanguageScreen 跳轉與開箱回傳的全新方法
  void _showLanguagePicker() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) =>
            SetLanguageScreen(selectedLanguage: _currentLanguage),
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
    print(MediaQuery.of(context).padding.top);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFE8F0FE), Color(0xFFFFF5E6), Color(0xFFEAFCEF)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 運用 IndexedStack 管理 4 個功能分頁，切換時能留存各分頁的操作狀態
              Expanded(
                child: IndexedStack(
                  index: _selectedIndex,
                  children: [
                    const AiFoodAdviserScreen(), // Index 0: AI 聊天
                    const MenuScannerScreen(), // Index 1: 菜單掃描
                    const RestaurantMapScreen(), // Index 2: OSM 地圖
                    _buildProfileHome(), // Index 3: 原始個人設定主頁
                  ],
                ),
              ),

              // 共用抽離一體化導覽列
              _buildBottomDock(),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 👤 Index 3: 移到此處的 Profile Home 頁面
  // ==========================================
  Widget _buildProfileHome() {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final AuthService authService = AuthService();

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
                backgroundImage: currentUser?.photoURL != null
                    ? NetworkImage(currentUser!.photoURL!)
                    : null,
                child: currentUser?.photoURL == null
                    ? const Icon(Icons.person, color: Colors.white, size: 26)
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _t('hello'),
                      style: const TextStyle(
                        fontSize: 15,
                        color: Colors.black54,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            currentUser?.displayName ?? 'Livia Vaccaro',
                            style: const TextStyle(
                              fontSize: 22,
                              color: Colors.black87,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(
                            Icons.logout,
                            color: Color(0xFF5F33E1),
                          ),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () async {
                            await authService.signOut();
                            if (context.mounted) {
                              Navigator.pushReplacement(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const StartScreen(),
                                ),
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

          // COUNTRY 國家 (點擊帶入當前數值，前往設定頁)
          _buildInfoRow(
            _t('country'),
            _currentCountry,
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) =>
                      SetCountryScreen(selectedCountry: _currentCountry),
                ),
              ).then((result) {
                if (result != null && result is Map<String, dynamic>) {
                  setState(() {
                    if (result['country'] != null)
                      _currentCountry = result['country'];
                    if (result['switchTab'] != null)
                      _selectedIndex = result['switchTab'];
                  });
                }
              });
            },
          ),
          const SizedBox(height: 14),

          // LANGUAGE 語言 (點擊開起全螢幕語系頁)
          _buildInfoRow(
            _t('language'),
            _currentLanguage,
            onTap: _showLanguagePicker,
          ),
          const SizedBox(height: 28),

          // EATING PREFERENCES
          Text(
            _t('eating_pref'),
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.bold,
              color: Colors.black,
            ),
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              _buildPreferenceCard(
                '7',
                _t('favorite'),
                const Color(0xFF86F3C4),
                const Color(0xFF0D7752),
              ),
              const SizedBox(width: 16),
              _buildPreferenceCard(
                '5',
                _t('hated'),
                const Color.fromRGBO(253, 226, 220, 1),
                const Color.fromRGBO(211, 57, 37, 1),
              ),
            ],
          ),

          const SizedBox(height: 28),

          // 食材名單標題
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                _t('fav_ingredients'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              Container(
                decoration: const BoxDecoration(
                  color: Color.fromRGBO(30, 158, 113, 1),
                  shape: BoxShape.circle,
                ),
                padding: const EdgeInsets.all(3),
                child: const Icon(Icons.add, color: Colors.white, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 16),

          _buildIngredientsContainer([
            'Pork',
            'Noodle',
            'Tomato',
            'Egg',
            'Beef',
            'Pepper',
            'Sausage',
          ]),
        ],
      ), // 💡 完美閉合了先前遺漏的 Column 容器
    ); // 💡 完美閉合了先前遺漏的 SingleChildScrollView
  }

  Widget _buildInfoRow(
    String title,
    String value, {
    required VoidCallback onTap,
  }) {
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
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w500,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              decoration: BoxDecoration(
                color: const Color.fromRGBO(236, 231, 255, 1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                value,
                style: const TextStyle(
                  color: Color.fromRGBO(95, 51, 225, 1),
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreferenceCard(
    String count,
    String label,
    Color bgColor,
    Color textColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIngredientsContainer(List<String> items) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(226, 246, 232, 1).withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: items.map((name) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(70, 198, 149, 1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // 💡 呼叫共用導覽列元件，並同步狀態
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
