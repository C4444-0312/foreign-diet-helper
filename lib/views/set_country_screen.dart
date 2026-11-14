import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  void _filterList() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredCountries = _allCountries
          .where((country) => country.toLowerCase().contains(query))
          .toList();
    });
  }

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
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // ---------------- ✨ 背景 6 顆柔和擴散光暈球 ----------------
          _buildSoftGlowOrb(
            left: -50,
            top: -40,
            size: 180,
            color: const Color(0xFF46F080),
          ),
          _buildSoftGlowOrb(
            right: -60,
            top: 310,
            size: 240,
            color: const Color(0xFFEDF046),
          ),
          _buildSoftGlowOrb(
            right: -30,
            top: 210,
            size: 160,
            color: const Color(0xFF7C46F0),
          ),
          _buildSoftGlowOrb(
            left: 50,
            top: 190,
            size: 180,
            color: const Color(0xFF5F27FF),
          ),
          _buildSoftGlowOrb(
            left: -60,
            top: 520,
            size: 220,
            color: const Color(0xFF46BDF0),
          ),
          _buildSoftGlowOrb(
            right: 40,
            bottom: 30,
            size: 160,
            color: const Color(0xFFF0B646),
          ),

          // ---------------- 📱 主體響應式版面 ----------------
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // 頂部導航列（對齊狀態列下方，左右對稱）
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: SizedBox(
                    height: 44,
                    child: Row(
                      children: [
                        IconButton(
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: Color(0xFF24252C),
                            size: 20,
                          ),
                          onPressed: () {
                            Navigator.pop(context, {
                              'country': _chosenCountry,
                              'switchTab': 3,
                            });
                          },
                        ),
                        Expanded(
                          child: _isSearching
                              ? Container(
                                  height: 40,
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
                                        vertical: 10,
                                      ),
                                      hintText: 'Search country...',
                                      hintStyle: TextStyle(
                                        color: Color(0xFF6E6A7C),
                                      ),
                                    ),
                                  ),
                                )
                              : const Text(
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
                        IconButton(
                          icon: Icon(
                            _isSearching
                                ? Icons.close_rounded
                                : Icons.search_rounded,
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
                      ],
                    ),
                  ),
                ),

                // 橫向粉紫色 Banner（滿版無白邊）
                Container(
                  width: double.infinity,
                  height: 68,
                  color: const Color(0xFFA5A7FF),
                ),

                // 國家列表滾動區
                Expanded(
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
                              padding: EdgeInsets.fromLTRB(
                                20,
                                16,
                                20,
                                bottomInset + 24,
                              ),
                              itemCount: _filteredCountries.length,
                              itemBuilder: (context, index) {
                                final String country =
                                    _filteredCountries[index];
                                final bool isChecked =
                                    _chosenCountry == country;

                                return GestureDetector(
                                  onTap: () => _selectAndPop(country),
                                  child: Container(
                                    height: 66,
                                    margin: const EdgeInsets.only(bottom: 14),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 24,
                                    ),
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
                                            alpha: 0.12,
                                          ),
                                          offset: const Offset(0, 4),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            country,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Lexend Deca',
                                              fontWeight: FontWeight.w400,
                                              fontSize: 15,
                                              color: Color(0xFF24252C),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Icon(
                                          isChecked
                                              ? Icons
                                                  .radio_button_checked_rounded
                                              : Icons.radio_button_off_rounded,
                                          color: isChecked
                                              ? const Color(0xFF6750A4)
                                              : const Color(0xFF49454F),
                                          size: 24,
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
        ],
      ),
    );
  }

  // 柔和擴散光暈渲染器（無硬邊界）
  Widget _buildSoftGlowOrb({
    double? left,
    double? right,
    double? top,
    double? bottom,
    required double size,
    required Color color,
  }) {
    return Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      width: size,
      height: size,
      child: IgnorePointer(
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                color.withValues(alpha: 0.35),
                color.withValues(alpha: 0.0),
              ],
            ),
          ),
        ),
      ),
    );
  }
}