import 'package:flutter/material.dart';
import 'login_screen.dart'; 

class StartScreen extends StatelessWidget {
  const StartScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF), 
      body: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 375,
            height: 812,
            child: Stack(
              children: [
                // ---------------- 背景模糊裝飾圓圈 (Ellipses) ----------------
                
                // Ellipse 4 (右上黃綠光暈)
                _buildBlurEllipse(
                  left: 263, top: -20, width: 90, height: 90,
                  color: const Color(0xFFEDF046).withValues(alpha: 0.5), 
                ),
                // Ellipse 2 (左上綠光暈)
                _buildBlurEllipse(
                  left: -30, top: 110, width: 90, height: 90,
                  color: const Color(0xFF46F080).withValues(alpha: 0.35), 
                ),
                // Ellipse 1 (右中藍光暈)
                _buildBlurEllipse(
                  left: 320, top: 220, width: 80, height: 80,
                  color: const Color(0xFF2555FF).withValues(alpha: 0.35), 
                ),
                // Ellipse 3 (左中青藍光暈)
                _buildBlurEllipse(
                  left: 60, top: 410, width: 80, height: 80,
                  color: const Color(0xFF46BDF0).withValues(alpha: 0.25), 
                ),
                // Ellipse 11 (右下橘黃光暈)
                _buildBlurEllipse(
                  left: 230, top: 750, width: 80, height: 80,
                  color: const Color(0xFFF0B646).withValues(alpha: 0.25), 
                ),

                // ---------------- 靜態圖片區 (Assets - 完全保留原始三圖重疊拼貼) ----------------
                
                // start3.png (左上美食圖)
                Positioned(
                  left: 30,
                  top: 72,
                  width: 168,
                  height: 178,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: Image.asset('assets/images/start/start3.png', fit: BoxFit.cover),
                  ),
                ),
                
                // start1.png (右上主視覺圖)
                Positioned(
                  left: 189,
                  top: 161,
                  width: 176,
                  height: 213,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(40),
                    child: Image.asset('assets/images/start/start1.png', fit: BoxFit.cover),
                  ),
                ),
                
                // start2.png (左下地圖導航圖)
                Positioned(
                  left: 34,
                  top: 273,
                  width: 163,
                  height: 193,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(50),
                    child: Image.asset('assets/images/start/start2.png', fit: BoxFit.cover),
                  ),
                ),

                // ---------------- 文字標題區 ----------------
                
                // 💡 修正 1：FOREIGNER FIND FOOD APP 改用 RichText 渲染出專屬「亮紫色」
                Positioned(
                  left: 13,
                  top: 500, 
                  width: 351,
                  height: 41,
                  child: Align(
                    alignment: Alignment.center,
                    child: RichText(
                      textAlign: TextAlign.center,
                      text: const TextSpan(
                        style: TextStyle(
                          fontFamily: 'Lexend Deca',
                          fontWeight: FontWeight.bold,
                          fontSize: 24,
                          letterSpacing: 0.5,
                        ),
                        children: [
                          TextSpan(
                            text: 'FOREIGNER FIND FOOD ',
                            style: TextStyle(color: Color(0xFF5F33E1)), // 💡 精準紫色高亮
                          ),
                          TextSpan(
                            text: 'APP',
                            style: TextStyle(color: Color(0xFF24252C)), // 保持純黑
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // 💡 修正 2：放寬 width 到 351，微調 left 至 12，解決 Time 消失與斷行問題
                const Positioned(
                  left: 12,
                  top: 550, 
                  width: 351,
                  height: 25,
                  child: Text(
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

                // ---------------- 按鈕與互動區 ----------------
                
                // 按鈕下方的紫色環境光陰影
                Positioned(
                  left: 45,
                  top: 720,
                  width: 285,
                  height: 10,
                  child: Container(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5F33E1).withValues(alpha: 0.4), 
                          blurRadius: 20,
                          spreadRadius: 8,
                        )
                      ]
                    ),
                  ),
                ),

                // Let's Start 按鈕本體
                Positioned(
                  left: 22,
                  top: 687,
                  width: 331,
                  height: 52,
                  child: GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(builder: (context) => const LoginScreen()),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF5F33E1), 
                        borderRadius: BorderRadius.circular(14), // 對齊引導卡片一致的 14 圓角
                      ),
                      child: const Stack(
                        children: [
                          // 核心文字水平完美置中
                          Center(
                            child: Text(
                              'Let’s Start',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          // 💡 修正 3：改為靠右對齊的純白色右向箭頭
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
            ),
          ),
        ),
      ),
    );
  }

  // 產生背景高斯模糊光暈的封裝函式 (完全保留原始定義)
  Widget _buildBlurEllipse({
    required double left,
    required double top,
    required double width,
    required double height,
    required Color color,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: color,
              blurRadius: 40, 
              spreadRadius: 20,
            ),
          ],
        ),
      ),
    );
  }
}