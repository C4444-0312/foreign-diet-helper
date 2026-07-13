import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';

enum ScannerState {
  capture, // Màn hình 1: Xem trước camera thời gian thực và chụp / hoặc chọn ảnh từ album
  confirm, // Màn hình 2: Xác nhận ảnh vừa chụp/chọn và chuẩn bị tải lên
  ocrResult, // Màn hình 3: Danh sách kết quả OCR menu
  detail, // Màn hình 4: Mở rộng xem chi tiết thông tin món ăn
}

class MenuScannerScreen extends StatefulWidget {
  const MenuScannerScreen({super.key});

  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen>
    with WidgetsBindingObserver {
  ScannerState _currentState = ScannerState.capture;
  Uint8List? _imageBytes;
  final ImagePicker _picker = ImagePicker();

  // Các biến cấu hình Camera
  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isFlashOn = false;
  bool _supportFlash =
      true; // Biến cờ kiểm tra khả năng hỗ trợ Flash của phần cứng

  String _selectedDish = "陽春麵";

  // Dữ liệu mock phục vụ hiển thị kết quả
  final List<String> _dishes = ["陽春麵", "餛飩麵", "香菇魚丸麵"];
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
    _initializeCamera();
  }

  // CẬP NHẬT: Khởi tạo camera an toàn, không bị crash bởi torchModeNotSupported
  Future<void> _initializeCamera() async {
    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        _cameraController = CameraController(
          _cameras![0],
          ResolutionPreset.high,
          imageFormatGroup: ImageFormatGroup.jpeg,
          enableAudio: false,
        );

        await _cameraController!.initialize();

        // SỬA LỖI TẠI ĐÂY: Thử bật/tắt flash một cách biệt lập.
        // Nếu lỗi xảy ra ở đây, nó sẽ chỉ chuyển trạng thái _supportFlash = false chứ không làm sập toàn bộ hàm khởi tạo Camera.
        try {
          await _cameraController!.setFlashMode(FlashMode.off);
          _isFlashOn = false;
          _supportFlash = true;
        } catch (flashError) {
          // Khi chạy trên Web/Laptop không có flash, dòng này sẽ hứng lỗi độc lập và bỏ qua êm đẹp
          debugPrint("Thiết bị không hỗ trợ cấu hình Flash: $flashError");
          _supportFlash = false;
        }

        if (!mounted) return;
        setState(() {
          _isCameraInitialized = true;
        });
      }
    } catch (e) {
      debugPrint("Khởi tạo camera thất bại hoàn toàn: $e");
    }
  }

  // Hàm bật/tắt Đèn Flash an toàn
  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized)
      return;

    if (!_supportFlash) {
      debugPrint(
        "Thiết bị không hỗ trợ Đèn Flash (Laptop/Web). Button vô hiệu hóa.",
      );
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
      debugPrint("Lỗi điều khiển Flash: $e");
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
    final CameraController? cameraController = _cameraController;
    if (cameraController == null || !cameraController.value.isInitialized)
      return;

    if (state == AppLifecycleState.inactive) {
      cameraController.dispose();
    } else if (state == AppLifecycleState.resumed) {
      _initializeCamera();
    }
  }

  // Chọn ảnh từ thư viện máy
  Future<void> _pickFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (pickedFile != null) {
        final Uint8List bytes = await pickedFile.readAsBytes();
        if (!mounted) return;
        setState(() {
          _imageBytes = bytes;
          _currentState = ScannerState.confirm;
        });
      }
    } catch (e) {
      debugPrint("Đọc ảnh từ album thất bại: $e");
    }
  }

  // Chụp ảnh trực tiếp từ camera vật lý
  Future<void> _takePicture() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized) {
      debugPrint("Camera chưa được khởi tạo thành công");
      return;
    }
    if (_cameraController!.value.isTakingPicture) {
      return;
    }

    try {
      final XFile picture = await _cameraController!.takePicture();
      final Uint8List bytes = await picture.readAsBytes();

      if (!mounted) return;
      setState(() {
        _imageBytes = bytes;
        _currentState = ScannerState.confirm;
      });
    } catch (e) {
      debugPrint("Chụp ảnh thất bại: $e");
    }
  }

  void _simulateOCR() {
    setState(() {
      _currentState = ScannerState.ocrResult;
    });
  }

  // Hàm reset dọn dẹp ảnh cũ VÀ reload lại camera mới hoàn toàn
  void _resetToCaptureScreen() {
    setState(() {
      _imageBytes = null;
      _currentState = ScannerState.capture;
      _isCameraInitialized = false;
    });
    _initializeCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            //background gradient colors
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
    // 判斷目前是否在 OCR 結果頁面或菜單詳細頁面
    bool isOcrOrDetail =
        _currentState == ScannerState.ocrResult ||
        _currentState == ScannerState.detail;

    return Padding(
      // Top bar 外層間距
      padding: const EdgeInsets.only(left: 16, right: 16, top: 10),

      // 讓 Stack 撐滿整個螢幕寬度
      child: SizedBox(
        width: double.infinity,

        child: Stack(
          alignment: Alignment.center,

          children: [
            // ==============================
            // Element 1: 返回按鈕 (Back Button)
            // 位置：左上角
            // 功能：OCR結果頁返回上一頁
            // ==============================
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
                      // 如果目前在詳細頁，返回 OCR 結果頁
                      if (_currentState == ScannerState.detail) {
                        _currentState = ScannerState.ocrResult;
                      }
                      // 否則返回確認頁
                      else {
                        _currentState = ScannerState.confirm;
                      }
                    });
                  },
                ),
              ),

            // ==============================
            // Element 2: 標題文字 (Title)
            // 位置：畫面中央
            // ==============================
            const Text(
              'Menu Scanner',
              style: TextStyle(
                fontFamily: 'Lexend Deca',
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Color(0xFF24252C),
              ),
            ),

            // ==============================
            // Element 3: 關閉按鈕 (Close Button)
            // 位置：右上角
            // 功能：返回拍攝畫面
            // ==============================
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

  // ==================== [ MÀN HÌNH 1: PREVIEW CAMERA ] ====================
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
                    return SizedBox(
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      child: FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: constraints.maxWidth,
                          height:
                              constraints.maxWidth /
                              _cameraController!.value.aspectRatio,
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

  // ==================== [ MÀN HÌNH 2: XÁC NHẬN HÌNH ẢNH ] ====================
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
              onTap: _simulateOCR,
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
                child: const Icon(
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

  // ==================== [ MÀN HÌNH 3 & 4: DANH SÁCH & CHI TIẾT OCR ] ====================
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
                          //color of detail information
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
