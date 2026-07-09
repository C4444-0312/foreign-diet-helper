import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'start_screen.dart'; // 💡 確保指向你的 Start 頁面檔案

class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  void _onFinishWelcome() async {
    SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool('isFirstOpen', false);
    if (mounted) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (context) => const StartScreen()),
      );
    }
  }

  void _onNextPressed() {
    if (_currentPage < 3) {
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
      backgroundColor: const Color(0xFFFFFFFF),
      body: LayoutBuilder(
        builder: (context, constraints) {
          // 以 375x812 設計稿比例為基準進行動態縮放
          final double scaleX = constraints.maxWidth / 375;
          final double scaleY = constraints.maxHeight / 812;

          return Stack(
            children: [
              // ==========================================
              // ✨ 1. 背景 5 顆高斯模糊發光球 (Glassmorphic Orbs)
              // ==========================================
              Positioned(
                left: -15 * scaleX,
                top: 126 * scaleY,
                child: _buildBlurOrb(70, 70, const [Color(0xFF46F080), Color(0x2646F08A)]),
              ),
              Positioned(
                left: 263 * scaleX,
                top: 0 * scaleY,
                child: _buildBlurOrb(70, 70, const [Color(0xEDF046FF), Color(0x26F0E946)]),
              ),
              Positioned(
                left: 333 * scaleX,
                top: 232 * scaleY,
                child: _buildBlurOrb(60, 60, const [Color(0xFF2555FF), Color(0x402555FF)]),
              ),
              Positioned(
                left: 76 * scaleX,
                top: 424 * scaleY,
                child: _buildBlurOrb(58, 58, const [Color(0xFF46BDF0), Color(0x2646B3F0)]),
              ),
              Positioned(
                left: 240 * scaleX,
                top: 767 * scaleY,
                child: _buildBlurOrb(58, 58, const [Color(0xFFF0B646), Color(0x26F0CB46)]),
              ),

              // ==========================================
              // 📖 2. 主內容滑動區 (前 4 頁引導內容)
              // ==========================================
              PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                children: [
                  // 第一頁：特別啟用雙色大標題 (isFirst: true)
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome1.png', isFirst: true),
                  // 其餘頁面：只傳入圖片，不顯示任何文字標題
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome2.png', isFirst: false),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome3.png', isFirst: false),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome4.png', isFirst: false),
                ],
              ),

              // ==========================================
              // 📝 3. 完美修復：底部固定副標題文字 (放寬至 351 確保不折行、不漏字)
              // ==========================================
              Positioned(
                left: 12 * scaleX, // 放寬邊界維持左右對稱居中
                top: 593 * scaleY,
                width: 351 * scaleX, // 💡 關鍵修正：由 251 放大至 351，Time 完美現身不折行
                height: 25 * scaleY,
                child: const Text(
                  'Adapt to Taiwan, One Meal at a Time',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Lexend Deca',
                    fontWeight: FontWeight.w400,
                    fontSize: 14,
                    color: Color(0xFF6E6A7C),
                  ),
                ),
              ),

              // ==========================================
              // 🎆 4. 按鈕獨立高斯模糊陰影層 (Ellipse 17)
              // ==========================================
              Positioned(
                left: 34 * scaleX,
                top: 734 * scaleY,
                child: Container(
                  width: 310 * scaleX,
                  height: 7 * scaleY,
                  decoration: const BoxDecoration(
                    color: Color(0xFF5F33E1),
                  ),
                  child: ClipRRect(
                    child: Container(
                      decoration: BoxDecoration(
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF5F33E1).withValues(alpha: 0.8),
                            blurRadius: 15,
                            spreadRadius: 4,
                          )
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // ==========================================
              // 🔘 5. 主要紫色按鈕與右向前進箭頭 (Rectangle 1)
              // ==========================================
              Positioned(
                left: 22 * scaleX,
                top: 687 * scaleY,
                width: 331 * scaleX,
                height: 52 * scaleY,
                child: GestureDetector(
                  onTap: _onNextPressed,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF5F33E1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Stack(
                      children: [
                        // Next 文字水平置中
                        Center(
                          child: Text(
                            'Next',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Lexend Deca',
                              fontWeight: FontWeight.w600, 
                              fontSize: 19,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        
                        // 靠右對齊的精緻右向箭頭
                        Positioned(
                          right: 22,
                          top: 15,
                          child: Icon(
                            Icons.trending_flat,
                            color: Colors.white,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildBlurOrb(double width, double height, List<Color> colors) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
        ),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
        child: Container(color: Colors.transparent),
      ),
    );
  }

  // 💡 每頁內容渲染器 (現在除了第一頁，其餘頁面一律回傳空容器不顯示大標題)
  Widget _buildPageContent(double scaleX, double scaleY, String imagePath, {required bool isFirst}) {
    return Stack(
      children: [
        // 主圖位置 (logo 1)
        Positioned(
          left: 76 * scaleX,
          top: 117 * scaleY,
          width: 218 * scaleX,
          height: 281 * scaleY,
          child: Image.asset(
            imagePath,
            fit: BoxFit.contain,
          ),
        ),

        // 💡 核心修正：如果是第一頁才渲染黑紫雙色文字大標題，其餘頁面給一個空 SizedBox 保留乾淨視覺
        if (isFirst)
          Positioned(
            left: 13 * scaleX,
            top: 461 * scaleY,
            width: 351 * scaleX,
            child: Column(
              children: [
                const Text(
                  'WELCOME TO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Lexend Deca',
                    fontWeight: FontWeight.w600,
                    fontSize: 24,
                    color: Color(0xFF24252C),
                  ),
                ),
                const SizedBox(height: 2),
                RichText(
                  textAlign: TextAlign.center,
                  text: const TextSpan(
                    style: TextStyle(
                      fontFamily: 'Lexend Deca',
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                    ),
                    children: [
                      TextSpan(
                        text: 'FOREINER FIND FOOD ',
                        style: TextStyle(color: Color(0xFF5F33E1)), 
                      ),
                      TextSpan(
                        text: 'APP',
                        style: TextStyle(color: Color(0xFF24252C)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}