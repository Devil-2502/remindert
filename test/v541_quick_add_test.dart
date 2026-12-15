import 'package:app_remind/screens/quick_add.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// 5.4.1: thử trên máy thật thấy Enter xuống dòng và nút Lưu bị bàn phím che.
void main() {
  testWidgets('Nút Lưu luôn thấy được khi bàn phím mở (320dp, chữ 200%)', (tester) async {
    await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(320, 640), textScale: 2, keyboard: 300);
    final save = find.text('Lưu');
    expect(save, findsOneWidget);
    final box = tester.getRect(save);
    expect(box.bottom, lessThanOrEqualTo(640 - 300), reason: 'nút Lưu nằm trên bàn phím');
    expect(tester.takeException(), isNull);
  });

  testWidgets('Phím Enter chèn xuống dòng thì bỏ ký tự đó và lưu luôn', (tester) async {
    final s = await pumpApp(tester, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
    final before = s.tasks.length;
    // Gõ phím Enter (thêm một ký tự). Dán cả đoạn nhiều dòng thì giữ xuống dòng (Brain Dump).
    await tester.enterText(find.byType(TextField), 'mua sữa');
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'mua sữa\n');
    await tester.pump();
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, isNot(contains('\n')));
    expect(field.keyboardType, TextInputType.text);
    // Lưu đã được gọi (kiểm thử giao diện không có DB nên báo không lưu được).
    expect(s.tasks.length > before || find.textContaining('Không lưu việc được').evaluate().isNotEmpty, isTrue);
  });
}
