import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../services/auth_service.dart';
import 'start_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 3; // 原始設定在 Home 頁面，對應到 index 3

  @override
  Widget build(BuildContext context) {
    // 從 Firebase 取得使用者資訊
    final User? currentUser = FirebaseAuth.instance.currentUser;
    final AuthService authService = AuthService();

    return Scaffold(
      body: Container(
        // 1. 背景漸層色彩
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFE8F0FE), // Xanh dương nhạt góc trên
              Color(0xFFFFF5E6), // Vàng nhạt ở giữa
              Color(0xFFEAFCEF), // Xanh lá nhạt vùng dưới cùng
            ],
          ),
        ),
        child: SafeArea(
          bottom: false, // 保留底部 dock 按鈕在屏幕邊緣外
          child: Column(
            children: [
              // 可以捲的區域, 避免超出範圍
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 16.0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 2. HEADER: Avatar Google + 名稱 + 登出按鈕
                      Row(
                        children: [
                          // 顯示gg avatar
                          CircleAvatar(
                            radius: 26,
                            backgroundColor: const Color(0xFF5F33E1),
                            backgroundImage: currentUser?.photoURL != null
                                ? NetworkImage(currentUser!.photoURL!)
                                : null,
                            child: currentUser?.photoURL == null
                                ? const Icon(
                                    Icons.person,
                                    color: Colors.white,
                                    size: 26,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 14),
                          // 顯示使用者名稱和登出按鈕
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Hello!',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: Colors.black54,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        currentUser?.displayName ??
                                            'Livia Vaccaro',
                                        style: const TextStyle(
                                          fontSize: 22,
                                          color: Colors.black87,
                                          fontWeight: FontWeight.bold,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    // 登出按鈕
                                    IconButton(
                                      icon: const Icon(
                                        Icons.logout,
                                        color: Color(0xFF5F33E1),
                                      ),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () async {
                                        await authService.signOut();
                                        if (context.mounted) {
                                          Navigator.pushReplacement(
                                            context,
                                            MaterialPageRoute(
                                              builder: (context) =>
                                                  const StartScreen(),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 24),

                      // 3. COUNTRY 國家
                      _buildInfoRow('Country', 'Canada'),
                      const SizedBox(height: 14),

                      // 4. LANGUAGE (語言)
                      _buildInfoRow('Language', 'English'),
                      const SizedBox(height: 28),

                      // 5. EATING PREFERENCES
                      const Text(
                        'Eating preferences',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Favorite & Hated 統計按鈕
                      Row(
                        children: [
                          _buildPreferenceCard(
                            '7',
                            'Favorite',
                            const Color(0xFF86F3C4),
                            const Color(0xFF0D7752),
                          ),
                          const SizedBox(width: 16),
                          _buildPreferenceCard(
                            '5',
                            'Hated',
                            const Color(0xFFFDE2DC),
                            const Color(0xFFD33925),
                          ),
                        ],
                      ),

                      const SizedBox(height: 28),

                      // 6. 食材名單 (Favorite Ingredients list)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Favorite Ingredients list',
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: Colors.black,
                            ),
                          ),
                          // 綠色加號按鈕 (+)
                          Container(
                            decoration: const BoxDecoration(
                              color: Color.fromRGBO(30, 158, 113, 1),
                              shape: BoxShape.circle,
                            ),
                            padding: const EdgeInsets.all(3),
                            child: const Icon(
                              Icons.add,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),

                      // 放食材的container (more 之後要從資料庫存取使用者的偏好食材來顯示)
                      _buildIngredientsContainer([
                        'Pork',
                        'Noodle',
                        'Tomato',
                        'Egg',
                        'Beef',
                        'Pepper',
                        'Sausage',
                      ]),
                    ],
                  ),
                ),
              ),

              // 7. BOTTOM NAVIGATION BAR CUSTOM (最下方4個切換按鈕)
              _buildBottomDock(),
            ],
          ),
        ),
      ),
    );
  }

  // 函數創建信息行小部件 (Country / Language) 深紫色特色
  Widget _buildInfoRow(String title, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(95, 51, 225, 1), // 深紫色標準UI
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(236, 231, 255, 1), // 深紫色背景的白色文字
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              value,
              style: const TextStyle(
                color: Color.fromRGBO(95, 51, 225, 1),
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 函數創建方塊統計按鈕 (Favorite / Hated)
  Widget _buildPreferenceCard(
    String count,
    String label,
    Color bgColor,
    Color textColor,
  ) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Text(
              count,
              style: TextStyle(
                fontSize: 38,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 函數創建食材列表容器 (Favorite Ingredients list)
  Widget _buildIngredientsContainer(List<String> items) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(226, 246, 232, 1).withOpacity(0.6),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: items.map((name) {
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(
                      70,
                      198,
                      149,
                      1,
                    ), // Ô màu xanh lá của từng item
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.black87,
                  ),
                ),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  // 函數創建底部導航欄
  Widget _buildBottomDock() {
    return Container(
      padding: const EdgeInsets.only(top: 12, bottom: 28, left: 24, right: 24),
      decoration: const BoxDecoration(
        color: Color.fromRGBO(
          123,
          143,
          250,
          0.988,
        ), // 紫色 dock having corner radius
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(32),
          topRight: Radius.circular(32),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _buildDockIcon(0, 'assets/images/reuse/ai.png'),
          _buildDockIcon(1, 'assets/images/reuse/camera.png'),
          _buildDockIcon(2, 'assets/images/reuse/map.png'),
          _buildDockIcon(3, 'assets/images/reuse/home.png'),
        ],
      ),
    );
  }

  // Dock 欄中的單一項目圖示（啟動時自動在其周圍建立白色方框）
  Widget _buildDockIcon(int index, String assetPath) {
    final bool isSelected = _selectedIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedIndex = index;
        });
      },
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(10),
          decoration: isSelected
              ? BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                )
              : null,
          child: Image.asset(
            assetPath,
            width: 40,
            height: 40,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }
}
