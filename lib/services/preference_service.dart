import 'package:cloud_firestore/cloud_firestore.dart';

class PreferenceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// 🔄 【自動 新增 / 修改】完全複製 ERD 四個欄位版本
  Future<void> savePreference({
    required String userId,
    required String ingredientId,
    required String preferenceType, // 'favorite' 或 'hated'
  }) async {
    try {
      // 1. 因為非複合主鍵，必須先乖乖去大資料表撈看看有沒有重複的紀錄 (耗費 API 讀取量)
      final querySnapshot = await _db
          .collection('user_preference')
          .where('user_id', isEqualTo: userId)
          .where('ingredient_id', isEqualTo: ingredientId)
          .get();

      if (querySnapshot.docs.isNotEmpty) {
        // 2. 如果存在，就進行修改 (UPDATE)
        final docId = querySnapshot.docs.first.id;
        await _db.collection('user_preference').doc(docId).update({
          'preference_type': preferenceType,
        });
        print("🔄 [組員樣式] 成功修改偏好");
      } else {
        // 3. 如果不存在，新增一筆全新文件 (INSERT)
        final newDocRef = _db.collection('user_preference').doc(); // 自動生成隨機 ID
        
        // 🌟 完美塞入她要的 4 個 exact 欄位
        await newDocRef.set({
          'pref_id': newDocRef.id,          // 飲食習慣ID (PK)
          'user_id': userId,                // 使用者 (FK)
          'ingredient_id': ingredientId,    // 食材 (FK)
          'preference_type': preferenceType, // 類別 ('favorite'/'hated')
        });
        print("➕ [組員樣式] 成功新增全新偏好，pref_id: ${newDocRef.id}");
      }
    } catch (e) {
      print("❌ 儲存偏好失敗: $e");
    }
  }

  /// ❌ 【自動 刪除】
  Future<void> deletePreference({
    required String userId,
    required String ingredientId,
  }) async {
    try {
      // 依據 user_id 和 ingredient_id 條件查出來再刪除
      final querySnapshot = await _db
          .collection('user_preference')
          .where('user_id', isEqualTo: userId)
          .where('ingredient_id', isEqualTo: ingredientId)
          .get();

      for (var doc in querySnapshot.docs) {
        await _db.collection('user_preference').doc(doc.id).delete();
      }
      print("🗑️ [組員樣式] 成功刪除偏好紀錄");
    } catch (e) {
      print("❌ 移除偏好失敗: $e");
    }
  }

  /// 📡 【即時監聽】
  Stream<List<Map<String, dynamic>>> streamUserPreferences(String userId) {
    return _db
        .collection('user_preference')
        .where('user_id', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) => doc.data()).toList();
        });
  }
}