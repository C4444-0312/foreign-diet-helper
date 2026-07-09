import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'start_screen.dart'; // 💡 替換成你的開始首頁

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  // 💡 點擊最後一頁的 Next 時，記錄狀態並跳轉
  void _onFinishWelcome() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isFirstOpen', false); // 註記已經看過了
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const StartScreen()),
      );
    }
  }

  // 處理按鈕點擊
  void _onNextPressed() {
    if (_currentPage < 4) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      _onFinishWelcome();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        // 1. 🔍 完全還原微弱的綠藍漸層背景
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFF7FDF9), // 頂部淡淡微風綠
              Color(0xFFF3F7FE), // 中間柔和白
              Color(0xFFEDF2FD), // 底部淡淡極光藍
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              // 2. 引導圖卡分頁區
              Expanded(
                child: PageView(
                  controller: _pageController,
                  onPageChanged: (index) {
                    setState(() {
                      _currentPage = index;
                    });
                  },
                  children: [
                    _buildPage('assets/images/start/welcome1.png'),
                    _buildPage('assets/images/start/welcome2.png'),
                    _buildPage('assets/images/start/welcome3.png'),
                    _buildPage('assets/images/start/welcome4.png'),
                    _buildPage('assets/images/start/welcome5.png'),
                  ],
                ),
              ),

              // 3. 🔍 還原底部的 Slogan 標語文字
              const Text(
                'Adapt to Taiwan, One Meal at a Time',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Color(0xFF7A869A), // 高級感灰色調
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 32),

              // 4. 🔍 完全還原精緻深紫色 Next 按鈕 (帶右白箭頭、微陰影)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 28.0),
                child: Container(
                  width: double.infinity,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18), // 圓角對齊設計圖
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF5E3CE6).withOpacity(0.25),
                        blurRadius: 12,
                        offset: const Offset(0, 5), // 下沉微陰影
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF5E3CE6), // 核心深紫色
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      elevation: 0, // 由外層 Container 控陰影
                    ),
                    onPressed: _onNextPressed,
                    child: Stack(
                      children: [
                        // 中間的 Next 文字
                        const Align(
                          alignment: Alignment.center,
                          child: Text(
                            'Next',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        // 🔍 右側的小白箭頭圖示
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 8.0),
                            child: Image.asset(
                              'assets/images/start/arrow_icon.png', // 註:若無圖片，可用以下原始 Icon 替代
                              width: 18,
                              height: 18,
                              errorBuilder: (context, error, stackTrace) => 
                                const Icon(Icons.keyboard_arrow_right, size: 24, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 36), // 留白對齊底部比例
            ],
          ),
        ),
      ),
    );
  }

  // 頁面生成器：讀取設計圖主圖（去背圖在白色卡片中渲染效果最佳）
  Widget _buildPage(String imagePath) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Center(
        child: Image.asset(
          imagePath,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}