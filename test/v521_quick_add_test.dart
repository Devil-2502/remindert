import 'package:app_remind/screens/quick_add.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// 5.2.1: màn Thêm nhanh hiện đủ những gì đọc được từ câu gõ.
void main() {
  testWidgets('Hiện lặp lại, thời lượng, ưu tiên; không mất chữ trong tên', (tester) async {
    await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
    await tester.enterText(find.byType(TextField), 'uống thuốc 8 giờ sáng mỗi ngày trong 15 phút !!');
    await tester.pump();
    expect(find.textContaining('Tên: "uống thuốc"'), findsOneWidget);
    expect(find.textContaining('lặp hằng ngày'), findsOneWidget);
    expect(find.textContaining('· 15 phút'), findsOneWidget);
    expect(find.textContaining('· Ưu tiên cao'), findsOneWidget);
  });

  testWidgets('Chỉ "!!" không có giờ vẫn hiện ưu tiên cao', (tester) async {
    await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
    await tester.enterText(find.byType(TextField), 'gửi mail sếp !!');
    await tester.pump();
    expect(find.textContaining('Tên: "gửi mail sếp" · Ưu tiên cao'), findsOneWidget);
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('Không tràn ở 320dp, chữ ${(scale * 100).toInt()}%', (tester) async {
      await pumpApp(tester, const Scaffold(body: QuickAddSheet()),
          size: const Size(320, 640), textScale: scale, keyboard: 280);
      await tester.enterText(find.byType(TextField), 'tập yoga thứ 2, 4, 6 6h sáng trong 45 phút gấp');
      await tester.pump();
      expect(find.textContaining('Tên: "tập yoga"'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
