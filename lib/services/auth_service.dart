import 'dart:io'; // 用於自動辨識手機系統語系
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; // 引入 Firestore
import 'package:flutter/foundation.dart'; // 引入 kIsWeb 判斷平台

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final GoogleSignIn _googleSignIn = GoogleSignIn.instance;
  // 宣告 Firestore 實例
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // 監聽使用者登入狀態
  Stream<User?> get user => _auth.authStateChanges();

  // 初始化 GoogleSignIn（僅手機端使用）
  static bool _initialized = false;
  Future<void> initializeGoogleSignIn() async {
    if (_initialized || kIsWeb) return;
    await _googleSignIn.initialize(
      serverClientId:
          '410866759327-urmgqd6qt976rqdip93e4rrmog0h4uav.apps.googleusercontent.com',
    );
    _initialized = true;
  }

  // 觸發 Google 登入
  Future<UserCredential?> signInWithGoogle() async {
    try {
      UserCredential userCredential;

      if (kIsWeb) {
        // Web 端直接使用 Firebase 彈窗登入，避開 google_sign_in_web 限制
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        userCredential = await _auth.signInWithPopup(googleProvider);
      } else {
        // Android / iOS 維持原本流程
        await initializeGoogleSignIn();

        final GoogleSignInAccount? googleUser =
            await _googleSignIn.authenticate();
        if (googleUser == null) return null;

        final GoogleSignInAuthentication googleAuth =
            await googleUser.authentication;

        final OAuthCredential credential = GoogleAuthProvider.credential(
          idToken: googleAuth.idToken,
        );

        userCredential = await _auth.signInWithCredential(credential);
      }

      final User? user = userCredential.user;

      // 核心：如果登入成功，觸發檢查與建立使用者資料的邏輯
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
    final DocumentReference userDocRef = _db.collection('users').doc(user.uid);
    final DocumentSnapshot docSnapshot = await userDocRef.get();

    if (!docSnapshot.exists) {
      print("新用戶首次登入...");

      String detectedLanguage = 'en';
      String detectedNationality = 'US';

      if (!kIsWeb) {
        try {
          String systemLocale = Platform.localeName;
          if (systemLocale.contains('_')) {
            List<String> localeParts = systemLocale.split('_');
            detectedLanguage = localeParts[0];
            detectedNationality = localeParts[1];
          }
        } catch (e) {
          print("系統語系自動辨識失敗，使用預設值: $e");
        }
      }

      await userDocRef.set({
        'user_id': user.uid,
        'role': 'user',
        'name': user.displayName ?? 'New User',
        'email': user.email ?? '',
        'nationality': detectedNationality,
        'preferred_language': detectedLanguage,
        'avatar_url': user.photoURL ?? '',
        'created_at': FieldValue.serverTimestamp(),
      });

      print("新用戶主文件建立成功！");
    } else {
      print("老用戶回歸，直接登入，不重複建立文件。");
    }
  }

  // 登出
  Future<void> signOut() async {
    if (!kIsWeb) {
      await _googleSignIn.signOut();
    }
    await _auth.signOut();
  }
}