import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/about_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/task_tile.dart';
import 'package:app_remind/screens/week_story.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// GĐ7 (5.1): trợ năng (chữ 200%, 320dp, nhãn đọc màn hình, vùng chạm 48dp)
/// và hiệu năng (1000+ việc chỉ dựng phần đang thấy).
void main() {
  const small = Size(320, 640);

  group('Chữ 200% trên màn 320dp: không tràn, không lỗi', () {
    for (final tab in ['Hôm nay', 'Việc', 'Lịch', 'Ghi chú']) {
      testWidgets('Tab $tab', (t) async {
        await pumpApp(t, const HomeShell(), state: sampleState(), size: small, textScale: 2);
        if (tab != 'Hôm nay') {
          await t.tap(navTab(tab));
          await t.pumpAndSettle();
        }
        expect(t.takeException(), isNull);
      });
    }
    for (final (name, screen) in [
      ('Cài đặt', const SettingsScreen()),
      ('Giới thiệu', const AboutScreen()),
      ('Tổng kết tuần', const WeekStoryScreen()),
    ]) {
      testWidgets(name, (t) async {
        await pumpApp(t, screen, state: sampleState(), size: small, textScale: 2);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('Vùng chạm và nhãn', () {
    for (final tab in ['Hôm nay', 'Việc', 'Ghi chú']) {
      testWidgets('$tab: vùng chạm ≥ 48dp và có nhãn', (t) async {
        final handle = t.ensureSemantics();
        await pumpApp(t, const HomeShell(), state: sampleState());
        if (tab != 'Hôm nay') {
          await t.tap(navTab(tab));
          await t.pumpAndSettle();
        }
        await expectLater(t, meetsGuideline(androidTapTargetGuideline));
        await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
        handle.dispose();
      });
    }
    testWidgets('Cài đặt: vùng chạm ≥ 48dp và có nhãn', (t) async {
      final handle = t.ensureSemantics();
      await pumpApp(t, const SettingsScreen(), state: sampleState());
      await expectLater(t, meetsGuideline(androidTapTargetGuideline));
      await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  testWidgets('1200 việc: tab Việc chỉ dựng các thẻ đang thấy, cuộn không lỗi', (t) async {
    final s = sampleState();
    final now = s.now;
    s.tasks = [
      ...s.tasks,
      for (var i = 0; i < 1200; i++)
        Task(id: 10000 + i, title: 'Việc số $i', dueAt: now.add(Duration(hours: 2 + i)), createdAt: now),
    ];
    await pumpApp(t, const HomeShell(), state: s);
    await t.tap(navTab('Việc'));
    await t.pumpAndSettle();
    final built = find.byType(TaskTile, skipOffstage: false).evaluate().length;
    expect(built, lessThan(60));
    final sw = Stopwatch()..start();
    for (var k = 0; k < 10; k++) {
      await t.drag(find.byType(CustomScrollView).first, const Offset(0, -1500));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(find.byType(TaskTile, skipOffstage: false).evaluate().length, lessThan(60));
    // Thời gian trong máy kiểm thử (không phải điện thoại): chỉ để bắt lỗi dựng lại toàn bộ.
    expect(sw.elapsedMilliseconds, lessThan(15000));
  });
}
