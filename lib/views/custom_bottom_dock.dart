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
    // 💡 依據 Figma 設計稿，精準計算 4 個按鈕對應的高亮白底方框 (Rectangle 1084) 的左邊距
    final List<double> backdropLeftPositions = [
      19.0,   // Index 0: AI 聊天機器人
      112.0,  // Index 1: 菜單掃描
      203.0,  // Index 2: 地圖
      292.5,  // Index 3: 首頁
    ];

    return Container(
      width: 375,
      height: 83,
      decoration: BoxDecoration(
        color: const Color(0xFFC7B3FF), // background: #C7B3FF;
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.6), // filter: drop-shadow(0px 0px 12px rgba(0, 0, 0, 0.6));[cite: 7]
            blurRadius: 12,
          ),
        ],
      ),
      child: Stack(
        children: [
          // ✨ 完美還原：當前選取分頁的白色選取背框高亮 (Rectangle 1084) + 升級絲滑移動動畫
          AnimatedPositioned(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            left: backdropLeftPositions[currentIndex],
            top: 8,
            width: 50,
            height: 50,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFEBE5FF), // background: #EBE5FF;[cite: 7]
                borderRadius: BorderRadius.circular(10), // border-radius: 10px;[cite: 7]
              ),
            ),
          ),

          // 🔘 從左到右 1：AI 聊天機器人 (Message Bot)
          Positioned(
            left: 19, top: 12, width: 50, height: 42,
            child: GestureDetector(
              onTap: () => onTap(0),
              behavior: HitTestBehavior.opaque,
              child: Image.asset('assets/images/reuse/ai.png', fit: BoxFit.contain),
            ),
          ),

          // 🔘 從左到右 2：菜單掃描 (Camera)
          Positioned(
            left: 114, top: 12, width: 46, height: 43,
            child: GestureDetector(
              onTap: () => onTap(1),
              behavior: HitTestBehavior.opaque,
              child: Image.asset('assets/images/reuse/camera.png', fit: BoxFit.contain),
            ),
          ),

          // 🔘 從左到右 3：地圖 (Maps)
          Positioned(
            left: 208, top: 13, width: 40, height: 40,
            child: GestureDetector(
              onTap: () => onTap(2),
              behavior: HitTestBehavior.opaque,
              child: Image.asset('assets/images/reuse/map.png', fit: BoxFit.contain),
            ),
          ),

          // 🔘 從左到右 4：首頁 (Home)
          Positioned(
            left: 298, top: 13, width: 40, height: 40,
            child: GestureDetector(
              onTap: () => onTap(3),
              behavior: HitTestBehavior.opaque,
              child: Image.asset('assets/images/reuse/home.png', fit: BoxFit.contain),
            ),
          ),
        ],
      ),
    );
  }
}