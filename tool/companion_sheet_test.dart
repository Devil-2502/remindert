// Vẽ bảng nhân vật Bạn Mầm (mọi tâm trạng, nền sáng và tối) ra tool/shots/00_ban_mam.png.
// Chạy: flutter test tool/companion_sheet_test.dart --update-goldens
import 'package:app_remind/ui/companion.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Bảng nhân vật', (tester) async {
    tester.view.physicalSize = const Size(1200, 520);
    tester.view.devicePixelRatio = 2;
    Widget row(Brightness b) => Container(
          color: b == Brightness.dark ? const Color(0xFF12162A) : const Color(0xFFFBF8F3),
          padding: const EdgeInsets.all(12),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (final m in Mood.values) Mam(mood: m, size: 88),
          ]),
        );
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(Brightness.light, effects: false),
      home: Column(children: [row(Brightness.light), row(Brightness.dark)]),
    ));
    await tester.pumpAndSettle();
    await expectLater(find.byType(Column).first, matchesGoldenFile('shots/00_ban_mam.png'));
  });
}
