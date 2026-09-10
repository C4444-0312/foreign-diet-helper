import 'package:cloud_firestore/cloud_firestore.dart';

class PreferenceService {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  // 🌟 串流該使用者的單一偏好設定文件（若不存在則提供預設空陣列）
  Stream<Map<String, dynamic>> streamUserPreferences(String userId) {
    if (userId.isEmpty) {
      return Stream.value({'favorite': <String>[], 'hated': <String>[]});
    }

    return _firestore
        .collection('user_preference')
        .where('user_id', isEqualTo: userId)
        .limit(1)
        .snapshots()
        .map((snapshot) {
          if (snapshot.docs.isEmpty) {
            return {'favorite': <String>[], 'hated': <String>[]};
          }
          final data = snapshot.docs.first.data();
          return {
            'pref_id': snapshot.docs.first.id,
            'user_id': data['user_id'] ?? userId,
            'favorite': List<String>.from(data['favorite'] ?? []),
            'hated': List<String>.from(data['hated'] ?? []),
          };
        });
  }

// 🌟 新增食材 ID 到對應陣列，並自動從相反偏好中移除（只保留最後選的）
  Future<void> savePreference({
    required String userId,
    required String ingredientId,
    required String preferenceType, // 'favorite' 或 'hated'
  }) async {
    if (userId.isEmpty || ingredientId.isEmpty) return;

    final query = await _firestore
        .collection('user_preference')
        .where('user_id', isEqualTo: userId)
        .limit(1)
        .get();

    // 取得相反的偏好分類
    final String oppositeType = preferenceType == 'favorite' ? 'hated' : 'favorite';

    if (query.docs.isNotEmpty) {
      // 🌟 原子操作：加入當前偏好，同時從另一個偏好陣列移除
      await query.docs.first.reference.update({
        preferenceType: FieldValue.arrayUnion([ingredientId]),
        oppositeType: FieldValue.arrayRemove([ingredientId]),
      });
    } else {
      // 首次建立使用者偏好文件
      final docRef = _firestore.collection('user_preference').doc();
      await docRef.set({
        'pref_id': docRef.id,
        'user_id': userId,
        'favorite': preferenceType == 'favorite' ? [ingredientId] : [],
        'hated': preferenceType == 'hated' ? [ingredientId] : [],
      });
    }
  }

  // 🌟 從陣列中移除食材 ID (使用 arrayRemove)
  Future<void> deletePreference({
    required String userId,
    required String ingredientId,
    required String preferenceType, // 'favorite' 或 'hated'
  }) async {
    if (userId.isEmpty || ingredientId.isEmpty) return;

    final query = await _firestore
        .collection('user_preference')
        .where('user_id', isEqualTo: userId)
        .limit(1)
        .get();

    if (query.docs.isNotEmpty) {
      await query.docs.first.reference.update({
        preferenceType: FieldValue.arrayRemove([ingredientId]),
      });
    }
  }
}