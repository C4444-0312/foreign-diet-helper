import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('is_logged_in', true);

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const HomeScreen()),
            (route) => false,
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('登入失敗: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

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
                _buildBlurEllipse(
                  left: -16,
                  top: -14,
                  width: 70,
                  height: 70,
                  blurRadius: 75,
                  colors: const [Color(0xFF46F080), Color(0x2646F08A)],
                ),
                _buildBlurEllipse(
                  left: 304,
                  top: 331,
                  width: 118,
                  height: 118,
                  blurRadius: 75,
                  colors: const [Color(0xFFEDF046), Color(0x26F0E946)],
                ),
                _buildBlurEllipse(
                  left: 333,
                  top: 232,
                  width: 60,
                  height: 60,
                  blurRadius: 75,
                  colors: const [Color(0xFF7C46F0), Color(0x267C46F0)],
                ),
                _buildBlurEllipse(
                  left: 72,
                  top: 210,
                  width: 74,
                  height: 74,
                  blurRadius: 75,
                  colors: const [Color(0xFF5F27FF), Color(0xFFCAB8FF)],
                ),
                _buildBlurEllipse(
                  left: -29,
                  top: 540,
                  width: 96,
                  height: 96,
                  blurRadius: 75,
                  colors: const [Color(0xFF46BDF0), Color(0x2646B3F0)],
                ),
                _buildBlurEllipse(
                  left: 240,
                  top: 767,
                  width: 58,
                  height: 58,
                  blurRadius: 65,
                  colors: const [Color(0xFFF0B646), Color(0x26F0CB46)],
                ),

                Positioned(
                  left: 314,
                  top: 250,
                  width: 24,
                  height: 24,
                  child: Opacity(
                    opacity: 0.15,
                    child: Icon(
                      Icons.more_horiz,
                      color: const Color(0xFF24252C).withValues(alpha: 0.4),
                      size: 24,
                    ),
                  ),
                ),

                Positioned(
                  left: 121,
                  top: 284,
                  width: 119,
                  height: 121.27,
                  child: Image.asset(
                    'assets/images/login/login1.png',
                    fit: BoxFit.contain,
                  ),
                ),

                Positioned(
                  left: 17,
                  top: 460,
                  width: 340,
                  height: 59,
                  child: GestureDetector(
                    onTap: _isLoading ? null : _handleGoogleSignIn,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF5F33E1),
                        borderRadius: BorderRadius.circular(38),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(
                              0x00000000,
                            ).withValues(alpha: 0.15),
                            offset: const Offset(0, 8),
                            blurRadius: 12,
                            spreadRadius: 6,
                          ),
                          BoxShadow(
                            color: const Color(
                              0x00000000,
                            ).withValues(alpha: 0.3),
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
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          : const Center(
                              child: Text(
                                'Continue with Google',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Archivo',
                                  fontWeight: FontWeight.w700,
                                  fontSize: 20,
                                  color: Color(0xFFF6F1FB),
                                  letterSpacing: 1.0,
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
          filter: ImageFilter.blur(
            sigmaX: blurRadius / 2,
            sigmaY: blurRadius / 2,
          ),
          child: Container(color: Colors.transparent),
        ),
      ),
    );
  }
}
