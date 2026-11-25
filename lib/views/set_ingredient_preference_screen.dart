import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/preference_service.dart';
import '../utils/language_helper.dart';

class SetIngredientPreferenceScreen extends StatefulWidget {
  final String preferenceType; // 'favorite' 或 'hated'
  final String currentLanguage;

  const SetIngredientPreferenceScreen({
    super.key,
    required this.preferenceType,
    required this.currentLanguage,
  });

  @override
  State<SetIngredientPreferenceScreen> createState() =>
      _SetIngredientPreferenceScreenState();
}

class _SetIngredientPreferenceScreenState
    extends State<SetIngredientPreferenceScreen> {
  final PreferenceService _prefService = PreferenceService();
  final String _currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';

  late final Stream<Map<String, dynamic>> _userPrefStream;
  List<QueryDocumentSnapshot>? _allIngredients;

  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  final List<String> _categories = [
    'Selected',
    'All',
    'Seasonings_and_Sauces',
    'Seafood',
    'Grains_and_Rice',
    'Spices',
    'Meat',
    'Vegetables',
    'Herbs',
    'Sweeteners',
    'Fruits',
    'Mushrooms',
    'Processed_foods',
    'Eggs',
    'Beans_and_Soy',
    'Chinese_herbal_medicine',
    'Dairy',
    'Nuts_and_Seeds',
    'Bakery_and_Baking',
    'Oils_and_Fats',
  ];

  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _userPrefStream = _prefService.streamUserPreferences(_currentUid);
    _loadTranslations();
    _loadIngredients();
  }

  Future<void> _loadIngredients() async {
    try {
      final snapshot =
          await FirebaseFirestore.instance.collection('ingredient').get();
      if (mounted) {
        setState(() {
          _allIngredients = snapshot.docs;
        });
      }
    } catch (e) {
      debugPrint("❌ 載入食材清單失敗: $e");
    }
  }

  Future<void> _loadTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentLanguage = prefs.getString('user_language') ?? 'English';
      if (!mounted) return;
      final String jsonContent = await DefaultAssetBundle.of(
        context,
      ).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入食材偏好頁語系失敗: $e");
    }
  }

  String _t(String key) => _localizedStrings[key] ?? key;

  String _getCategoryDisplayName(String cat) {
    if (_localizedStrings.containsKey(cat)) {
      return _t(cat);
    }
    if (cat == 'All') return 'All';
    if (cat == 'Selected') return 'Selected';
    return cat
        .replaceAll('_and_', ' & ')
        .replaceAll('_', ' ')
        .split(' ')
        .map(
          (str) => str.isEmpty ? '' : str[0].toUpperCase() + str.substring(1),
        )
        .join(' ');
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isFav = widget.preferenceType == 'favorite';
    final Color themeColor = isFav
        ? const Color.fromRGBO(30, 158, 113, 1)
        : const Color(0xFFD33925);

    return Scaffold(
      resizeToAvoidBottomInset: false,
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  hintText: _t('search_ingredient_hint'),
                  hintStyle: const TextStyle(
                    color: Colors.black38,
                    fontSize: 16,
                  ),
                  border: InputBorder.none,
                ),
                style: const TextStyle(fontSize: 16, color: Colors.black87),
                onChanged: (value) {
                  setState(() {
                    _searchQuery = value.trim();
                  });
                },
              )
            : Text(
                isFav ? _t('set_fav_title') : _t('set_hated_title'),
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 19,
                ),
              ),
        centerTitle: true,
        backgroundColor: Colors.white,
        foregroundColor: Colors.black,
        elevation: 0.5,
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close : Icons.search, size: 24),
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  _isSearching = false;
                  _searchQuery = '';
                  _searchController.clear();
                } else {
                  _isSearching = true;
                }
              });
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const SizedBox(height: 12),

          // 1. 橫向滾動食材分類標籤列
          SizedBox(
            height: 44,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final bool isSelected = _selectedCategory == cat;
                final bool isSelectedCategoryTag = cat == 'Selected';

                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10, bottom: 6),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? themeColor : Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      border: isSelectedCategoryTag && !isSelected
                          ? Border.all(
                              color: themeColor.withValues(alpha: 0.5),
                              width: 1.2,
                            )
                          : null,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isSelectedCategoryTag) ...[
                            Icon(
                              Icons.bookmark_rounded,
                              size: 16,
                              color: isSelected ? Colors.white : themeColor,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            _getCategoryDisplayName(cat),
                            style: TextStyle(
                              color: isSelected ? Colors.white : themeColor,
                              fontWeight: FontWeight.w600,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // 2. 食材清單
          Expanded(
            child: _allIngredients == null
                ? const Center(child: CircularProgressIndicator())
                : StreamBuilder<Map<String, dynamic>>(
                    stream: _userPrefStream,
                    builder: (context, userPrefsSnapshot) {
                      final userPrefs = userPrefsSnapshot.data ?? {};
                      final List<dynamic> prefList =
                          userPrefs[widget.preferenceType] ?? [];
                      final Set<String> checkedIds =
                          prefList.map((e) => e.toString()).toSet();

                      final filteredDocs = _allIngredients!.where((doc) {
                        final data = doc.data() as Map<String, dynamic>? ?? {};

                        if (_selectedCategory == 'Selected') {
                          if (!checkedIds.contains(doc.id)) return false;
                        } else if (_selectedCategory != 'All') {
                          if (data['category'] != _selectedCategory) {
                            return false;
                          }
                        }

                        if (_searchQuery.isNotEmpty) {
                          final String localizedName =
                              LanguageHelper.getIngredientName(
                            data,
                            _currentLanguage,
                          ).toLowerCase();
                          final String nameZh =
                              (data['name_zh'] ?? '').toString().toLowerCase();
                          final String nameEn =
                              (data['name_en'] ?? '').toString().toLowerCase();
                          final String query = _searchQuery.toLowerCase();
                          if (!localizedName.contains(query) &&
                              !nameZh.contains(query) &&
                              !nameEn.contains(query)) {
                            return false;
                          }
                        }
                        return true;
                      }).toList();

                      if (filteredDocs.isEmpty) {
                        return Center(
                          child: Text(
                            _t('no_ingredient_match'),
                            style: const TextStyle(
                              color: Colors.black38,
                              fontSize: 15,
                            ),
                          ),
                        );
                      }

                      return ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          20,
                          20,
                          20,
                          _isSearching ? 320 : 24,
                        ),
                        itemExtent: 74,
                        itemCount: filteredDocs.length,
                        itemBuilder: (context, index) {
                          final doc = filteredDocs[index];
                          final String ingId = doc.id;
                          final bool isChecked = checkedIds.contains(ingId);
                          final String displayListName =
                              LanguageHelper.getIngredientName(
                            doc.data() as Map<String, dynamic>,
                            _currentLanguage,
                          );

                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(18),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 32,
                                        height: 32,
                                        decoration: BoxDecoration(
                                          color: isFav
                                              ? const Color.fromRGBO(
                                                  70,
                                                  198,
                                                  149,
                                                  1,
                                                )
                                              : const Color(0xFFFC8383),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Text(
                                          displayListName,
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
                                ),
                                const SizedBox(width: 12),
                                GestureDetector(
                                  onTap: () async {
                                    if (isChecked) {
                                      await _prefService.deletePreference(
                                        userId: _currentUid,
                                        ingredientId: ingId,
                                        preferenceType: widget.preferenceType,
                                      );
                                    } else {
                                      await _prefService.savePreference(
                                        userId: _currentUid,
                                        ingredientId: ingId,
                                        preferenceType: widget.preferenceType,
                                      );
                                    }
                                  },
                                  child: Container(
                                    width: 26,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: isChecked
                                          ? themeColor
                                          : Colors.white,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isChecked
                                            ? themeColor
                                            : Colors.black26,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: isChecked
                                        ? const Icon(
                                            Icons.check,
                                            color: Colors.white,
                                            size: 18,
                                          )
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}