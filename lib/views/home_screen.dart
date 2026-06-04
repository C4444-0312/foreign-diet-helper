import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'start_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // 取得當前於 Firebase 登入的使用者物件
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final AuthService authService = AuthService();

    return Scaffold(
      appBar: AppBar(
        title: const Text('專題主畫面 (HOME)'),
        backgroundColor: const Color(0xFF5F33E1),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await authService.signOut();
              if (context.mounted) {
                // 登出後退回最開始的 START UI
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (context) => const StartScreen()),
                );
              }
            },
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '🎉 成功登入系統！',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            
            // 顯示使用者的大頭貼
            if (currentUser?.photoURL != null)
              Center(
                child: CircleAvatar(
                  radius: 40,
                  backgroundImage: NetworkImage(currentUser!.photoURL!),
                ),
              ),
            const SizedBox(height: 20),

            // 核心：顯示真實的 User ID 用於後續假資料配對
            Card(
              color: const Color(0xFFF2F3F7),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '你的真實 Firebase UserID：',
                      style: TextStyle(fontSize: 14, color: Colors.grey, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 6),
                    SelectableText(
                      currentUser?.uid ?? '未取得 UID',
                      style: const TextStyle(
                        fontSize: 16, 
                        fontWeight: FontWeight.bold, 
                        color: Color(0xFF5F33E1)
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text('目前登入信箱: ${currentUser?.email ?? '未知'}'),
                    Text('目前顯示名稱: ${currentUser?.displayName ?? 'Guest'}'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 30),
            
            const Text(
              '功能模組捷徑 (開發預留區)',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.map, color: Color(0xFF5F33E1)),
              title: const Text('1.0 餐廳地圖系統 (Leaflet)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                // 之後對接地圖頁面
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt, color: Color(0xFF5F33E1)),
              title: const Text('2.0 菜單辨識與 AI 避雷 (OCR + Ollama)'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                // 之後對接掃描頁面
              },
            ),
          ],
        ),
      ),
    );
  }
}