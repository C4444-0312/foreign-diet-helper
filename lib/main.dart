import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart'; // 🌟 1. 引入 FirebaseAuth
import 'package:shared_preferences/shared_preferences.dart';
import 'views/welcome_screen.dart';
import 'views/home_screen.dart';
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final prefs = await SharedPreferences.getInstance();
  final bool isLoggedInPref = prefs.getBool('is_logged_in') ?? false;
  
  // 🌟 2. 檢查 Firebase 端的驗證狀態
  final User? currentUser = FirebaseAuth.instance.currentUser;

  // 🌟 3. 雙重確認：兩者皆有效才算真正登入
  final bool isActuallyLoggedIn = isLoggedInPref && currentUser != null;

  // 🌟 4. 若狀態不一致（例如 Firebase 已登出但本機標記仍為 true），主動修復本機快取
  if (!isActuallyLoggedIn && isLoggedInPref) {
    await prefs.setBool('is_logged_in', false);
  }

  runApp(MyApp(isLoggedIn: isActuallyLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;

  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Food Adviser',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF5F33E1),
      ),
      home: isLoggedIn ? const HomeScreen() : const WelcomeScreen(),
    );
  }
}