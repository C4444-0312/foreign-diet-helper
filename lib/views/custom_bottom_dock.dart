import 'package:flutter/material.dart';

class CustomBottomDock extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const CustomBottomDock({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final List<double> backdropLeftPositions = [
      19.0, // Index 0: AI 聊天機器人
      112.0, // Index 1: 菜單掃描
      203.0, // Index 2: 地圖
      292.5, // Index 3: 首頁
    ];

    return SafeArea(
      top: false,
      bottom: true,
      child: Center(
        child: Container(
          width: 375,
          height: 83,
          decoration: BoxDecoration(
            color: const Color(0xFFC7B3FF),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.6),
                blurRadius: 12,
              ),
            ],
          ),
          child: Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                left: backdropLeftPositions[currentIndex],
                top: 8,
                width: 50,
                height: 50,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFEBE5FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              Positioned(
                left: 19,
                top: 12,
                width: 50,
                height: 42,
                child: GestureDetector(
                  onTap: () => onTap(0),
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/reuse/ai.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              Positioned(
                left: 114,
                top: 12,
                width: 46,
                height: 43,
                child: GestureDetector(
                  onTap: () => onTap(1),
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/reuse/camera.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              Positioned(
                left: 208,
                top: 13,
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: () => onTap(2),
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/reuse/map.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),

              Positioned(
                left: 298,
                top: 13,
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: () => onTap(3),
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/reuse/home.png',
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
