class LanguageHelper {
  /// 將 App 語系名稱轉換為資料庫欄位後綴 (如 name_vn, name_jp)
  static String getLangCode(String language) {
    switch (language) {
      case 'Traditional Chinese': return 'zh';
      case 'Vietnamese': return 'vn';
      case 'Japanese': return 'jp';
      case 'Korean': return 'kr';
      case 'Thai': return 'th';
      case 'Indonesian':
      case 'Indonesian (Bahasa)': return 'id';
      case 'Malay': return 'my';
      case 'Filipino':
      case 'Filipino (Tagalog)': return 'ph';
      case 'Spanish': return 'es';
      case 'French': return 'fr';
      case 'German': return 'de';
      case 'Hindi': return 'in';
      case 'Myanmar':
      case 'Myanmar (Burmese)': return 'mm';
      default: return 'en';
    }
  }

  /// 直接傳入食材 Map 與語系名稱，回傳對應語言的食材名稱
  static String getIngredientName(Map<String, dynamic> ingData, String language) {
    final String code = getLangCode(language);
    final String? localized = ingData['name_$code'];
    if (localized != null && localized.trim().isNotEmpty) {
      return localized;
    }
    return ingData['name_en'] ?? ingData['name_zh'] ?? '';
  }
}