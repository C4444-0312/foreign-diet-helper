import 'package:flutter/material.dart';

class MenuScannerScreen extends StatefulWidget {
  const MenuScannerScreen({super.key});

  @override
  State<MenuScannerScreen> createState() => _MenuScannerScreenState();
}

class _MenuScannerScreenState extends State<MenuScannerScreen> {
  bool _isFlashOn = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 24.0, right: 24.0, top: 16.0, bottom: 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 頂部大標題
          const Text(
            'Menu Scanner',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: Color(0xFF24252C),
            ),
          ),
          const SizedBox(height: 8),
          
          // 副標題說明文字
          const Text(
            'Point your camera at a Traditional Chinese menu to analyze ingredients automatically.',
            style: TextStyle(
              fontFamily: 'Lexend Deca',
              fontSize: 14,
              color: Color(0xFF6E6A7C),
            ),
          ),
          const SizedBox(height: 20),
          
          // 相機預覽模擬區域
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF121212), // 模擬相機關燈全黑的高質感底板
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.15),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  )
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // ✨ 核心科技感：利用自訂繪圖器渲染半透明遮罩與紫色對準四角框
                  Positioned.fill(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: CustomPaint(
                        painter: ScannerOverlayPainter(),
                      ),
                    ),
                  ),
                  
                  // 中央提示圖示與文字
                  const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.center_focus_weak_rounded,
                        color: Colors.white60,
                        size: 72,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'Align menu within the frame',
                        style: TextStyle(
                          fontFamily: 'Lexend Deca',
                          color: Colors.white,
                          fontSize: 14,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                  
                  // 🔘 底部浮動相機控制列 (對齊設計圖位置)
                  Positioned(
                    bottom: 24,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E1E1E).withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(30),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // 1. 相簿導入按鈕
                          IconButton(
                            icon: const Icon(Icons.photo_library_rounded, color: Colors.white, size: 22),
                            onPressed: () {
                              // 💡 未來可在此處串接 image_picker 導入相簿
                            },
                          ),
                          const SizedBox(width: 24),
                          
                          // 2. 核心大快門按鈕
                          GestureDetector(
                            onTap: () {
                              // 💡 未來可在此處串接拍照與 OCR 分析 API
                            },
                            child: Container(
                              width: 56,
                              height: 56,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Container(
                                  width: 48,
                                  height: 48,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                    border: Border.all(color: const Color(0xFF1E1E1E), width: 2.5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          
                          // 3. 閃光燈切換開關 (具備動態顏色狀態切換)
                          IconButton(
                            icon: Icon(
                              _isFlashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                              color: _isFlashOn ? const Color(0xFFFFD12E) : Colors.white,
                              size: 22,
                            ),
                            onPressed: () {
                              setState(() {
                                _isFlashOn = !_isFlashOn;
                              });
                            },
                          ),
                        ],
                      ),
                    ),
                  )
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// 🎨 科技感相機定焦框繪製器
class ScannerOverlayPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // 建立外圍的半透明黑面遮罩
    final backgroundPaint = Paint()..color = Colors.black.withValues(alpha: 0.4);
    
    final double scanWidth = size.width * 0.82;
    final double scanHeight = size.height * 0.55;
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2, size.height / 2),
      width: scanWidth,
      height: scanHeight,
    );
    final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(16));
    
    // 運用路徑差集：挖空中央區域，讓四週呈現微黑毛玻璃感
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, size.width, size.height)),
        Path()..addRRect(rrect),
      ),
      backgroundPaint,
    );
    
    // 繪製黃金分割點的紫色對準線
    final borderPaint = Paint()
      ..color = const Color(0xFF5F33E1) // 沿用主色調深紫色
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;
      
    final double edgeLength = 24.0; // 四個角落框線的延展長度
    
    // 左上角
    canvas.drawPath(Path()..moveTo(rect.left, rect.top + edgeLength)..lineTo(rect.left, rect.top)..lineTo(rect.left + edgeLength, rect.top), borderPaint);
    // 右上角
    canvas.drawPath(Path()..moveTo(rect.right - edgeLength, rect.top)..lineTo(rect.right, rect.top)..lineTo(rect.right, rect.top + edgeLength), borderPaint);
    // 左下角
    canvas.drawPath(Path()..moveTo(rect.left, rect.bottom - edgeLength)..lineTo(rect.left, rect.bottom)..lineTo(rect.left + edgeLength, rect.bottom), borderPaint);
    // 右下角
    canvas.drawPath(Path()..moveTo(rect.right - edgeLength, rect.bottom)..lineTo(rect.right, rect.bottom)..lineTo(rect.right, rect.bottom - edgeLength), borderPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}