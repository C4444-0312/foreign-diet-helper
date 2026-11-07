import 'dart:convert';
import 'dart:ui';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SetCountryScreen extends StatefulWidget {
  final String selectedCountry;

  const SetCountryScreen({super.key, required this.selectedCountry});

  @override
  State<SetCountryScreen> createState() => _SetCountryScreenState();
}

class _SetCountryScreenState extends State<SetCountryScreen> {
  late String _chosenCountry;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  List<String> _allCountries = [];
  List<String> _filteredCountries = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _chosenCountry = widget.selectedCountry;
    _searchController.addListener(_filterList);
    _loadCountriesFromJson();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  // 從 assets/data/countries.json 讀取完整世界國家名單
  Future<void> _loadCountriesFromJson() async {
    try {
      final String jsonContent = await rootBundle.loadString(
        'assets/data/countries.json',
      );
      final Map<String, dynamic> decodedData = json.decode(jsonContent);
      final List<dynamic> countryList = decodedData['countries'];

      setState(() {
        _allCountries = countryList.map((e) => e.toString()).toList();
        _filteredCountries = _allCountries;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint("❌ 載入國家 JSON 失敗: $e");
      setState(() {
        _isLoading = false;
      });
    }
  }

  // 處理即時關鍵字搜尋過濾
  void _filterList() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredCountries = _allCountries
          .where((country) => country.toLowerCase().contains(query))
          .toList();
    });
  }

  // 點擊國家卡片時，儲存並將資料打包傳回
  Future<void> _selectAndPop(String countryName) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_country', countryName);
    setState(() {
      _chosenCountry = countryName;
    });

    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        Navigator.pop(context, {
          'country': countryName,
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
                        'country': _chosenCountry,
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

                // 標題與搜尋模式互斥渲染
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
                              hintText: 'Search country...',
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
                          'Country',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'Lexend Deca',
                            fontWeight: FontWeight.w600,
                            fontSize: 19,
                            color: Color(0xFF24252C),
                          ),
                        ),
                      ),

                // 右側搜尋/關閉按鈕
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

                // ---------------- 📦 國家列表滾動區 (延伸到底部) ----------------
                Positioned(
                  left: 16,
                  top: 157,
                  width: 340,
                  height: 655, // 移除導覽列後，擴展高度填滿畫面下緣 (812 - 157)
                  child: _isLoading
                      ? const Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFF5F33E1),
                          ),
                        )
                      : _filteredCountries.isEmpty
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
                          itemCount: _filteredCountries.length,
                          itemBuilder: (context, index) {
                            final String country = _filteredCountries[index];
                            final bool isChecked = _chosenCountry == country;

                            return GestureDetector(
                              onTap: () => _selectAndPop(country),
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
                                    // 國家名稱文字
                                    Positioned(
                                      left: 56,
                                      top: 23,
                                      child: Text(
                                        country,
                                        style: const TextStyle(
                                          fontFamily: 'Lexend Deca',
                                          fontWeight: FontWeight.w400,
                                          fontSize: 14,
                                          color: Color(0xFF24252C),
                                        ),
                                      ),
                                    ),

                                    // 右側單選鈕框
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

  // 背景高斯模糊球渲染器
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