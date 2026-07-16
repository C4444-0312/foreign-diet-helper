import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'; 
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:http/http.dart' as http; 

enum ScannerState {
  capture, 
  confirm, 
  ocrResult, 
  detail, 
}

class MenuScannerScreen extends StatefulWidget {
  final bool isActive; 

  const MenuScannerScreen({
    super.key,
    this.isActive = true, 
  });

  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen>
    with WidgetsBindingObserver {
  ScannerState _currentState = ScannerState.capture;
  Uint8List? _imageBytes;
  final ImagePicker _picker = ImagePicker();

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isFlashOn = false;
  bool _supportFlash = true; 

  // 防止非同步初始化與釋放衝突的保護鎖
  bool _isCameraInitializing = false;

  bool _isOcrLoading = false;
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.chinese); 

  // 💡 預設菜色選擇改為空字串，完全動態生成
  String _selectedDish = "";

  // 💡 徹底移除所有 hardcoded 菜色與介紹，初始皆為空，等待 Qwen 寫入
  List<String> _dishes = [];
  Map<String, String> _dishDescriptions = {};



  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.isActive && _currentState == ScannerState.capture) {
      _initializeCamera();
    }
  }

  @override
  void didUpdateWidget(covariant MenuScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) {
      if (widget.isActive) {
        if (_currentState == ScannerState.capture) {
          _initializeCamera();
        }
      } else {
        _deinitializeCamera();
      }
    }
  }

  // 啟動相機
  Future<void> _initializeCamera() async {
    if (!widget.isActive) {
      debugPrint("📷 [相機攔截] 當前分頁非活動狀態，拒絕初始化相機。");
      return;
    }
    if (_isCameraInitializing) return;
    if (_cameraController != null && _cameraController!.value.isInitialized) return;

    setState(() {
      _isCameraInitializing = true;
    });

    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        if (!widget.isActive || _currentState != ScannerState.capture) {
          setState(() {
            _isCameraInitializing = false;
          });
          return;
        }

        final controller = CameraController(
          _cameras![0],
          ResolutionPreset.high, 
          imageFormatGroup: ImageFormatGroup.jpeg,
          enableAudio: false,
        );

        _cameraController = controller;
        await controller.initialize();

        if (!mounted || !widget.isActive || _currentState != ScannerState.capture) {
          await controller.dispose();
          _cameraController = null;
          setState(() {
            _isCameraInitializing = false;
          });
          return;
        }

        try {
          await controller.setFlashMode(FlashMode.off);
          _isFlashOn = false;
          _supportFlash = true;
        } catch (flashError) {
          debugPrint("此設備不支援閃光燈: $flashError");
          _supportFlash = false;
        }

        setState(() {
          _isCameraInitialized = true;
        });
      }
    } catch (e) {
      debugPrint("初始化相機失敗: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isCameraInitializing = false;
        });
      }
    }
  }

  // 強制完全關閉相機
  Future<void> _deinitializeCamera() async {
    if (_cameraController != null) {
      final controller = _cameraController;
      _cameraController = null; 
      if (mounted) {
        setState(() {
          _isCameraInitialized = false;
        });
      }
      await controller!.dispose();
      debugPrint("📷 相機硬體已成功釋放關閉。");
    }
  }

  // 函數啟動/關閉閃光燈
  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      return;
    }

    if (!_supportFlash) {
      debugPrint("此設備不支援閃光燈 (Laptop/Web). 按鈕已禁用。");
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
    _textRecognizer.close(); 
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _deinitializeCamera();
    } else if (state == AppLifecycleState.resumed) {
      if (widget.isActive && _currentState == ScannerState.capture) {
        _initializeCamera();
      }
    }
  }

  // 從相簿中選擇照片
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

  // 直接從物理相機拍攝照片
  Future<void> _takePicture() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      debugPrint("相機尚未成功初始化");
      return;
    }
    if (_cameraController!.value.isTakingPicture) {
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

  static const String geminiApiKey = '';

// ==================== 【第一階段】Gemini 3.5 一次跑完終極版 ====================
  // 💡 拍照後一次性搞定：【全圖雙欄識別】 + 【完美繁體修正】 + 【0延遲美食翻譯與介紹】
  // 💡 透過限縮生成字數，配合 Gemini 3.5 Flash，可在極短時間內全部載入完畢！
  Future<void> _performOCR() async {
    if (_imageBytes == null) return;

    setState(() {
      _isOcrLoading = true;
    });

    try {
      final String base64Image = base64Encode(_imageBytes!);

      final prefs = await SharedPreferences.getInstance();
      final String userLanguage = prefs.getString('user_language') ?? 'English';
      debugPrint("🌐 使用者偏好語言: $userLanguage");

      // 💡 升級網址：使用 v1beta 搭配最新的 gemini-3.5-flash
      final Uri url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash:generateContent?key=$geminiApiKey'
      );

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          "contents": [
            {
              "parts": [
                {
                  "text": "You are an AI Dining Assistant. Analyze this menu image visually and perform a complete extraction, translation, and description in one single step.\n\n"
                           "Strict Instructions:\n"
                           "1. Double-Column Scan: This is a double-column (左右雙欄) menu. Scan systematically from left-to-right, top-to-bottom. Extract EVERY single eatable dish in all sections. Do not skip any item.\n"
                           "2. Noise Filtering: Automatically IGNORE restaurant names (e.g., '中華麵食館'), addresses, phone numbers, table numbers, inner/outer checkmarks, total prices, or currency numbers.\n"
                           "3. OCR Correction: Correct any distorted or misaligned characters into standard Traditional Chinese (Taiwan) names (e.g., '切仔蓮' -> '切仔麵', '韭不水跤' -> '韭菜水餃', '繁菜湯' -> '紫菜湯', '醡醬麵/醉醬麵' -> '醡醬麵', '紅油炒手' -> '紅油抄手').\n"
                           "4. Translation & Short Description: For each identified dish, provide its translated name and an extremely concise, appetizing description in the user's preferred language: '$userLanguage'.\n"
                           "5. Crucial Speed Limit: Each description MUST be strictly under 10-12 words to ensure lightning-fast output generation. Do not write long paragraphs!\n"
                           "6. Cultural Accuracy: Translate Taiwanese dishes accurately based on local food culture (e.g., '切仔麵' is Qie-zai Noodles/Traditional oil noodles in pork broth, NOT hand-cut; '米粉湯' is Rice Noodle Soup in pork bone broth, NOT wheat noodles/beef broth).\n"
                           "7. Never output any Simplified Chinese characters."
                },
                {
                  "inlineData": {
                    "mimeType": "image/jpeg",
                    "data": base64Image
                  }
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
                      "translated_name": {"type": "STRING"},
                      "description": {"type": "STRING"}
                    },
                    "required": ["original_name", "translated_name", "description"]
                  }
                }
              },
              "required": ["items"]
            }
          }
        }),
      ).timeout(const Duration(seconds: 45)); // 💡 給予 45 秒換檔與傳輸安全防線

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = jsonDecode(utf8.decode(response.bodyBytes));
        final String contentJsonStr = responseData['candidates'][0]['content']['parts'][0]['text'];
        debugPrint("🤖 Gemini 3.5 核心回傳一次性 JSON:\n$contentJsonStr");

        final Map<String, dynamic> aiParsed = jsonDecode(contentJsonStr);
        final List<dynamic> menuItems = aiParsed['items'] ?? [];

        List<String> tempDishes = [];
        Map<String, String> tempDescriptions = {};

        for (var item in menuItems) {
          String original = (item['original_name'] ?? '').toString().trim();
          String translated = (item['translated_name'] ?? '').toString().trim();
          String desc = (item['description'] ?? '').toString().trim();
          
          if (original.isNotEmpty && original != "無" && original != "None") {
            tempDishes.add(original);
            // 💡 一次全部預載：在拍照時就已經將全部介紹排版並存入快取記憶體！
            tempDescriptions[original] = "$translated\n\n$desc";
          }
        }

        setState(() {
          _dishes = tempDishes;
          _dishDescriptions = tempDescriptions; // 載入所有介紹
          _selectedDish = ""; // 預設不選取任何菜
          _currentState = ScannerState.ocrResult;
        });

      } else {
        throw Exception("Gemini API 連線失敗，狀態碼: ${response.statusCode}\n內容: ${response.body}");
      }

    } catch (e) {
      debugPrint("❌ Gemini 3.5 視覺分析異常: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isOcrLoading = false;
        });
      }
    }
  }

  // ==================== 【第二階段】輔助防空 ====================
  // 💡 由於拍照時已經把「全部介紹」預載存好了，這裡直接 0 毫秒秒讀，什麼都不需要做！
  bool _isDetailLoading = false;
  Future<void> _fetchDishDetail(String dishName) async {
    // 直接返回，UI 段點選 Detail 的瞬間，介紹會 100% 毫秒級展開，體驗極致絲滑！
    return;
  }

  // 💡 點選 Close 返回相機時，強制重置所有狀態與上一次的辨識結果
  void _resetToCaptureScreen() {
    setState(() {
      _imageBytes = null;
      _currentState = ScannerState.capture;
      _dishes = [];           
      _dishDescriptions = {}; 
      _selectedDish = "";     
    });
    if (widget.isActive) {
      _initializeCamera(); 
    }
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
              Color.fromRGBO(255, 201, 235, 0.5),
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
    bool isOcrOrDetail =
        _currentState == ScannerState.ocrResult ||
        _currentState == ScannerState.detail;

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 10),
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isOcrOrDetail)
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
                      if (_currentState == ScannerState.detail) {
                        _currentState = ScannerState.ocrResult;
                      } else {
                        _currentState = ScannerState.confirm;
                      }
                    });
                  },
                ),
              ),
            const Text(
              'Menu Scanner',
              style: TextStyle(
                fontFamily: 'Lexend Deca',
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF24252C),
              ),
            ),
            if (isOcrOrDetail)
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
      case ScannerState.ocrResult:
        return _buildOcrResultScreen(showDetail: false);
      case ScannerState.detail:
        return _buildOcrResultScreen(showDetail: true);
    }
  }

  Widget _buildCaptureScreen() {
    return Column(
      children: [
        const Text(
          'Point your camera at a Traditional Chinese menu to analyze ingredients automatically.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 14, color: Color(0xFF6E6A7C)),
        ),
        const SizedBox(height: 30),

        _buildImageContainer(
          height: 340,
          child: _isCameraInitialized && _cameraController != null
              ? LayoutBuilder(
                  builder: (context, constraints) {
                    final double cameraRatio = _cameraController!.value.aspectRatio;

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
              : const Center(
                  child: CircularProgressIndicator(color: Color(0xFF5F33E1)),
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
                  color: const Color(0xFFC2B2FF),
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(6.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF9E85FF),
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
              color: _isFlashOn
                  ? const Color(0xFFFFB300)
                  : const Color(0xFF5F33E1),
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
              onTap: _isOcrLoading ? null : _performOCR, 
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
                    ),
                  ],
                ),
                child: _isOcrLoading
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

  Widget _buildOcrResultScreen({required bool showDetail}) {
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
                        _dishes.isEmpty ? Icons.error_outline_rounded : Icons.assignment_turned_in_rounded,
                        color: const Color(0xFF5F33E1),
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _dishes.isEmpty ? 'Analysis Failed' : 'Analysis Complete',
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

        // 如果沒有偵測到菜名，顯示 Empty State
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
                  color: Colors.black.withValues(alpha:(0.04)),
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                )
              ]
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.no_photography_rounded,
                  size: 64,
                  color: Color(0xFFC2B2FF),
                ),
                const SizedBox(height: 16),
                const Text(
                  "No Dishes Detected",
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF24252C),
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  "The AI model couldn't extract any valid food items from the menu. Please try taking a clearer photo with better lighting.",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    color: Color(0xFF6E6A7C),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _resetToCaptureScreen,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text("Retake Photo"),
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
          // 有成功擷取到菜名，正常渲染動態清單
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _dishes.length,
            itemBuilder: (context, index) {
              String dishName = _dishes[index];
              bool isExpanded = showDetail && _selectedDish == dishName;

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha:0.04),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              dishName,
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF24252C),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedDish = dishName;
                                _currentState = ScannerState.detail;
                              });
                              // 💡 關鍵修正：當點擊其它菜色、按下 'Detail' 時，立刻觸發介紹 API！
                              _fetchDishDetail(dishName); 
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF0EBFF),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Text(
                                'Detail',
                                style: TextStyle(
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
                        // 💡 核心優化 UX：若正在向本地大模型載入介紹，展開處顯示「白色轉圈圈」，防止硬體換檔卡頓體驗
                        child: _isDetailLoading && (!_dishDescriptions.containsKey(dishName) || _dishDescriptions[dishName]!.isEmpty)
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
                            : Text(
                                _dishDescriptions[dishName] ?? 'No description provided by AI.',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  height: 1.5,
                                  fontWeight: FontWeight.w500,
                                  shadows: [
                                    Shadow(
                                      offset: Offset(1.0, 1.5),
                                      blurRadius: 3.0,
                                      color: Color(0xBF000000),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                  ],
                ),
              );
            },
          ),

        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          height: 56,
          decoration: BoxDecoration(
            color: const Color(0xFF5F33E1),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Center(
            child: Text(
              'Ask AI Food Advisor',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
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
          ),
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
      errorBuilder: (context, error, stackTrace) {
        return const Center(
          child: Icon(
            Icons.broken_image_rounded,
            color: Colors.white54,
            size: 64,
          ),
        );
      },
    );
  }
}