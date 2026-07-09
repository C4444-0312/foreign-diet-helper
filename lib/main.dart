import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'views/welcome_screen.dart';
import 'views/start_screen.dart';

int? isFirstTime;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  SharedPreferences prefs = await SharedPreferences.getInstance();
  
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform, // 如果你有配置 firebase_options.dart
    );
    print("🔥 Firebase 初始化成功！");
  } catch (e) {
    print("❌ Firebase 初始化失敗: $e");
  }
  
  // 讀取是否為第一次進入（預設為 true）
  bool firstOpen = prefs.getBool('isFirstOpen') ?? true;
  print("============= 檢查目前 firstOpen 的值: $firstOpen =============");
  runApp(MyApp(isFirstOpen: firstOpen));
}

class MyApp extends StatelessWidget {
  final bool isFirstOpen;
  const MyApp({super.key, required this.isFirstOpen});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Smart Dining Assistant',
      // 💡 第一次打開進 WelcomeScreen，否則直接進 StartScreen
      home: isFirstOpen ? const WelcomeScreen() : const StartScreen(),
    );
  }
}