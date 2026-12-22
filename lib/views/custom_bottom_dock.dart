import 'package:flutter/material.dart';

class _DockItem {
  final String assetPath;
  final double width;
  final double height;

  const _DockItem({
    required this.assetPath,
    required this.width,
    required this.height,
  });
}

class CustomBottomDock extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;

  const CustomBottomDock({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  static const List<_DockItem> _items = [
    _DockItem(assetPath: 'assets/images/reuse/ai.png', width: 50, height: 42),
    _DockItem(assetPath: 'assets/images/reuse/camera.png', width: 46, height: 43),
    _DockItem(assetPath: 'assets/images/reuse/map.png', width: 40, height: 40),
    _DockItem(assetPath: 'assets/images/reuse/home.png', width: 40, height: 40),
  ];

  static const double _backdropSize = 50.0;
  static const double _backdropTop = 8.0;

  @override
  Widget build(BuildContext context) {
    final int safeIndex = currentIndex.clamp(0, _items.length - 1);

    return SafeArea(
      top: false,
      bottom: true,
      child: Container(
        width: double.infinity,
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
        child: LayoutBuilder(
          builder: (context, constraints) {
            final double slotWidth = constraints.maxWidth / _items.length;
            final double backdropWidth =
                _backdropSize <= slotWidth ? _backdropSize : slotWidth;
            final double indicatorLeft =
                slotWidth * safeIndex + (slotWidth - backdropWidth) / 2;

            return Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOut,
                  left: indicatorLeft,
                  top: _backdropTop,
                  width: backdropWidth,
                  height: _backdropSize,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFEBE5FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: List.generate(_items.length, (index) {
                      final _DockItem item = _items[index];
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => onTap(index),
                          behavior: HitTestBehavior.opaque,
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: Container(
                              margin: const EdgeInsets.only(top: _backdropTop),
                              width: backdropWidth,
                              height: _backdropSize,
                              alignment: Alignment.center,
                              child: SizedBox(
                                width: item.width,
                                height: item.height,
                                child: Image.asset(
                                  item.assetPath,
                                  fit: BoxFit.contain,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}