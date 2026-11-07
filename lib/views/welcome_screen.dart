import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'start_screen.dart';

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
      backgroundColor: const Color(0xFFFFFFFF),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final double scaleX = constraints.maxWidth / 375;
          final double scaleY = constraints.maxHeight / 812;

          return Stack(
            children: [
              // ==========================================
              // ✨ 1. 背景 5 顆柔和光暈球 (已修復邊緣方形破圖)
              // ==========================================
              Positioned(
                left: -15 * scaleX,
                top: 126 * scaleY,
                child: _buildBlurOrb(70, 70, const Color(0xFF46F080)),
              ),
              Positioned(
                left: 263 * scaleX,
                top: 0 * scaleY,
                child: _buildBlurOrb(70, 70, const Color(0xFFEDF046)),
              ),
              Positioned(
                left: 333 * scaleX,
                top: 232 * scaleY,
                child: _buildBlurOrb(60, 60, const Color(0xFF2555FF)),
              ),
              Positioned(
                left: 76 * scaleX,
                top: 424 * scaleY,
                child: _buildBlurOrb(58, 58, const Color(0xFF46BDF0)),
              ),
              Positioned(
                left: 240 * scaleX,
                top: 767 * scaleY,
                child: _buildBlurOrb(58, 58, const Color(0xFFF0B646)),
              ),

              // ==========================================
              // 📖 2. 主內容滑動區 (5 頁引導圖)
              // ==========================================
              PageView(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                children: [
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome1.png', pageIndex: 1),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome2.png', pageIndex: 2),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome3.png', pageIndex: 3),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome4.png', pageIndex: 4),
                  _buildPageContent(scaleX, scaleY, 'assets/images/start/welcome5.png', pageIndex: 5),
                ],
              ),

              // ==========================================
              // 📝 3. 底部固定副標題文字
              // ==========================================
              Positioned(
                left: 12 * scaleX, 
                top: 593 * scaleY,
                width: 351 * scaleX, 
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
              // 🔘 4. Next 按鈕 (自帶環境光陰影，徹底移除底層方形色塊)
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
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5F33E1).withValues(alpha: 0.35),
                          blurRadius: 18,
                          spreadRadius: 2,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: const Stack(
                      children: [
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

  // 使用 BoxShadow 漫射實現圓形光暈，無生硬邊緣與矩形裁切問題
  Widget _buildBlurOrb(double width, double height, Color color) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.35),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 35,
            spreadRadius: 15,
          ),
        ],
      ),
    );
  }

  Widget _buildPageContent(double scaleX, double scaleY, String imagePath, {required int pageIndex}) {
    final bool isFirst = pageIndex == 1;

    final double imgLeft = isFirst ? 76 : 33;
    final double imgTop = isFirst ? 117 : 120;
    final double imgWidth = isFirst ? 218 : 309;
    final double imgHeight = isFirst ? 281 : 392;

    return Stack(
      children: [
        Positioned(
          left: imgLeft * scaleX,
          top: imgTop * scaleY,
          width: imgWidth * scaleX,
          height: imgHeight * scaleY,
          child: Image.asset(
            imagePath,
            fit: BoxFit.contain,
          ),
        ),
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