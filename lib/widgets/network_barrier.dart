import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NetworkBarrier extends StatefulWidget {
  final Widget child;
  const NetworkBarrier({super.key, required this.child});

  @override
  State<NetworkBarrier> createState() => _NetworkBarrierState();
}

class _NetworkBarrierState extends State<NetworkBarrier> {
  bool _isConnected = true;
  bool _isChecking = false;
  StreamSubscription? _subscription;

  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};

  @override
  void initState() {
    super.initState();
    _loadTranslations();
    _checkInitialConnection();
    
    // 即時監聽網路狀態
    _subscription = InternetConnection().onStatusChange.listen((status) {
      final hasInternet = status == InternetStatus.connected;
      if (_isConnected != hasInternet) {
        if (!hasInternet) {
          _loadTranslations(); // 斷網跳出視窗時重新確保語言是最新的
        }
        setState(() {
          _isConnected = hasInternet;
        });
      }
    });
  }

  // 載入多國語言翻譯
  Future<void> _loadTranslations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _currentLanguage = prefs.getString('user_language') ?? 'English';
      final String jsonContent = await rootBundle.loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ NetworkBarrier 載入語系失敗: $e");
    }
  }

  String _t(String key) => _localizedStrings[key] ?? key;

  // 初始進入 App 檢查
  Future<void> _checkInitialConnection() async {
    final bool hasInternet = await InternetConnection().hasInternetAccess;
    if (mounted && _isConnected != hasInternet) {
      setState(() {
        _isConnected = hasInternet;
      });
    }
  }

  // 使用者手動點擊「重新連線」
  Future<void> _retryConnection() async {
    if (_isChecking) return;
    setState(() => _isChecking = true);

    await _loadTranslations(); // 點擊重試時再次確認最新語系
    final bool hasInternet = await InternetConnection().hasInternetAccess;

    if (mounted) {
      setState(() {
        _isConnected = hasInternet;
        _isChecking = false;
      });

      if (!hasInternet) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t('network_retry_failed')),
            duration: const Duration(seconds: 2),
            behavior: SnackBarBehavior.floating,
            backgroundColor: const Color(0xFFD33925),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        // 正常的 App 頁面
        widget.child,

        // 沒有網路時全螢幕覆蓋，阻擋點擊
        if (!_isConnected)
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.7),
              child: PopScope(
                canPop: false, // 禁止 Android 返回鍵關閉
                child: Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 32),
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black26,
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: const BoxDecoration(
                            color: Color(0xFFFEECE9),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.wifi_off_rounded,
                            size: 48,
                            color: Color(0xFFD33925),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          _t('network_lost_title'),
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF24252C),
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _t('network_lost_desc'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            color: Colors.black54,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isChecking ? null : _retryConnection,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5F33E1),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              elevation: 0,
                            ),
                            child: _isChecking
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : Text(
                                    _t('network_retry_btn'),
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}