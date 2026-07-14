import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart'; 
import 'package:path_provider/path_provider.dart'; 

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

  String _selectedDish = "陽春麵";

  List<String> _dishes = ["陽春麵", "餛飩麵", "香菇魚丸麵"];
  final Map<String, String> _dishDescriptions = {
    "陽春麵":
        "A traditional Taiwanese noodle dish known for their simple yet comforting flavor. The dish typically consists of wheat noodles served in a light broth seasoned with soy sauce, fried shallots, sesame oil, white pepper, and topped with chopped spring onions. Depending on the restaurant, it may also include vegetables, braised egg, meatballs, or braised pork sauce.",
    "餛飩麵":
        "Delicious wonton noodles served in a steaming savory broth, accompanied by tender pork-filled wontons and fresh leafy greens, offering a classic comforting taste.",
    "香菇魚丸麵":
        "Savory fish ball noodles featuring aromatic shiitake mushrooms and bouncy, juicy fish balls cooked to perfection in a clear, flavorful seafood-infused broth.",
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // 💡 只有在 isActive 為 true 時才允許啟動相機
    if (widget.isActive && _currentState == ScannerState.capture) {
      _initializeCamera();
    }
  }

  @override
  void didUpdateWidget(covariant MenuScannerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 監聽外層 Tab 的即時切換狀態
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
    // 💡 鐵律防線 1：如果 isActive 為 false，絕對直接攔截，不允許開啟相機！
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
        // 非同步取得後，再次確認是否已被切換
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
        await _deinitializeCamera(); // 選擇照片後立即關閉相機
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

      await _deinitializeCamera(); // 拍攝成功後，立刻釋放相機硬體

      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _currentState = ScannerState.confirm;
      });
    } catch (e) {
      debugPrint("拍攝照片失敗: $e");
    }
  }

  // Google ML Kit 繁體中文 OCR 核心文字辨識 + 智慧過濾
  Future<void> _performOCR() async {
    if (_imageBytes == null) return;

    setState(() {
      _isOcrLoading = true;
    });

    try {
      final Directory tempDir = await getTemporaryDirectory();
      final File tempFile = File('${tempDir.path}/temp_ocr_img.jpg');
      await tempFile.writeAsBytes(_imageBytes!);

      final InputImage inputImage = InputImage.fromFile(tempFile);
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);

      // 💡 關鍵優化 1：將 OCR 抓到的原始文字進行「正規化」
      // 移除換行、空格、阿拉伯數字、特殊符號，只留下純中文字元，徹底解決「陽春麵 50元」這種字串被干擾的問題！
      final String rawText = recognizedText.text;
      final String normalizedText = rawText.replaceAll(RegExp(r'[^\u4e00-\u9fa5]'), '');
      
      debugPrint("🔍 OCR 原始文字:\n$rawText");
      debugPrint("🧼 正規化後文字: $normalizedText");

      // 💡 關鍵優化 2：寬鬆包含比對
      List<String> matchedDishes = [];
      for (String dish in _dishDescriptions.keys) {
        if (normalizedText.contains(dish)) {
          matchedDishes.add(dish);
        }
      }

      setState(() {
        if (matchedDishes.isNotEmpty) {
          _dishes = matchedDishes; 
        } else {
          // 如果真的都沒對上，退回預設名單
          _dishes = ["陽春麵", "餛飩麵", "香菇魚丸麵"];
        }
        _currentState = ScannerState.ocrResult;
      });

    } catch (e) {
      debugPrint("❌ OCR 辨識異常: $e");
      setState(() {
        _currentState = ScannerState.ocrResult; 
      });
    } finally {
      if (mounted) {
        setState(() {
          _isOcrLoading = false;
        });
      }
    }
  }

  void _resetToCaptureScreen() {
    setState(() {
      _imageBytes = null;
      _currentState = ScannerState.capture;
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
                    color: Colors.white.withOpacity(0.9),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(
                    children: [
                      Icon(
                        Icons.assignment_turned_in_rounded,
                        color: Color(0xFF5F33E1),
                        size: 18,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'Analysis Complete',
                        style: TextStyle(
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
                    color: Colors.black.withOpacity(0.04),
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
                        Text(
                          dishName,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF24252C),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            setState(() {
                              _selectedDish = dishName;
                              _currentState = ScannerState.detail;
                            });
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
                      child: Text(
                        _dishDescriptions[dishName] ?? '',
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
            color: Colors.black.withOpacity(0.08),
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