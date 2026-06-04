import 'package:flutter/material.dart';
import '../services/auth_service.dart'; 
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final AuthService _authService = AuthService();
  bool _isLoading = false; 

  Future<void> _handleGoogleSignIn() async {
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
      backgroundColor: const Color(0xFFFFFFFF), // 保持純白高質感畫布
      body: Center(
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: 375,
            height: 812,
            child: Stack(
              children: [
                // ---------------- 背景模糊裝飾圓圈 (Ellipses) ----------------
                
                // Ellipse 1 (右中偏上紫光暈)
                _buildBlurEllipse(
                  left: 280, top: 180, width: 90, height: 90,
                  color: const Color(0xFF7C46F0).withValues(alpha: 0.25),
                ),
                // Ellipse 3 (左下藍光暈)
                _buildBlurEllipse(
                  left: -40, top: 520, width: 120, height: 120,
                  color: const Color(0xFF46BDF0).withValues(alpha: 0.3),
                ),

                // ---------------- 標題與歡迎文字 (向下微調優化配重) ----------------
                const Positioned(
                  left: 32,
                  top: 240, // 增加上距，讓純文字在沒有輸入框時顯得更大氣
                  width: 311,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome Back',
                        style: TextStyle(
                          fontSize: 32, // 放大字體，使其成為畫面上半部的核心
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF24252C),
                          letterSpacing: 0.5,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        'Sign in to sync your culinary preferences and explore food safely.',
                        style: TextStyle(
                          fontSize: 15,
                          color: Color(0xFF6E6A7C),
                          height: 1.5, // 調整行高增加閱讀舒適度
                        ),
                      ),
                    ],
                  ),
                ),

                // ---------------- 核心功能：Google 登入互動區 ----------------
                
                // 按鈕下方的紫色發光陰影 (延續 Start UI 奢華感)
                Positioned(
                  left: 45,
                  top: 485,
                  width: 285,
                  height: 10,
                  child: Container(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5F33E1).withValues(alpha: 0.35),
                          blurRadius: 25,
                          spreadRadius: 6,
                        )
                      ]
                    ),
                  ),
                ),

                // Google 登入按鈕本體
                Positioned(
                  left: 22,
                  top: 450, // 完美落在黃金分割點
                  width: 331,
                  height: 56, // 稍微加高，按壓手感更紮實
                  child: GestureDetector(
                    onTap: _isLoading ? null : _handleGoogleSignIn,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF5F33E1), // 換上系統主色調深紫色，點題且吸睛
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: _isLoading
                          ? const Center(
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              ),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                // 白底圓形的 Google 標誌容器，讓彩色標誌在紫色背景上完美跳脫
                                Container(
                                  padding: const EdgeInsets.all(7),
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Image.asset(
                                    'assets/images/login/login1.png', // 讀取你存好的官方 Logo
                                    width: 18,
                                    height: 18,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                const Text(
                                  'Continue with Google',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white, // 文字改為白色以利對比
                                    letterSpacing: 0.2,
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

  // 背景模糊光暈元件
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
              blurRadius: 60,
              spreadRadius: 25,
            ),
          ],
        ),
      ),
    );
  }
}