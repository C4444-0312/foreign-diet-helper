import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/gemini_proxy_service.dart';

enum ScannerState { capture, confirm, menuResult, detail }

class MenuScannerScreen extends StatefulWidget {
  final bool isActive;
  final Function(List<String>, Map<String, bool>, Map<String, List<dynamic>>)?
      onAskAI;

  const MenuScannerScreen({
    super.key,
    this.isActive = true,
    this.onAskAI,
  });

  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen>
    with WidgetsBindingObserver {
  Map<String, List<dynamic>> _databaseDishIngredients = {};
  ScannerState _currentState = ScannerState.capture;
  Uint8List? _imageBytes;
  final ImagePicker _picker = ImagePicker();

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isFlashOn = false;
  bool _supportFlash = true;
  bool _needsReinitAfterResume = false; // 🌟 新增：記錄等待權限期間是否已切回前景
  bool _isCameraInitializing = false;
  bool _isMenuAnalyzing = false;
  bool _cameraPermissionDenied = false; // 🌟 新增：紀錄相機權限是否被拒絕

  String _selectedDish = "";
  List<String> _dishes = [];
  Map<String, String> _dishDescriptions = {};

  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};
  Map<String, bool> _dishInDatabase = {};

  static const List<String> _candidateModels = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-2.5-flash-lite'
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadTranslations();
    if (widget.isActive && _currentState == ScannerState.capture) {
      _initializeCamera();
    }
  }

  Future<void> _loadTranslations() async {
    final prefs = await SharedPreferences.getInstance();
    _currentLanguage = prefs.getString('user_language') ?? 'English';
    try {
      final String jsonContent = await DefaultAssetBundle.of(context)
          .loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() {
          _localizedStrings = totalMap[_currentLanguage];
        });
      }
    } catch (e) {
      debugPrint("❌ 載入掃描頁翻譯失敗: $e");
    }
  }

  String _t(String key) => _localizedStrings[key] ?? key;

  @override
  void didUpdateWidget(covariant MenuScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        if (_currentState == ScannerState.capture) _initializeCamera();
      } else {
        _deinitializeCamera();
      }
    }
  }

  Future<void> _initializeCamera() async {
    if (!widget.isActive || _isCameraInitializing || _cameraPermissionDenied) {
      return;
    }
    if (_cameraController != null && _cameraController!.value.isInitialized) {
      return;
    }

    setState(() {
      _isCameraInitializing = true;
    });

    CameraController? controller;

    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        if (!widget.isActive || _currentState != ScannerState.capture) {
          return;
        }

        controller = CameraController(
          _cameras![0],
          ResolutionPreset.high,
          imageFormatGroup: ImageFormatGroup.jpeg,
          enableAudio: false,
        );

        _cameraController = controller;
        await controller.initialize();

        // 若初始化完成時已離開頁面、退到背景或物件已銷毀，則釋放相機
        final lifecycleState = WidgetsBinding.instance.lifecycleState;
        final bool isAppInBackground =
            lifecycleState == AppLifecycleState.paused ||
                lifecycleState == AppLifecycleState.detached;

        if (!mounted ||
            !widget.isActive ||
            _currentState != ScannerState.capture ||
            isAppInBackground ||
            _cameraController != controller) {
          await controller.dispose();
          if (_cameraController == controller) {
            _cameraController = null;
          }
          return;
        }

        try {
          await controller.setFlashMode(FlashMode.off);
          _isFlashOn = false;
          _supportFlash = true;
        } catch (_) {
          _supportFlash = false;
        }

        setState(() {
          _isCameraInitialized = true;
          _cameraPermissionDenied = false;
          _needsReinitAfterResume = false;
        });
      }
    } on CameraException catch (e) {
      debugPrint("初始化相機失敗: $e");
      if (controller != null) {
        await controller.dispose();
        if (_cameraController == controller) {
          _cameraController = null;
        }
      }
      if (e.code == 'CameraAccessDenied' ||
          e.code == 'CameraAccessDeniedWithoutPrompt') {
        if (mounted) {
          setState(() {
            _cameraPermissionDenied = true;
            _needsReinitAfterResume = false;
          });
        }
      }
    } catch (e) {
      debugPrint("初始化相機失敗: $e");
      if (controller != null) {
        await controller.dispose();
        if (_cameraController == controller) {
          _cameraController = null;
        }
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
        });

        // 🌟 若使用者按確認後已切回前景，但前一次初始化剛好失敗或被取消，立即補初始化一次
        if (_needsReinitAfterResume &&
            !_isCameraInitialized &&
            !_cameraPermissionDenied &&
            widget.isActive &&
            _currentState == ScannerState.capture) {
          _needsReinitAfterResume = false;
          Future.microtask(() => _initializeCamera());
        }
      }
    }
  }

  Future<void> _deinitializeCamera() async {
    final controller = _cameraController;
    _cameraController = null;
    if (mounted && _isCameraInitialized) {
      setState(() {
        _isCameraInitialized = false;
      });
    }
    if (controller != null) {
      try {
        await controller.dispose();
      } catch (e) {
        debugPrint("釋放相機資源錯誤: $e");
      }
    }
  }

  Future<void> _toggleFlash() async {
    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        !_supportFlash) {
      return;
    }
    try {
      if (_isFlashOn) {
        await _cameraController!.setFlashMode(FlashMode.off);
      } else {
        await _cameraController!.setFlashMode(FlashMode.torch);
      }
      setState(() {
        _isFlashOn = !_isFlashOn;
      });
    } catch (e) {
      debugPrint("控制閃光燈錯誤: $e");
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      // 🌟 正在初始化（例如系統正在顯示相機權限彈窗）時，不可提早銷毀 controller
      if (!_isCameraInitializing) {
        _deinitializeCamera();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (widget.isActive && _currentState == ScannerState.capture) {
        if (_isCameraInitializing) {
          // 若按下允許時初始化尚未結束，標記結束後若未成功則自動補啟
          _needsReinitAfterResume = true;
        } else {
          _initializeCamera();
        }
      }
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (pickedFile != null) {
        final Uint8List bytes = await pickedFile.readAsBytes();
        await _deinitializeCamera();
        if (!mounted) return;
        setState(() {
          _imageBytes = bytes;
          _currentState = ScannerState.confirm;
        });
      }
    } catch (e) {
      debugPrint("從相簿讀取照片失敗: $e");
    }
  }

  Future<void> _takePicture() async {
    if (_cameraPermissionDenied) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_t('camera_permission_desc')),
            backgroundColor: const Color(0xFFD33925),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    if (_cameraController == null ||
        !_cameraController!.value.isInitialized ||
        _cameraController!.value.isTakingPicture) {
      return;
    }

    try {
      final XFile picture = await _cameraController!.takePicture();
      final Uint8List bytes = await picture.readAsBytes();
      await _deinitializeCamera();
      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _currentState = ScannerState.confirm;
      });
    } catch (e) {
      debugPrint("拍攝照片失敗: $e");
    }
  }

  // ==================== 🧠 核心: Gemini 多模態視覺分析（透過 Cloudflare Worker）====================
  Future<void> _analyzeMenuImage() async {
    if (_imageBytes == null) return;
    setState(() {
      _isMenuAnalyzing = true;
    });

    try {
      final String base64Image = base64Encode(_imageBytes!);

      final Map<String, dynamic> requestPayload = {
        "contents": [
          {
            "parts": [
              {
                "text":
                    "You are an AI Dining Assistant. Analyze this menu image visually and perform a complete extraction and short description in one single step.\n\n"
                        "Strict Instructions:\n"
                        "1. Double-Column Scan: Scan systematically from left-to-right, top-to-bottom. Extract EVERY single eatable dish.\n"
                        "2. Noise Filtering: Automatically IGNORE restaurant names, prices, checkboxes, table numbers, etc.\n"
                        "3. Category & Base-Dish Combination (CRITICAL): Taiwanese menus often list toppings, flavors, or add-ons under a category header (e.g., '加蛋', '加蔬菜', '加起士' under '原味抓餅'; '巧克力', '花生' under '吐司/厚片/鬆餅'; '蘑菇', '黑胡椒' under '鐵板麵'). Whenever a sub-item is an add-on, flavor, or incomplete modifier, you MUST combine its parent category/base dish into 'original_name' so every item is a complete standalone dish name (e.g., output '抓餅加蛋', '抓餅加蔬菜', '巧克力吐司/厚片/鬆餅', '蘑菇鐵板麵' instead of just '加蛋', '巧克力', or '蘑菇'). Also normalize characters into standard Traditional Chinese (Taiwan).\n"
                        "4. Short Description: For each dish, provide a concise description in '$_currentLanguage'.\n"
                        "5. Crucial Speed Limit: Each description MUST be strictly under 10-12 words.\n"
                        "6. Never output any Simplified Chinese characters.\n"
                        "7. If the image is too blurry, unreadable, or not a menu, return an empty items array."
              },
              {
                "inlineData": {"mimeType": "image/jpeg", "data": base64Image}
              }
            ]
          }
        ],
        "generationConfig": {
          "responseMimeType": "application/json",
          "responseSchema": {
            "type": "OBJECT",
            "properties": {
              "items": {
                "type": "ARRAY",
                "items": {
                  "type": "OBJECT",
                  "properties": {
                    "original_name": {"type": "STRING"},
                    "description": {"type": "STRING"}
                  },
                  "required": ["original_name", "description"]
                }
              }
            },
            "required": ["items"]
          }
        }
      };

      String? responseBody;
      String lastErrorMessage = '';

      for (String model in _candidateModels) {
        for (int retry = 0; retry <= 2; retry++) {
          late final int statusCode;
          late final String rawBody;
          late final List<int> bodyBytes;
          late final String? retryAfter;

          try {
            final response = await GeminiProxyService.generateContent(
              model: model,
              requestBody: requestPayload,
              timeoutSec: 60,
            );
            statusCode = response.statusCode;
            rawBody = response.body;
            bodyBytes = response.bodyBytes;
            retryAfter = response.headers['retry-after'];
          } catch (e) {
            if (e is FirebaseAuthException ||
                e.toString().contains('請先登入') ||
                e.toString().contains('無法取得登入憑證')) {
              rethrow;
            }
            lastErrorMessage = e.toString();
            await Future.delayed(const Duration(milliseconds: 1000));
            continue;
          }

          if (statusCode == 200) {
            responseBody = utf8.decode(bodyBytes);
            break;
          }

          if (statusCode == 503) {
            debugPrint("⚠️ 模型 $model 遇 503，等待 ${2000 * (retry + 1)}ms 重試...");
            await Future.delayed(Duration(milliseconds: 2000 * (retry + 1)));
            continue;
          }

          // 401、413 與 Worker 端 UID 限流（帶 Retry-After）換模型也不會成功，直接中止
          if (statusCode == 401) {
            throw Exception("登入憑證已失效，請重新登入後再試");
          }
          if (statusCode == 413) {
            throw Exception("圖片檔案過大，請重新拍攝或選擇較小的圖片");
          }
          if (statusCode == 429 &&
              (retryAfter != null || rawBody.contains('Rate limit exceeded'))) {
            throw Exception("操作過於頻繁，請稍候再試");
          }

          lastErrorMessage = "$statusCode - $rawBody";
          break;
        }

        if (responseBody != null) break;
      }

      if (responseBody == null) {
        throw Exception("API 連線錯誤: $lastErrorMessage");
      }

      final Map<String, dynamic> responseData = jsonDecode(responseBody);
      final String contentJsonStr =
          responseData['candidates']?[0]?['content']?['parts']?[0]?['text'] ??
              '{}';
      final Map<String, dynamic> aiParsed = jsonDecode(contentJsonStr);
      final List<dynamic> menuItems = aiParsed['items'] ?? [];

      // 一次性取得 Firestore 菜品對照表，避免逐筆網路查詢造成卡頓
      final dishSnapshot =
          await FirebaseFirestore.instance.collection('dish').get();
      final Map<String, Map<String, dynamic>> dishDbMap = {
        for (var doc in dishSnapshot.docs)
          (doc.data()['name_zh'] ?? ''): doc.data()
      };

      final List<String> tempDishes = [];
      final Map<String, String> tempDescriptions = {};
      final Map<String, bool> tempDbStatus = {};
      final Map<String, List<dynamic>> tempDbIngredients = {};

      int itemIndex = 0;
      for (var item in menuItems) {
        final String original = (item['original_name'] ?? '').toString().trim();
        final String desc = (item['description'] ?? '').toString().trim();

        if (original.isNotEmpty && original != "無" && original != "None") {
          String letterLabel = String.fromCharCode(65 + (itemIndex % 26));
          if (itemIndex >= 26) {
            letterLabel =
                "${String.fromCharCode(65 + (itemIndex ~/ 26 - 1))}$letterLabel";
          }
          final String labeledDishName = "$letterLabel. $original";

          tempDishes.add(labeledDishName);
          tempDescriptions[labeledDishName] = desc;

          final bool exists = dishDbMap.containsKey(original);
          tempDbStatus[labeledDishName] = exists;
          if (exists) {
            tempDbIngredients[labeledDishName] =
                dishDbMap[original]!['ingredients'] ?? [];
          }

          itemIndex++;
        }
      }

      if (mounted) {
        setState(() {
          _dishes = tempDishes;
          _dishDescriptions = tempDescriptions;
          _dishInDatabase = tempDbStatus;
          _databaseDishIngredients = tempDbIngredients;
          _selectedDish = "";
          _currentState = ScannerState.menuResult;
        });
      }
    } catch (e) {
      debugPrint("❌ Gemini 視覺分析或資料庫比對異常: $e");
      if (mounted) {
        final String raw = e.toString().replaceFirst('Exception: ', '');
        final bool isKnownUserMsg =
            raw.contains('請先登入') ||
            raw.contains('登入憑證') ||
            raw.contains('操作過於頻繁') ||
            raw.contains('圖片檔案過大');
        setState(() {
          _dishes = [];
          _dishDescriptions = {};
          _dishInDatabase = {};
          _databaseDishIngredients = {};
          _currentState = ScannerState.menuResult;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "${_t('analysis_failed')}: ${isKnownUserMsg ? raw : '伺服器目前繁忙，請稍後再試。'}",
            ),
            backgroundColor: const Color(0xFFD33925),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isMenuAnalyzing = false;
        });
      }
    }
  }

  void _resetToCaptureScreen() {
    setState(() {
      _imageBytes = null;
      _currentState = ScannerState.capture;
      _dishes = [];
      _dishDescriptions = {};
      _dishInDatabase = {};
      _selectedDish = "";
    });
    if (widget.isActive) _initializeCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color.fromRGBO(255, 251, 242, 1),
              Color.fromRGBO(224, 250, 246, 0.8),
              Color.fromRGBO(255, 201, 235, 0.5)
            ],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 10.0,
                  ),
                  child: _buildMainContent(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    final bool isMenuResultOrDetail =
        _currentState == ScannerState.menuResult ||
            _currentState == ScannerState.detail;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 10),
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isMenuResultOrDetail)
              Positioned(
                left: 0,
                top: 0,
                child: IconButton(
                  icon: const Icon(
                    Icons.reply_rounded,
                    color: Color(0xFF24252C),
                    size: 28,
                  ),
                  onPressed: () {
                    setState(() {
                      _currentState = (_currentState == ScannerState.detail)
                          ? ScannerState.menuResult
                          : ScannerState.confirm;
                    });
                  },
                ),
              ),
            Text(
              _t('menu_scanner_title'),
              style: const TextStyle(
                fontFamily: 'Lexend Deca',
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF24252C),
              ),
            ),
            if (isMenuResultOrDetail)
              Positioned(
                right: 0,
                top: 0,
                child: IconButton(
                  icon: const Icon(
                    Icons.close_rounded,
                    color: Color.fromARGB(255, 71, 7, 126),
                    size: 28,
                  ),
                  onPressed: _resetToCaptureScreen,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent() {
    switch (_currentState) {
      case ScannerState.capture:
        return _buildCaptureScreen();
      case ScannerState.confirm:
        return _buildConfirmScreen();
      case ScannerState.menuResult:
        return _buildMenuResultScreen(showDetail: false);
      case ScannerState.detail:
        return _buildMenuResultScreen(showDetail: true);
    }
  }

  Widget _buildCaptureScreen() {
    return Column(
      children: [
        Text(
          _t('camera_guide_text'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 14, color: Color(0xFF6E6A7C)),
        ),
        const SizedBox(height: 30),
        _buildImageContainer(
          height: 340,
          child: _isCameraInitialized && _cameraController != null
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final double cameraRatio =
                        _cameraController!.value.aspectRatio;
                    return SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: constraints.maxWidth,
                          height: constraints.maxWidth * cameraRatio,
                          child: CameraPreview(_cameraController!),
                        ),
                      ),
                    );
                  },
                )
              : _cameraPermissionDenied
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24.0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.no_photography_rounded,
                                color: Color(0xFFC2B2FF),
                                size: 42,
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              _t('camera_permission_title'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              _t('camera_permission_desc'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton.icon(
                              onPressed: () {
                                setState(() {
                                  _cameraPermissionDenied = false;
                                });
                                _initializeCamera();
                              },
                              icon:
                                  const Icon(Icons.refresh_rounded, size: 18),
                              label: Text(_t('camera_permission_retry')),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF5F33E1),
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 10,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const Center(
                      child:
                          CircularProgressIndicator(color: Color(0xFF5F33E1)),
                    ),
        ),
        const SizedBox(height: 40),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildCircleButton(
              icon: Icons.image_rounded,
              color: const Color(0xFF5F33E1),
              onTap: _pickFromGallery,
            ),
            GestureDetector(
              onTap: _takePicture,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: _cameraPermissionDenied
                      ? const Color(0xFFD1D5DB)
                      : const Color(0xFFC2B2FF),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6.0),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _cameraPermissionDenied
                          ? const Color(0xFF9CA3AF)
                          : const Color(0xFF9E85FF),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
            _buildCircleButton(
              icon: _isFlashOn
                  ? Icons.flash_on_rounded
                  : Icons.flash_off_rounded,
              color: _cameraPermissionDenied
                  ? const Color(0xFF9CA3AF)
                  : (_isFlashOn
                      ? const Color(0xFFFFB300)
                      : const Color(0xFF5F33E1)),
              onTap: _toggleFlash,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildConfirmScreen() {
    return Column(
      children: [
        const SizedBox(height: 45),
        _buildImageContainer(
          height: 340,
          child: SafeBytesImagePreview(imageBytes: _imageBytes),
        ),
        const SizedBox(height: 50),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildCircleButton(
              icon: Icons.delete_outline_rounded,
              color: const Color(0xFFE2E7EE),
              iconColor: Colors.black87,
              onTap: _resetToCaptureScreen,
            ),
            const SizedBox(width: 40),
            GestureDetector(
              onTap: _isMenuAnalyzing ? null : _analyzeMenuImage,
              child: Container(
                width: 84,
                height: 84,
                decoration: const BoxDecoration(
                  color: Color(0xFF8B66FF),
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    )
                  ],
                ),
                child: _isMenuAnalyzing
                    ? const Center(
                        child: CircularProgressIndicator(color: Colors.white),
                      )
                    : const Icon(
                        Icons.file_upload_outlined,
                        color: Colors.white,
                        size: 40,
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMenuResultScreen({required bool showDetail}) {
    return Column(
      children: [
        if (!showDetail) ...[
          Stack(
            alignment: Alignment.center,
            children: [
              _buildImageContainer(
                height: 240,
                child: SafeBytesImagePreview(imageBytes: _imageBytes),
              ),
              Positioned(
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _dishes.isEmpty
                            ? Icons.error_outline_rounded
                            : Icons.assignment_turned_in_rounded,
                        color: const Color(0xFF5F33E1),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _dishes.isEmpty
                            ? _t('analysis_failed')
                            : _t('analysis_complete'),
                        style: const TextStyle(
                          color: Color(0xFF5F33E1),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (_dishes.isEmpty)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 24),
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                )
              ],
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.no_photography_rounded,
                  size: 64,
                  color: Color(0xFFC2B2FF),
                ),
                const SizedBox(height: 16),
                Text(
                  _t('no_dishes_title'),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF24252C),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _t('no_dishes_desc'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6E6A7C),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _resetToCaptureScreen,
                  icon: const Icon(Icons.refresh_rounded),
                  label: Text(_t('retake_photo')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF5F33E1),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _dishes.length,
            itemBuilder: (context, index) {
              final String dishName = _dishes[index];
              final bool isExpanded = showDetail && _selectedDish == dishName;

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    )
                  ],
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // 菜名純文字展示（已移除資料庫無此菜色標籤）
                          Expanded(
                            child: Text(
                              dishName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF24252C),
                                height: 1.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedDish = dishName;
                                _currentState = ScannerState.detail;
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0EBFF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                _t('detail_button'),
                                style: const TextStyle(
                                  color: Color(0xFF5F33E1),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (isExpanded)
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(
                          left: 12,
                          right: 12,
                          bottom: 12,
                        ),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Color.fromRGBO(113, 107, 227, 0.7),
                              Color.fromRGBO(117, 109, 206, 0.7),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _dishDescriptions[dishName] ??
                              'No description provided by AI.',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            height: 1.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () {
            if (_dishes.isEmpty) return;
            widget.onAskAI?.call(
              _dishes,
              _dishInDatabase,
              _databaseDishIngredients,
            );
          },
          child: Container(
            width: double.infinity,
            height: 56,
            decoration: BoxDecoration(
              color: const Color(0xFF5F33E1),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: Text(
                _t('ask_ai_button'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildImageContainer({required Widget child, double height = 340}) {
    return Container(
      width: double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF121212),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 6),
          )
        ],
      ),
      child: ClipRRect(borderRadius: BorderRadius.circular(24), child: child),
    );
  }

  Widget _buildCircleButton({
    required IconData icon,
    required Color color,
    Color iconColor = Colors.white,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        child: Icon(icon, color: iconColor, size: 26),
      ),
    );
  }
}

class SafeBytesImagePreview extends StatelessWidget {
  final Uint8List? imageBytes;
  const SafeBytesImagePreview({super.key, required this.imageBytes});

  @override
  Widget build(BuildContext context) {
    if (imageBytes == null || imageBytes!.isEmpty) {
      return const Center(
        child: Icon(
          Icons.image_not_supported_rounded,
          color: Colors.white54,
          size: 50,
        ),
      );
    }
    return Image.memory(
      imageBytes!,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const Center(
        child: Icon(
          Icons.broken_image_rounded,
          color: Colors.white54,
          size: 64,
        ),
      ),
    );
  }
}