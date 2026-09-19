import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'views/welcome_screen.dart';
import 'views/home_screen.dart';
import 'widgets/network_barrier.dart'; // 🌟 引入剛剛寫好的元件
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  final prefs = await SharedPreferences.getInstance();
  final bool isLoggedInPref = prefs.getBool('is_logged_in') ?? false;
  final User? currentUser = FirebaseAuth.instance.currentUser;
  final bool isActuallyLoggedIn = isLoggedInPref && currentUser != null;

  if (!isActuallyLoggedIn && isLoggedInPref) {
    await prefs.setBool('is_logged_in', false);
  }

  runApp(MyApp(isLoggedIn: isActuallyLoggedIn));
}

class MyApp extends StatelessWidget {
  final bool isLoggedIn;
  const MyApp({super.key, required this.isLoggedIn});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Food Adviser',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        primaryColor: const Color(0xFF5F33E1),
      ),
      // 🌟 在 builder 中封裝 NetworkBarrier，達成全域網路攔截
      builder: (context, child) {
        return NetworkBarrier(
          child: child ?? const SizedBox.shrink(),
        );
      },
      home: isLoggedIn ? const HomeScreen() : const WelcomeScreen(),
    );
  }
}