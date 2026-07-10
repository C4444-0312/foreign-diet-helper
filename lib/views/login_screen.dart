import 'dart:ui';
import 'package:flutter/material.dart';
import '../services/auth_service.dart'; // 💡 完美保留你原始的功能引進
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService(); // 💡 功能不變
  bool _isLoading = false; // 💡 功能不變

  Future<void> _handleGoogleSignIn() async { // 💡 登入核心功能與跳轉邏輯完美保留
    setState(() => _isLoading = true);
    
    try {
      final userCredential = await _authService.signInWithGoogle();
      if (userCredential != null) {
        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (context) => const HomeScreen()),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('登入失敗: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFFFF), // background: #FFFFFF;
      body: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 375,
            height: 812,
            child: Stack(
              children: [
                // ---------------- ✨ 完美還原：背景 6 顆幻彩高斯模糊發光球 ----------------
                
                // Ellipse 2 (左上綠光暈)
                _buildBlurEllipse(
                  left: -16, top: -14, width: 70, height: 70, blurRadius: 75,
                  colors: const [Color(0xFF46F080), Color(0x2646F08A)],
                ),
                // Ellipse 4 (右上黃綠光暈)
                _buildBlurEllipse(
                  left: 304, top: 331, width: 118, height: 118, blurRadius: 75,
                  colors: const [Color(0xFFEDF046), Color(0x26F0E946)],
                ),
                // Ellipse 1 (右中偏上紫光暈)
                _buildBlurEllipse(
                  left: 333, top: 232, width: 60, height: 60, blurRadius: 75,
                  colors: const [Color(0xFF7C46F0), Color(0x267C46F0)],
                ),
                // Ellipse 12 (中左深紫光暈)
                _buildBlurEllipse(
                  left: 72, top: 210, width: 74, height: 74, blurRadius: 75,
                  colors: const [Color(0xFF5F27FF), Color(0xFFCAB8FF)],
                ),
                // Ellipse 3 (左下藍光暈)
                _buildBlurEllipse(
                  left: -29, top: 540, width: 96, height: 96, blurRadius: 75,
                  colors: const [Color(0xFF46BDF0), Color(0x2646B3F0)],
                ),
                // Ellipse 11 (右下橘黃光暈)
                _buildBlurEllipse(
                  left: 240, top: 767, width: 58, height: 58, blurRadius: 65,
                  colors: const [Color(0xFFF0B646), Color(0x26F0CB46)],
                ),

                // ---------------- 🔍 完美還原：右上角微透光裝飾圖示 (vuesax/bulk/more) ----------------
                Positioned(
                  left: 314,
                  top: 250,
                  width: 24,
                  height: 24,
                  child: Opacity(
                    opacity: 0.15, // 模擬半透明高質感骨架
                    child: Icon(
                      Icons.more_horiz,
                      color: const Color(0xFF24252C).withValues(alpha: 0.4),
                      size: 24,
                    ),
                  ),
                ),

                // ---------------- 🖼️ 完美還原：中央獨立巨大 Google 標誌 (gg icon) ----------------
                Positioned(
                  left: 121,
                  top: 284,
                  width: 119,
                  height: 121.27,
                  child: Image.asset(
                    'assets/images/login/login1.png', // 💡 自動讀取你的官方彩色大 Logo 檔
                    fit: BoxFit.contain,
                  ),
                ),

                // ---------------- 🔘 完美還原：主要 Google 登入按鈕與文字 ----------------
                Positioned(
                  left: 17,
                  top: 460,
                  width: 340,
                  height: 59,
                  child: GestureDetector(
                    onTap: _isLoading ? null : _handleGoogleSignIn, // 💡 點擊互動功能完好如初
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF5F33E1), // background: #5F33E1;
                        borderRadius: BorderRadius.circular(38), // border-radius: 38px;
                        boxShadow: [
                          // 完美整合 CSS 中的雙層奢華光影
                          BoxShadow(
                            color: const Color(0x00000000).withValues(alpha: 0.15), // M3 Elevation Light 5
                            offset: const Offset(0, 8),
                            blurRadius: 12,
                            spreadRadius: 6,
                          ),
                          BoxShadow(
                            color: const Color(0x00000000).withValues(alpha: 0.3), // drop-shadow
                            offset: const Offset(0, 4),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: _isLoading
                          ? const Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              ),
                            )
                          : const Center(
                              child: Text(
                                'Continue with Google',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Archivo', // font-family: 'Archivo';
                                  fontWeight: FontWeight.w700, // font-weight: 700;
                                  fontSize: 20, // font-size: 20px;
                                  color: Color(0xFFF6F1FB), // color: #F6F1FB;
                                  letterSpacing: 1.0, // letter-spacing: 0.05em; (20 * 0.05 = 1.0)
                                ),
                              ),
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

  // 💡 升級版高斯模糊發光球渲染函式
  Widget _buildBlurEllipse({
    required double left,
    required double top,
    required double width,
    required double height,
    required double blurRadius,
    required List<Color> colors,
  }) {
    return Positioned(
      left: left,
      top: top,
      width: width,
      height: height,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ),
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurRadius / 2, sigmaY: blurRadius / 2),
          child: Container(color: Colors.transparent),
        ),
      ),
    );
  }
}