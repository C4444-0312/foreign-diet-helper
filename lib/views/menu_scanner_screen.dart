import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloud_firestore/cloud_firestore.dart'; 
import 'package:shared_preferences/shared_preferences.dart'; 
import 'package:http/http.dart' as http; 

enum ScannerState { capture, confirm, menuResult, detail }

class MenuScannerScreen extends StatefulWidget {
  final bool isActive; 
  final Function(List<String>, Map<String, bool>, Map<String, List<dynamic>>)? onAskAI;

  static const String geminiApiKey = String.fromEnvironment(
    'GEMINI_API_KEY', 
    defaultValue: '', 
  );
  
  const MenuScannerScreen({
    super.key,
    this.isActive = true, 
    this.onAskAI,
  });

  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen> with WidgetsBindingObserver {
  Map<String, List<dynamic>> _databaseDishIngredients = {};
  ScannerState _currentState = ScannerState.capture;
  Uint8List? _imageBytes;
  final ImagePicker _picker = ImagePicker();

  CameraController? _cameraController;
  List<CameraDescription>? _cameras;
  bool _isCameraInitialized = false;
  bool _isFlashOn = false;
  bool _supportFlash = true; 

  bool _isCameraInitializing = false;
  bool _isMenuAnalyzing = false;

  String _selectedDish = "";
  List<String> _dishes = [];
  Map<String, String> _dishDescriptions = {};

  String _currentLanguage = 'English';
  Map<String, dynamic> _localizedStrings = {};
  Map<String, bool> _dishInDatabase = {}; 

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
      final String jsonContent = await DefaultAssetBundle.of(context).loadString('assets/lang/translations.json');
      final Map<String, dynamic> totalMap = json.decode(jsonContent);
      if (mounted && totalMap.containsKey(_currentLanguage)) {
        setState(() { _localizedStrings = totalMap[_currentLanguage]; });
      }
    } catch (e) {
      debugPrint("❌ 載入掃描頁翻譯失敗: $e");
    }
  }

  String _t(String key) {
    return _localizedStrings[key] ?? key;
  }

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
    if (!widget.isActive) return;
    if (_isCameraInitializing) return;
    if (_cameraController != null && _cameraController!.value.isInitialized) return;

    setState(() { _isCameraInitializing = true; });

    try {
      _cameras = await availableCameras();
      if (_cameras != null && _cameras!.isNotEmpty) {
        if (!widget.isActive || _currentState != ScannerState.capture) {
          setState(() { _isCameraInitializing = false; });
          return;
        }

        final controller = CameraController(
          _cameras![0], ResolutionPreset.high, 
          imageFormatGroup: ImageFormatGroup.jpeg, enableAudio: false,
        );

        _cameraController = controller;
        await controller.initialize();

        if (!mounted || !widget.isActive || _currentState != ScannerState.capture) {
          await controller.dispose(); _cameraController = null;
          setState(() { _isCameraInitializing = false; });
          return;
        }

        try {
          await controller.setFlashMode(FlashMode.off); _isFlashOn = false; _supportFlash = true;
        } catch (_) { _supportFlash = false; }

        setState(() { _isCameraInitialized = true; });
      }
    } catch (e) {
      debugPrint("初始化相機失敗: $e");
    } finally {
      if (mounted) setState(() { _isCameraInitializing = false; });
    }
  }

  Future<void> _deinitializeCamera() async {
    if (_cameraController != null) {
      final controller = _cameraController; _cameraController = null; 
      if (mounted) setState(() { _isCameraInitialized = false; });
      await controller!.dispose();
    }
  }

  Future<void> _toggleFlash() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || !_supportFlash) return;
    try {
      if (_isFlashOn) {
        await _cameraController!.setFlashMode(FlashMode.off);
      } else {
        await _cameraController!.setFlashMode(FlashMode.torch);
      }
      setState(() { _isFlashOn = !_isFlashOn; });
    } catch (e) { debugPrint("控制閃光燈錯誤: $e"); }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cameraController?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive) {
      _deinitializeCamera();
    } else if (state == AppLifecycleState.resumed) {
      if (widget.isActive && _currentState == ScannerState.capture) _initializeCamera();
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final XFile? pickedFile = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 90);
      if (pickedFile != null) {
        final Uint8List bytes = await pickedFile.readAsBytes();
        await _deinitializeCamera(); 
        if (!mounted) return;
        setState(() { _imageBytes = bytes; _currentState = ScannerState.confirm; });
      }
    } catch (e) { debugPrint("從相簿讀取照片失敗: $e"); }
  }

  Future<void> _takePicture() async {
    if (_cameraController == null || !_cameraController!.value.isInitialized || _cameraController!.value.isTakingPicture) return;
    try {
      final XFile picture = await _cameraController!.takePicture();
      final Uint8List bytes = await picture.readAsBytes();
      await _deinitializeCamera(); 
      if (!mounted) return;
      setState(() { _imageBytes = bytes; _currentState = ScannerState.confirm; });
    } catch (e) { debugPrint("拍攝照片失敗: $e"); }
  }

  // ==================== 🧠 核心: Gemini 多模態菜單視覺分析 ====================
  Future<void> _analyzeMenuImage() async {
    if (_imageBytes == null) return;
    setState(() { _isMenuAnalyzing = true; });

    try {
      final String base64Image = base64Encode(_imageBytes!);
      
      final List<String> candidateModels = [
        'gemini-2.0-flash',
        'gemini-2.0-flash-lite',
        'gemini-1.5-flash-latest',
        'gemini-3.6-flash',
      ];

      http.Response? response;
      String lastErrorMessage = '';

      for (String model in candidateModels) {
        final Uri url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent?key=${MenuScannerScreen.geminiApiKey}',
        );

        int retryCount = 0;
        const int maxRetries = 2;

        while (retryCount <= maxRetries) {
          try {
            response = await http.post(
              url,
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                "contents": [
                  {
                    "parts": [
                      {
                        "text": "You are an AI Dining Assistant. Analyze this menu image visually and perform a complete extraction and short description in one single step.\n\n"
                                "Strict Instructions:\n"
                                "1. Double-Column Scan: Scan systematically from left-to-right, top-to-bottom. Extract EVERY single eatable dish.\n"
                                "2. Noise Filtering: Automatically IGNORE restaurant names, prices, checkboxes, etc.\n"
                                "3. Menu Name Normalization: Correct characters into standard Traditional Chinese (Taiwan) names.\n"
                                "4. Short Description: For each dish, provide a concise description in '$_currentLanguage'.\n"
                                "5. Crucial Speed Limit: Each description MUST be strictly under 10-12 words.\n"
                                "6. Never output any Simplified Chinese characters.\n"
                                "7. If the image is too blurry, unreadable, or not a menu, return an empty items array."
                      },
                      {"inlineData": {"mimeType": "image/jpeg", "data": base64Image}}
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
              }),
            ).timeout(const Duration(seconds: 40));

            if (response.statusCode == 200) break;

            if (response.statusCode == 503) {
              retryCount++;
              debugPrint("⚠️ 視覺辨識模型 $model 遇 503 負載過高，等待重試第 $retryCount 次...");
              await Future.delayed(Duration(milliseconds: 2000 * retryCount));
              continue;
            }

            lastErrorMessage = "${response.statusCode} - ${response.body}";
            break;
          } catch (netErr) {
            lastErrorMessage = netErr.toString();
            retryCount++;
            await Future.delayed(const Duration(milliseconds: 1000));
          }
        }

        if (response != null && response.statusCode == 200) {
          debugPrint("✅ 視覺辨識成功使用模型: $model");
          break;
        }
      }

      if (response == null || response.statusCode != 200) {
        throw Exception("API 連線錯誤: $lastErrorMessage");
      }

      final Map<String, dynamic> responseData = jsonDecode(utf8.decode(response.bodyBytes));
      final candidates = responseData['candidates'] as List<dynamic>?;
      
      if (candidates == null || candidates.isEmpty) {
        throw Exception("無法從圖片辨識出菜色內容");
      }
      
      final parts = candidates[0]['content']?['parts'] as List<dynamic>?;
      if (parts == null || parts.isEmpty) {
        throw Exception("AI 未能產出有效文字");
      }

      final String contentJsonStr = parts[0]['text'] ?? '{}';
      final Map<String, dynamic> aiParsed = jsonDecode(contentJsonStr);
      final List<dynamic> menuItems = aiParsed['items'] ?? [];

      List<String> tempDishes = [];
      Map<String, String> tempDescriptions = {};
      Map<String, bool> tempDbStatus = {};
      Map<String, List<dynamic>> tempDbIngredients = {}; 

      int itemIndex = 0;
      for (var item in menuItems) {
        String original = (item['original_name'] ?? '').toString().trim();
        String desc = (item['description'] ?? '').toString().trim();
        
        if (original.isNotEmpty && original != "無" && original != "None") {
          String letterLabel = String.fromCharCode(65 + (itemIndex % 26));
          if (itemIndex >= 26) {
            letterLabel = "${String.fromCharCode(65 + (itemIndex ~/ 26 - 1))}$letterLabel";
          }
          final String labeledDishName = "$letterLabel. $original";

          tempDishes.add(labeledDishName);
          tempDescriptions[labeledDishName] = desc;
          
          try {
            final dishQuery = await FirebaseFirestore.instance
                .collection('dish')
                .where('name_zh', isEqualTo: original)
                .get();
            
            bool exists = dishQuery.docs.isNotEmpty;
            tempDbStatus[labeledDishName] = exists;
            if (exists) {
              final dishData = dishQuery.docs.first.data();
              tempDbIngredients[labeledDishName] = dishData['ingredients'] ?? [];
            }
          } catch (dbError) {
            tempDbStatus[labeledDishName] = false;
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
        setState(() {
          _dishes = [];
          _dishDescriptions = {};
          _dishInDatabase = {};
          _databaseDishIngredients = {};
          _currentState = ScannerState.menuResult;
        });

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("${_t('analysis_failed')}: 伺服器目前繁忙，請稍後再試。"),
            backgroundColor: const Color(0xFFD33925),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
      }
    } finally {
      if (mounted) setState(() { _isMenuAnalyzing = false; });
    }
  }

  Future<void> _fetchDishDetail(String dishName) async {
    return;
  }

  void _resetToCaptureScreen() {
    setState(() {
      _imageBytes = null;
      _currentState = ScannerState.capture;
      _dishes = []; _dishDescriptions = {}; _dishInDatabase = {}; _selectedDish = "";     
    });
    if (widget.isActive) _initializeCamera();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter,
            colors: [Color.fromRGBO(255, 251, 242, 1), Color.fromRGBO(224, 250, 246, 0.8), Color.fromRGBO(255, 201, 235, 0.5)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildTopBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 10.0),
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
    bool isMenuResultOrDetail = _currentState == ScannerState.menuResult || _currentState == ScannerState.detail;
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 10),
      child: SizedBox(
        width: double.infinity,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isMenuResultOrDetail)
              Positioned(
                left: 0, top: 0,
                child: IconButton(
                  icon: const Icon(Icons.reply_rounded, color: Color(0xFF24252C), size: 28),
                  onPressed: () {
                    setState(() {
                      _currentState = (_currentState == ScannerState.detail) ? ScannerState.menuResult : ScannerState.confirm;
                    });
                  },
                ),
              ),
            Text(
              _t('menu_scanner_title'),
              style: const TextStyle(fontFamily: 'Lexend Deca', fontSize: 24, fontWeight: FontWeight.bold, color: Color(0xFF24252C)),
            ),
            if (isMenuResultOrDetail)
              Positioned(
                right: 0, top: 0,
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Color.fromARGB(255, 71, 7, 126), size: 28),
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
      case ScannerState.capture: return _buildCaptureScreen();
      case ScannerState.confirm: return _buildConfirmScreen();
      case ScannerState.menuResult: return _buildMenuResultScreen(showDetail: false);
      case ScannerState.detail: return _buildMenuResultScreen(showDetail: true);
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
                    final double cameraRatio = _cameraController!.value.aspectRatio;
                    return SizedBox(
                      width: constraints.maxWidth, height: constraints.maxHeight,
                      child: FittedBox(
                        fit: BoxFit.cover, 
                        child: SizedBox(width: constraints.maxWidth, height: constraints.maxWidth * cameraRatio, child: CameraPreview(_cameraController!)),
                      ),
                    );
                  },
                )
              : const Center(child: CircularProgressIndicator(color: Color(0xFF5F33E1))),
        ),
        const SizedBox(height: 40),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _buildCircleButton(icon: Icons.image_rounded, color: const Color(0xFF5F33E1), onTap: _pickFromGallery),
            GestureDetector(
              onTap: _takePicture, behavior: HitTestBehavior.opaque,
              child: Container(
                width: 84, height: 84,
                decoration: BoxDecoration(color: const Color(0xFFC2B2FF), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
                child: Padding(
                  padding: const EdgeInsets.all(6.0),
                  child: Container(decoration: const BoxDecoration(color: Color(0xFF9E85FF), shape: BoxShape.circle)),
                ),
              ),
            ),
            _buildCircleButton(icon: _isFlashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded, color: _isFlashOn ? const Color(0xFFFFB300) : const Color(0xFF5F33E1), onTap: _toggleFlash),
          ],
        ),
      ],
    );
  }

  Widget _buildConfirmScreen() {
    return Column(
      children: [
        const SizedBox(height: 45),
        _buildImageContainer(height: 340, child: SafeBytesImagePreview(imageBytes: _imageBytes)),
        const SizedBox(height: 50),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildCircleButton(icon: Icons.delete_outline_rounded, color: const Color(0xFFE2E7EE), iconColor: Colors.black87, onTap: _resetToCaptureScreen),
            const SizedBox(width: 40),
            GestureDetector(
              onTap: _isMenuAnalyzing ? null : _analyzeMenuImage, 
              child: Container(
                width: 84, height: 84,
                decoration: const BoxDecoration(color: Color(0xFF8B66FF), shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 10, offset: Offset(0, 4))]),
                child: _isMenuAnalyzing ? const Center(child: CircularProgressIndicator(color: Colors.white)) : const Icon(Icons.file_upload_outlined, color: Colors.white, size: 40),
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
              _buildImageContainer(height: 240, child: SafeBytesImagePreview(imageBytes: _imageBytes)),
              Positioned(
                bottom: 16,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.9), borderRadius: BorderRadius.circular(20)),
                  child: Row(
                    children: [
                      Icon(_dishes.isEmpty ? Icons.error_outline_rounded : Icons.assignment_turned_in_rounded, color: const Color(0xFF5F33E1), size: 18),
                      const SizedBox(width: 6),
                      Text(
                        _dishes.isEmpty ? _t('analysis_failed') : _t('analysis_complete'), 
                        style: const TextStyle(color: Color(0xFF5F33E1), fontWeight: FontWeight.bold),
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
            width: double.infinity, margin: const EdgeInsets.symmetric(vertical: 24), padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:(0.04)), blurRadius: 12, offset: const Offset(0, 6))]),
            child: Column(
              children: [
                const Icon(Icons.no_photography_rounded, size: 64, color: Color(0xFFC2B2FF)),
                const SizedBox(height: 16),
                Text(_t('no_dishes_title'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF24252C))),
                const SizedBox(height: 8),
                Text(_t('no_dishes_desc'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: Color(0xFF6E6A7C), height: 1.5)),
                const SizedBox(height: 24),
                ElevatedButton.icon(
                  onPressed: _resetToCaptureScreen, icon: const Icon(Icons.refresh_rounded), 
                  label: Text(_t('retake_photo')), 
                  style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF5F33E1), foregroundColor: Colors.white, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ],
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
            itemCount: _dishes.length,
            itemBuilder: (context, index) {
              String dishName = _dishes[index];
              bool isExpanded = showDetail && _selectedDish == dishName;
              bool isNotInDb = _dishInDatabase[dishName] == false;

              return Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha:0.04), blurRadius: 8, offset: const Offset(0, 4))]),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  dishName,
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF24252C),
                                    height: 1.2,
                                  ),
                                ),
                                if (isNotInDb) ...[
                                  const SizedBox(height: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF1F0),
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(color: const Color(0xFFFFA39E))),
                                    child: Text(
                                      _t('not_in_db'),
                                      style: const TextStyle(
                                        color: Color(0xFFCF1322),
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 10),
                          GestureDetector(
                            onTap: () {
                              setState(() {
                                _selectedDish = dishName;
                                _currentState = ScannerState.detail;
                              });
                              _fetchDishDetail(dishName);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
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
                        width: double.infinity, margin: const EdgeInsets.only(left: 12, right: 12, bottom: 12), padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.fromRGBO(113, 107, 227, 0.7), Color.fromRGBO(117, 109, 206, 0.7)]), borderRadius: BorderRadius.circular(12)),
                        child: Text(_dishDescriptions[dishName] ?? 'No description provided by AI.', style: const TextStyle(color: Colors.white, fontSize: 14, height: 1.5, fontWeight: FontWeight.w500)),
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
            if (widget.onAskAI != null) {
              widget.onAskAI!(
                _dishes,
                _dishInDatabase,
                _databaseDishIngredients,
              );
            }
          },
          child: Container(
            width: double.infinity, height: 56,
            decoration: BoxDecoration(color: const Color(0xFF5F33E1), borderRadius: BorderRadius.circular(14)),
            child: Center(
              child: Text(_t('ask_ai_button'), style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildImageContainer({required Widget child, double height = 340}) {
    return Container(
      width: double.infinity, height: height,
      decoration: BoxDecoration(color: const Color(0xFF121212), borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 12, offset: const Offset(0, 6))]),
      child: ClipRRect(borderRadius: BorderRadius.circular(24), child: child),
    );
  }

  Widget _buildCircleButton({required IconData icon, required Color color, Color iconColor = Colors.white, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(width: 54, height: 54, decoration: BoxDecoration(color: color, shape: BoxShape.circle), child: Icon(icon, color: iconColor, size: 26)),
    );
  }
}

class SafeBytesImagePreview extends StatelessWidget {
  final Uint8List? imageBytes;
  const SafeBytesImagePreview({super.key, required this.imageBytes});

  @override
  Widget build(BuildContext context) {
    if (imageBytes == null || imageBytes!.isEmpty) {
      return const Center(child: Icon(Icons.image_not_supported_rounded, color: Colors.white54, size: 50));
    }
    return Image.memory(
      imageBytes!, fit: BoxFit.cover, width: double.infinity, height: double.infinity, gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => const Center(child: Icon(Icons.broken_image_rounded, color: Colors.white54, size: 64)),
    );
  }
}