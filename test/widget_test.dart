// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter_test/flutter_test.dart';

import 'package:foreign_diet_helper/main.dart';

void main() {
  testWidgets('Welcome screen smoke test', (WidgetTester tester) async {
    // 💡 關鍵修正：在 MyApp() 裡面補上 required 的 isFirstOpen 參數
    // 這裡代入 true 或 false 都可以，主要是為了解除編譯器的參數檢查
    await tester.pumpWidget(const MyApp(isFirstOpen: true));

    // 因為預設的計數器程式碼已經被你們改掉換成歡迎頁面了，
    // 底下原本尋找 '0' 和 '+' 按鈕的測試邏輯在此會失效，因此先將其註解或移除。
    
    // 驗證畫面上是否有出現歡迎頁面的標語（選用驗證）
    expect(find.text('Adapt to Taiwan, One Meal at a Time'), findsOneWidget);
  });
}