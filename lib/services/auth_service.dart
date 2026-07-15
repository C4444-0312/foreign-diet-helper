import 'dart:io'; // 用於自動辨識手機系統語系
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // 引入 Firestore
import 'package:flutter/foundation.dart';

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  // 宣告 Firestore 實例
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // 監聽使用者登入狀態
  Stream<User?> get user => _auth.authStateChanges();

  // 初始化 GoogleSignIn
  static bool _initialized = false;
  Future<void> initializeGoogleSignIn() async {
    if (_initialized) return;
    await _googleSignIn.initialize(
      clientId:
          '410866759327-urmgqd6qt976rqdip93e4rrmog0h4uav.apps.googleusercontent.com',
    );

    _initialized = true;
  }

  // 觸發 Google 登入
  Future<UserCredential?> signInWithGoogle() async {
    try {
      UserCredential userCredential;

      if (kIsWeb) {
        // Web
        GoogleAuthProvider googleProvider = GoogleAuthProvider();

        userCredential = await FirebaseAuth.instance.signInWithPopup(
          googleProvider,
        );
      } else {
        // Android / iOS
        await initializeGoogleSignIn();

        final GoogleSignInAccount googleUser = await _googleSignIn
            .authenticate();

        final GoogleSignInAuthentication googleAuth = googleUser.authentication;

        final OAuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );

        userCredential = await _auth.signInWithCredential(credential);
      }

      final User? user = userCredential.user;

      if (user != null) {
        await _initializeUserData(user);
      }

      return userCredential;
    } catch (e) {
      print("Google 登入失敗: $e");
      rethrow;
    }
  }

  // 核心私有函式：檢查並建立使用者資料
  Future<void> _initializeUserData(User user) async {
    // 定義該用戶在 Firestore 中的文件路徑，Document ID 直接使用使用者的 uid (也就是 Google ID)
    final DocumentReference userDocRef = _db.collection('user').doc(user.uid);

    // 嘗試讀取該文件
    final DocumentSnapshot docSnapshot = await userDocRef.get();

    // 如果文件不存在，代表是「第一次登入」！
    if (!docSnapshot.exists) {
      print("新用戶首次登入...");

      // 🌟 自動辨識語系與國籍功能
      String detectedLanguage = 'en'; // 預設語言
      String detectedNationality = 'US'; // 預設國籍

      try {
        // Platform.localeName 會回傳如 "zh_TW"、"ja_JP"、"vi_VN" 的字串
        String systemLocale = Platform.localeName;
        if (systemLocale.contains('_')) {
          List<String> localeParts = systemLocale.split('_');
          detectedLanguage = localeParts[0]; // 取得前面的語言代碼 (如: zh)
          detectedNationality = localeParts[1]; // 取得後面的地區/國籍代碼 (如: TW)
        }
      } catch (e) {
        print("系統語系自動辨識失敗，使用預設值: $e");
      }

      // 寫入基本使用者資料（完全符合你的欄位需求）
      await userDocRef.set({
        'user_id': user.uid, // Google ID / Firebase UID
        'role': 'user', // 預設為一般使用者
        'name': user.displayName ?? 'New User', // Google 帳號名稱
        'email': user.email ?? '', // Google 電子郵件
        'nationality': detectedNationality, // 自動辨識出的國籍 (例如: TW)
        'preferred_language': detectedLanguage, // 自動辨識出的優先語言 (例如: zh)
        'avatar_url': user.photoURL ?? '', // Google 帳號頭像網址
        'created_at': FieldValue.serverTimestamp(), // 伺服器時間自動產生
      });

      print("新用戶主文件建立成功！");

      /* 💡 關於子集合 (dietary_preferences)：
       此時不需要寫入任何東西。未來當使用者在 App 的「飲食偏好設定頁面」選了某項食材（例如：討厭香菜）時，
       你只需要在前端呼叫：
       _db.collection('users').doc(user.uid).collection('dietary_preferences').add({ ... });
       這時 dietary_preferences 子集合就會帶著那一筆偏好設定自動在雲端生成！
      */
    } else {
      print("老用戶回歸，直接登入，不重複建立文件。");
    }
  }

  // 登出
  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
