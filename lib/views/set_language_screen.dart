import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SetLanguageScreen extends StatefulWidget {
  final String selectedLanguage;

  const SetLanguageScreen({super.key, required this.selectedLanguage});

  @override
  State<SetLanguageScreen> createState() => _SetLanguageScreenState();
}

class _SetLanguageScreenState extends State<SetLanguageScreen> {
  late String _chosenLanguage;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, String>> _allLanguages = [
    {'display': 'English', 'key': 'English'},
    {'display': 'Traditional Chinese', 'key': 'Traditional Chinese'},
    {'display': 'Vietnamese', 'key': 'Vietnamese'},
    {'display': 'Indonesian (Bahasa)', 'key': 'Indonesian'},
    {'display': 'Filipino (Tagalog)', 'key': 'Filipino'},
    {'display': 'Myanmar (Burmese)', 'key': 'Myanmar'},
    {'display': 'Japanese', 'key': 'Japanese'},
    {'display': 'Korean', 'key': 'Korean'},
    {'display': 'Thai', 'key': 'Thai'},
    {'display': 'Malay', 'key': 'Malay'},
    {'display': 'Spanish', 'key': 'Spanish'},
    {'display': 'French', 'key': 'French'},
    {'display': 'German', 'key': 'German'},
    {'display': 'Hindi', 'key': 'Hindi'},
  ];

  List<Map<String, String>> _filteredLanguages = [];

  @override
  void initState() {
    super.initState();
    _chosenLanguage = widget.selectedLanguage;
    _filteredLanguages = _allLanguages;
    _searchController.addListener(_filterList);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _filterList() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredLanguages = _allLanguages
          .where(
            (lang) =>
                lang['display']!.toLowerCase().contains(query) ||
                lang['key']!.toLowerCase().contains(query),
          )
          .toList();
    });
  }

  Future<void> _selectAndPop(String languageKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_language', languageKey);
    setState(() {
      _chosenLanguage = languageKey;
    });

    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        Navigator.pop(context, {
          'language': languageKey,
          'switchTab': 3,
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      resizeToAvoidBottomInset: false,
      body: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 375,
            height: 812, // 回歸標準畫布高度規格
            child: Stack(
              children: [
                // ---------------- ✨ 背景 6 顆幻彩高斯模糊發光球 ----------------
                _buildBlurEllipse(
                  left: -16,
                  top: -14,
                  width: 70,
                  height: 70,
                  blurRadius: 75,
                  colors: const [Color(0xFF46F080), Color(0x2646F08A)],
                ),
                _buildBlurEllipse(
                  left: 304,
                  top: 331,
                  width: 118,
                  height: 118,
                  blurRadius: 75,
                  colors: const [Color(0xFFEDF046), Color(0x26F0E946)],
                ),
                _buildBlurEllipse(
                  left: 333,
                  top: 232,
                  width: 60,
                  height: 60,
                  blurRadius: 75,
                  colors: const [Color(0xFF7C46F0), Color(0x267C46F0)],
                ),
                _buildBlurEllipse(
                  left: 72,
                  top: 210,
                  width: 74,
                  height: 74,
                  blurRadius: 75,
                  colors: const [Color(0xFF5F27FF), Color(0xFFCAB8FF)],
                ),
                _buildBlurEllipse(
                  left: -29,
                  top: 540,
                  width: 96,
                  height: 96,
                  blurRadius: 75,
                  colors: const [Color(0xFF46BDF0), Color(0x2646B3F0)],
                ),
                _buildBlurEllipse(
                  left: 240,
                  top: 740,
                  width: 58,
                  height: 58,
                  blurRadius: 65,
                  colors: const [Color(0xFFF0B646), Color(0x26F0CB46)],
                ),

                // ---------------- 💜 中間橫向粉紫色 Banner ----------------
                Positioned(
                  left: -12,
                  top: 90,
                  width: 396,
                  height: 68,
                  child: Container(
                    color: const Color(0xFFA5A7FF),
                  ),
                ),

                // ---------------- 🔍 頂部導航區域 ----------------
                Positioned(
                  left: 23,
                  top: 51,
                  width: 24,
                  height: 24,
                  child: GestureDetector(
                    onTap: () {
                      Navigator.pop(context, {
                        'language': _chosenLanguage,
                        'switchTab': 3,
                      });
                    },
                    child: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      color: Color(0xFF24252C),
                      size: 18,
                    ),
                  ),
                ),

                // 標題與搜尋模式互斥切換
                _isSearching
                    ? Positioned(
                        left: 60,
                        top: 44,
                        width: 210,
                        height: 38,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F7FA),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: TextField(
                            controller: _searchController,
                            autofocus: true,
                            style: const TextStyle(
                              fontFamily: 'Lexend Deca',
                              fontSize: 15,
                            ),
                            decoration: const InputDecoration(
                              border: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              hintText: 'Search language...',
                              hintStyle: TextStyle(color: Color(0xFF6E6A7C)),
                            ),
                          ),
                        ),
                      )
                    : Positioned(
                        left: 50,
                        top: 51,
                        width: 275,
                        height: 24,
                        child: const Text(
                          'Language',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Lexend Deca',
                            fontWeight: FontWeight.w600,
                            fontSize: 19,
                            color: Color(0xFF24252C),
                          ),
                        ),
                      ),

                // 右側搜尋按鈕
                Positioned(
                  left: 280,
                  top: 43,
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      _isSearching ? Icons.close_rounded : Icons.search_rounded,
                      color: const Color(0xFF1E1E1E),
                      size: 26,
                    ),
                    onPressed: () {
                      setState(() {
                        if (_isSearching) {
                          _isSearching = false;
                          _searchController.clear();
                        } else {
                          _isSearching = true;
                        }
                      });
                    },
                  ),
                ),

                // ---------------- 📦 語系清單滾動區 (延伸到底部) ----------------
                Positioned(
                  left: 16,
                  top: 157,
                  width: 340,
                  height: 655, // 延伸高度填滿畫面下緣 (812 - 157)
                  child: _filteredLanguages.isEmpty
                      ? const Center(
                          child: Text(
                            'No results found',
                            style: TextStyle(
                              fontFamily: 'Lexend Deca',
                              color: Color(0xFF6E6A7C),
                            ),
                          ),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(top: 16, bottom: 24),
                          itemCount: _filteredLanguages.length,
                          itemBuilder: (context, index) {
                            final lang = _filteredLanguages[index];
                            final bool isChecked =
                                _chosenLanguage == lang['key'];

                            return GestureDetector(
                              onTap: () => _selectAndPop(lang['key']!),
                              child: Container(
                                width: 300,
                                height: 66,
                                margin: const EdgeInsets.only(bottom: 14),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(15),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.04,
                                      ),
                                      offset: const Offset(0, 4),
                                      blurRadius: 32,
                                    ),
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: 0.15,
                                      ),
                                      offset: const Offset(0, 4),
                                      blurRadius: 4,
                                    ),
                                  ],
                                ),
                                child: Stack(
                                  children: [
                                    // 語系呈現名稱
                                    Positioned(
                                      left: 56,
                                      top: 23,
                                      child: Text(
                                        lang['display']!,
                                        style: const TextStyle(
                                          fontFamily: 'Lexend Deca',
                                          fontWeight: FontWeight.w400,
                                          fontSize: 14,
                                          color: Color(0xFF24252C),
                                        ),
                                      ),
                                    ),

                                    // 右側 M3 單選鈕勾選圖示
                                    Positioned(
                                      left: 233,
                                      top: 9,
                                      width: 48,
                                      height: 48,
                                      child: Center(
                                        child: Icon(
                                          isChecked
                                              ? Icons.radio_button_checked_rounded
                                              : Icons.radio_button_off_rounded,
                                          color: isChecked
                                              ? const Color(0xFF6750A4)
                                              : const Color(0xFF49454F),
                                          size: 24,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBlurEllipse({
    required double left,
    required double top,
    required double width,
    required double height,
    required double blurRadius,
    required List<Color> colors,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: colors[0].withValues(alpha: 0.25),
                blurRadius: blurRadius,
                spreadRadius: blurRadius / 2,
              ),
            ],
          ),
        ),
      ),
    );
  }
}