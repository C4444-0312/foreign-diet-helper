import 'dart:convert'; // 🌟 引入 JSON 解析
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart'; // 🌟 引入 SharedPreferences
import '../services/preference_service.dart';
import '../utils/language_helper.dart';

class SetIngredientPreferenceScreen extends StatefulWidget {
  final String preferenceType; // 'favorite' 或 'hated'
  final String currentLanguage; // 傳入當前語系作對比

  const SetIngredientPreferenceScreen({
    super.key, 
    required this.preferenceType,
    required this.currentLanguage,
  });

  @override
  State<SetIngredientPreferenceScreen> createState() => _SetIngredientPreferenceScreenState();
}

class _SetIngredientPreferenceScreenState extends State<SetIngredientPreferenceScreen> {
  final PreferenceService _prefService = PreferenceService();
  final String _currentUid = FirebaseAuth.instance.currentUser?.uid ?? '';
  
  // 🔍 搜尋控制變數
  bool _isSearching = false;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // 🌟 多國語系對照變數
  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  // 完美對齊後端 Firestore 類別字串 (這些會直接當作 JSON 對照的 Key)
  final List<String> _categories = [
    'All', 'Seasonings_and_Sauces', 'Seafood', 'Grains_and_Rice', 'Spices',
    'Meat', 'Vegetables', 'Herbs', 'Sweeteners', 'Fruits', 'Mushrooms',
    'Processed_foods', 'Eggs', 'Beans_and_Soy', 'Chinese_herbal_medicine',
    'Dairy', 'Nuts_and_Seeds', 'Bakery_and_Baking',"Oils_and_Fats"
  ];
  
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    _loadTranslations(); // 🌟 初始化時載入字典檔
  }


  // 🌟 載入 assets/lang/translations.json 字典檔
  Future<void> _loadTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentLanguage = prefs.getString('user_language') ?? 'English';
      final String jsonContent = await DefaultAssetBundle.of(context).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }


    } catch (e) {
      debugPrint("❌ 載入食材偏好頁語系失敗: $e");
    }
  }

  // 🌟 簡潔防爆翻譯語法糖
  String _t(String key) {
    return _localizedStrings[key] ?? key;
  }

  // 🎯 核心修正：自動將後端原始字串轉換成對應的多國語系標籤
  String _getCategoryDisplayName(String cat) {
    // 1. 如果字典檔裡有宣告這個分類的翻譯，直接秒速回傳語系文字
    if (_localizedStrings.containsKey(cat)) {
      return _t(cat);
    }

    // 2. 備用防爆機制：若該語系尚未補上分類翻譯，自動走原本漂亮的英文格式化，確保永不破版！
    if (cat == 'All') return 'All';
    return cat
        .replaceAll('_and_', ' & ')
        .replaceAll('_', ' ')
        .split(' ')
        .map((str) => str.isEmpty ? '' : str[0].toUpperCase() + str.substring(1))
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
    final Color themeColor = isFav ? const Color.fromRGBO(30, 158, 113, 1) : const Color(0xFFD33925);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: InputDecoration(
                  // 🌟 核心修正：搜尋輸入框提示字動態語系化
                  hintText: _t('search_ingredient_hint'),
                  hintStyle: const TextStyle(color: Colors.black38, fontSize: 16),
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
                // 🌟 核心修正：標題動態語系化（最愛食材 / 忌口食材）
                isFav ? _t('set_fav_title') : _t('set_hated_title'),
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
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
                return GestureDetector(
                  onTap: () => setState(() => _selectedCategory = cat),
                  child: Container(
                    margin: const EdgeInsets.only(right: 10, bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    decoration: BoxDecoration(
                      color: isSelected ? themeColor : Colors.white,
                      borderRadius: BorderRadius.circular(15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.04), 
                          blurRadius: 10, 
                          offset: const Offset(0, 4)
                        )
                      ],
                    ),
                    child: Center(
                      child: Text(
                        _getCategoryDisplayName(cat), 
                        style: TextStyle(
                          color: isSelected ? Colors.white : themeColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          // 2. 直向食材名單列表
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _prefService.streamUserPreferences(_currentUid),
              builder: (context, userPrefsSnapshot) {
                final userPrefs = userPrefsSnapshot.data ?? [];
                
                final Set<String> checkedIds = userPrefs
                    .where((p) => p['preference_type'] == widget.preferenceType)
                    .map((p) => p['ingredient_id'].toString())
                    .toSet();

                return FutureBuilder<QuerySnapshot>(
                  future: FirebaseFirestore.instance.collection('ingredient').get(),
                  builder: (context, ingredientSnapshot) {
                    if (!ingredientSnapshot.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final allIngredients = ingredientSnapshot.data!.docs;
                    
                    final filteredDocs = allIngredients.where((doc) {
                      if (_selectedCategory != 'All') {
                        if (doc['category'] != _selectedCategory) return false;
                      }
                      
                      if (_searchQuery.isNotEmpty) {
                        final data = doc.data() as Map<String, dynamic>;
                        final String localizedName = LanguageHelper.getIngredientName(data, _currentLanguage).toLowerCase();
                        final String nameZh = (doc['name_zh'] ?? '').toString().toLowerCase();
                        final String nameEn = (doc['name_en'] ?? '').toString().toLowerCase();
                        final String query = _searchQuery.toLowerCase();
                        if (!localizedName.contains(query) && !nameZh.contains(query) && !nameEn.contains(query)) {
                            return false; 
                          }
                      }
                      return true;
                    }).toList();

                    if (filteredDocs.isEmpty) {
                      return Center(
                        child: Text(
                          // 🌟 核心修正：查無結果提示字動態語系化
                          _t('no_ingredient_match'),
                          style: const TextStyle(color: Colors.black38, fontSize: 15),
                        ),
                      );
                    }

                    return ListView.builder(
                      padding: const EdgeInsets.all(20),
                      itemCount: filteredDocs.length,
                      itemBuilder: (context, index) {
                        final doc = filteredDocs[index];
                        final String ingId = doc.id;
                        final bool isChecked = checkedIds.contains(ingId);

                        // 依據目前介面語系動態決定食材卡片顯示中文 or 英文名稱
                        final String displayListName = LanguageHelper.getIngredientName(doc.data() as Map<String, dynamic>, _currentLanguage);

                        return Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 16,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    Container(
                                      width: 32, height: 32,
                                      decoration: BoxDecoration(
                                        color: isFav ? const Color.fromRGBO(70, 198, 149, 1) : const Color(0xFFFC8383),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          displayListName,
                                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              
                              // Checkbox 勾選聯動
                              GestureDetector(
                                onTap: () async {
                                  if (isChecked) {
                                    await _prefService.deletePreference(
                                      userId: _currentUid, 
                                      ingredientId: ingId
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
                                  width: 26, height: 26,
                                  decoration: BoxDecoration(
                                    color: isChecked ? themeColor : Colors.white,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isChecked ? themeColor : Colors.black26, 
                                      width: 1.5
                                    ),
                                  ),
                                  child: isChecked 
                                      ? const Icon(Icons.check, color: Colors.white, size: 18) 
                                      : null,
                                ),
                              )
                            ],
                          ),
                        );
                      },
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