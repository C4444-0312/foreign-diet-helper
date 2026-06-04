import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'views/start_screen.dart'; // 👉 步驟 1：引入我們寫好的 StartScreen

void main() async {
  // 確保 Flutter 綁定初始化
  WidgetsFlutterBinding.ensureInitialized();

  // 初始化 Firebase
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '外籍人士飲食輔助 APP',
      debugShowCheckedModeBanner: false, // 隱藏右上角的 DEBUG 緞帶，讓畫面更乾淨
      theme: ThemeData(
        // 將專案全局主色調設為你們 UI 的紫色
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF5F33E1)),
        useMaterial3: true,
      ),
      // 👉 步驟 2：將首頁從原本的文字換成 StartScreen()
      home: const StartScreen(), 
    );
  }
}