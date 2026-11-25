import 'dart:convert';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/auth_service.dart';
import '../services/preference_service.dart';
import 'start_screen.dart';
import 'set_country_screen.dart';
import 'set_language_screen.dart';
import 'custom_bottom_dock.dart';
import 'set_ingredient_preference_screen.dart';
import 'ai_food_adviser_screen.dart';
import 'menu_scanner_screen.dart';
import 'restaurant_map_screen.dart';
import '../utils/language_helper.dart';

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
  bool _isLangLoading = true;

  // 快取 Firestore 查詢與串流，避免重繪時重複發起連線
  late final Future<QuerySnapshot> _ingredientsFuture;
  Stream<Map<String, dynamic>>? _userPrefStream;

  // 跨分頁暫存變數
  List<String>? _scannedDishes;
  Map<String, bool>? _dishInDatabase;
  Map<String, List<dynamic>>? _databaseDishIngredients;

  @override
  void initState() {
    super.initState();
    _ingredientsFuture =
        FirebaseFirestore.instance.collection('ingredient').get();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (uid.isNotEmpty) {
      _userPrefStream = _preferenceService.streamUserPreferences(uid);
    }
    _loadUserSettingsAndTranslations();
  }

  Future<void> _loadUserSettingsAndTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey('user_language') ||
          !prefs.containsKey('user_country')) {
        final Locale accountLocale = PlatformDispatcher.instance.locale;
        if (!prefs.containsKey('user_language')) {
          String detectedLang = _mapLanguageCode(accountLocale.languageCode);
          await prefs.setString('user_language', detectedLang);
        }
        if (!prefs.containsKey('user_country')) {
          String detectedCountry =
              _mapCountryCode(accountLocale.countryCode ?? 'US');
          await prefs.setString('user_country', detectedCountry);
        }
      }

      _currentCountry = prefs.getString('user_country') ?? 'United States';
      _currentLanguage = prefs.getString('user_language') ?? 'English';

      final String jsonContent =
          await rootBundle.loadString('assets/lang/translations.json');
      final Map<String, dynamic> decodedData = json.decode(jsonContent);

      if (mounted) {
        setState(() {
          _localizedTexts = decodedData;
          _isLangLoading = false;
        });
      }
    } catch (e) {
      debugPrint("❌ 載入帳號語系設定或 JSON 失敗: $e");
      if (mounted) {
        setState(() {
          _isLangLoading = false;
        });
      }
    }
  }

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
      case 'my':
        return 'Myanmar';
      default:
        return 'English';
    }
  }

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
      case 'MM':
        return 'Myanmar';
      default:
        return 'United States';
    }
  }

  String _t(String key) {
    if (_isLangLoading || _localizedTexts.isEmpty) return '...';
    return _localizedTexts[_currentLanguage]?[key] ??
        _localizedTexts['English']?[key] ??
        key;
  }

  Future<void> _openSurveyUrl() async {
    final Uri url = Uri.parse(
      'https://docs.google.com/forms/d/e/1FAIpQLSfSh7ElMAprG8L3F-JrTG1sc6z8Aq1naG35VsD53hfz-5AVbg/viewform',
    );
    try {
      final bool launched = await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await launchUrl(url, mode: LaunchMode.platformDefault);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('無法開啟問卷網址: $e')),
        );
      }
    }
  }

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
          if (result['language'] != null) _currentLanguage = result['language'];
          if (result['switchTab'] != null) _selectedIndex = result['switchTab'];
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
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
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 83),
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: [
                      // Index 0: AI 飲食特助
                      AiFoodAdviserScreen(
                        key: ValueKey('${_currentLanguage}_advisor'),
                        scannedDishes: _scannedDishes,
                        dishInDatabase: _dishInDatabase,
                        databaseDishIngredients: _databaseDishIngredients,
                        onAnalysisClear: () {
                          _scannedDishes = null;
                          _dishInDatabase = null;
                          _databaseDishIngredients = null;
                        },
                        onBackPressed: () {
                          setState(() {
                            _scannedDishes = null;
                            _dishInDatabase = null;
                            _databaseDishIngredients = null;
                            _selectedIndex = 1;
                          });
                        },
                      ),

                      // Index 1: 菜單掃描
                      MenuScannerScreen(
                        key: ValueKey('${_currentLanguage}_scanner'),
                        isActive: _selectedIndex == 1,
                        onAskAI: (dishes, dbStatus, ingredients) {
                          setState(() {
                            _scannedDishes = dishes;
                            _dishInDatabase = dbStatus;
                            _databaseDishIngredients = ingredients;
                            _selectedIndex = 0;
                          });
                        },
                      ),

                      RestaurantMapScreen(
                        key: ValueKey('${_currentLanguage}_map'),
                      ),
                      _buildProfileHome(),
                    ],
                  ),
                ),
              ),

              // 僅由底部導航列局部監聽鍵盤高度，不觸發整個 IndexedStack 重繪
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Builder(
                  builder: (context) {
                    final bool isKeyboardOpen =
                        MediaQuery.viewInsetsOf(context).bottom > 0;
                    if (isKeyboardOpen) return const SizedBox.shrink();
                    return _buildBottomDock();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHome() {
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final AuthService authService = AuthService();

    if (currentUser == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const StartScreen()),
            (route) => false,
          );
        }
      });
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF5F33E1)),
      );
    }

    return FutureBuilder<QuerySnapshot>(
      future: _ingredientsFuture,
      builder: (context, ingSnapshot) {
        if (!ingSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final Map<String, Map<String, dynamic>> ingredientLookup = {
          for (var doc in ingSnapshot.data!.docs)
            doc.id: doc.data() as Map<String, dynamic>,
        };

        return StreamBuilder<Map<String, dynamic>>(
          stream: _userPrefStream ??
              _preferenceService.streamUserPreferences(currentUser.uid),
          builder: (context, prefSnapshot) {
            final Map<String, dynamic> userPrefData = prefSnapshot.data ?? {};
            final List<String> favList =
                List<String>.from(userPrefData['favorite'] ?? []);
            final List<String> hatedList =
                List<String>.from(userPrefData['hated'] ?? []);

            final List<String> activeIdList =
                _activePreferenceView == 'favorite' ? favList : hatedList;

            final List<Map<String, dynamic>> displayList = [];
            for (var ingId in activeIdList) {
              if (ingredientLookup.containsKey(ingId)) {
                displayList.add({
                  'ingredient_id': ingId,
                  'preference_type': _activePreferenceView,
                  ...ingredientLookup[ingId]!,
                });
              }
            }

            return SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 24.0,
                vertical: 16.0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: const Color(0xFF5F33E1),
                        backgroundImage: currentUser.photoURL != null
                            ? NetworkImage(currentUser.photoURL!)
                            : null,
                        child: currentUser.photoURL == null
                            ? const Icon(
                                Icons.person,
                                color: Colors.white,
                                size: 26,
                              )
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
                                    currentUser.displayName ?? 'User',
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
                                    Icons.assignment_outlined,
                                    color: Color(0xFF5F33E1),
                                    size: 22,
                                  ),
                                  tooltip: '問卷調查',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: _openSurveyUrl,
                                ),
                                const SizedBox(width: 12),
                                IconButton(
                                  icon: const Icon(
                                    Icons.logout,
                                    color: Color(0xFF5F33E1),
                                  ),
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  onPressed: () async {
                                    final prefs =
                                        await SharedPreferences.getInstance();
                                    await prefs.setBool('is_logged_in', false);
                                    await authService.signOut();

                                    if (context.mounted) {
                                      Navigator.pushAndRemoveUntil(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              const StartScreen(),
                                        ),
                                        (route) => false,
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
                  _buildInfoRow(
                    _t('country'),
                    _currentCountry,
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => SetCountryScreen(
                            selectedCountry: _currentCountry,
                          ),
                        ),
                      ).then((result) {
                        if (result != null && result is Map<String, dynamic>) {
                          setState(() {
                            if (result['country'] != null) {
                              _currentCountry = result['country'];
                            }
                            if (result['switchTab'] != null) {
                              _selectedIndex = result['switchTab'];
                            }
                          });
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 14),
                  _buildInfoRow(
                    _t('language'),
                    _currentLanguage,
                    onTap: _showLanguagePicker,
                  ),
                  const SizedBox(height: 28),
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
                        favList.length.toString(),
                        _t('favorite'),
                        const Color(0xFF86F3C4),
                        const Color(0xFF0D7752),
                        isActive: _activePreferenceView == 'favorite',
                        onTap: () =>
                            setState(() => _activePreferenceView = 'favorite'),
                      ),
                      const SizedBox(width: 16),
                      _buildPreferenceCard(
                        hatedList.length.toString(),
                        _t('hated'),
                        const Color(0xFFFDE2DC),
                        const Color(0xFFD33925),
                        isActive: _activePreferenceView == 'hated',
                        onTap: () =>
                            setState(() => _activePreferenceView = 'hated'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          _activePreferenceView == 'favorite'
                              ? _t('fav_ingredients')
                              : _t('hated_ingredients'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  SetIngredientPreferenceScreen(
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
                            shape: BoxShape.circle,
                          ),
                          padding: const EdgeInsets.all(4),
                          child: const Icon(
                            Icons.add,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _buildIngredientsContainer(displayList),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPreferenceCard(
    String count,
    String label,
    Color bgColor,
    Color textColor, {
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 20),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(24),
            border: isActive ? Border.all(color: textColor, width: 2.5) : null,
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
      ),
    );
  }

  Widget _buildIngredientsContainer(List<Map<String, dynamic>> items) {
    if (items.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Center(
          child: Text(
            _t('no_items_set_yet'),
            style: const TextStyle(
              color: Colors.black45,
              fontWeight: FontWeight.w500,
            ),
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
          final String displayName =
              LanguageHelper.getIngredientName(item, _currentLanguage);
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
                    color: _activePreferenceView == 'favorite'
                        ? const Color.fromRGBO(70, 198, 149, 1)
                        : const Color(0xFFFC8383),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Colors.black87,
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