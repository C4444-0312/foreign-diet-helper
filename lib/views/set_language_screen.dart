import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SetLanguageScreen extends StatefulWidget {
  final String selectedLanguage;

  const SetLanguageScreen({super.key, required this.selectedLanguage});

  @override
  State<SetLanguageScreen> createState() => _SetLanguageScreenState();
}

class _LanguageOption {
  final String display;
  final String key;

  const _LanguageOption(this.display, this.key);
}

class _SetLanguageScreenState extends State<SetLanguageScreen> {
  late String _chosenLanguage;
  bool _isSearching = false;
  final TextEditingController _searchController = TextEditingController();

  static const _allLanguages = [
    _LanguageOption('English', 'English'),
    _LanguageOption('Traditional Chinese', 'Traditional Chinese'),
    _LanguageOption('Vietnamese', 'Vietnamese'),
    _LanguageOption('Indonesian (Bahasa)', 'Indonesian'),
    _LanguageOption('Filipino (Tagalog)', 'Filipino'),
    _LanguageOption('Myanmar (Burmese)', 'Myanmar'),
    _LanguageOption('Japanese', 'Japanese'),
    _LanguageOption('Korean', 'Korean'),
    _LanguageOption('Thai', 'Thai'),
    _LanguageOption('Malay', 'Malay'),
    _LanguageOption('Spanish', 'Spanish'),
    _LanguageOption('French', 'French'),
    _LanguageOption('German', 'German'),
    _LanguageOption('Hindi', 'Hindi'),
  ];

  List<_LanguageOption> _filteredLanguages = _allLanguages;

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
                lang.display.toLowerCase().contains(query) ||
                lang.key.toLowerCase().contains(query),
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
    final double bottomInset = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF),
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          RepaintBoundary(
            child: Stack(
              children: [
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
              ],
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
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
                              'language': _chosenLanguage,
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
                                      hintText: 'Search language...',
                                      hintStyle: TextStyle(
                                        color: Color(0xFF6E6A7C),
                                      ),
                                    ),
                                  ),
                                )
                              : const Text(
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
                Container(
                  width: double.infinity,
                  height: 68,
                  color: const Color(0xFFA5A7FF),
                ),
                Expanded(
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
                          itemExtent: 80,
                          padding: EdgeInsets.fromLTRB(
                            20,
                            16,
                            20,
                            _isSearching ? 300 : bottomInset + 24,
                          ),
                          itemCount: _filteredLanguages.length,
                          itemBuilder: (context, index) {
                            final lang = _filteredLanguages[index];
                            final bool isChecked = _chosenLanguage == lang.key;

                            return GestureDetector(
                              onTap: () => _selectAndPop(lang.key),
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
                                        alpha: 0.06,
                                      ),
                                      offset: const Offset(0, 3),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        lang.display,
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
                                          ? Icons.radio_button_checked_rounded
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