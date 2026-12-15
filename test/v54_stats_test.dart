import 'package:app_remind/data/deep_stats.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:app_remind/screens/stats_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 12, 10, 21); // Thứ Năm.
  Task done(int id, DateTime at, {DateTime? due, String tag = '', bool skipped = false}) =>
      Task(id: id, title: 'v$id', done: true, skipped: skipped, completedAt: at, dueAt: due, tag: tag, createdAt: at);

  test('bản đồ 26 tuần: tuần bắt đầu thứ Hai, ngày tương lai không tính, bỏ việc bỏ qua', () {
    final h = buildHeatmap([
      done(1, DateTime(2026, 12, 10, 9)),
      done(2, DateTime(2026, 12, 10, 10)),
      done(3, DateTime(2026, 12, 7, 9)),
      done(4, DateTime(2026, 12, 7, 9), skipped: true),
      done(5, DateTime(2025, 1, 1)), // Quá xa.
    ], [
      FocusSession(isBreak: false, plannedSec: 1500, actualSec: 1500, startedAt: DateTime(2026, 12, 8, 8), endedAt: DateTime(2026, 12, 8, 8, 25), completed: true),
      FocusSession(isBreak: false, plannedSec: 1500, actualSec: 60, startedAt: DateTime(2026, 12, 9, 8), endedAt: DateTime(2026, 12, 9, 8, 1), completed: false),
    ], now);
    expect(h.firstMonday.weekday, DateTime.monday);
    expect(h.dayOf(25, 3), DateTime(2026, 12, 10));
    expect(h.at(25, 3), 2);
    expect(h.at(25, 0), 1);
    expect(h.at(25, 1), 1, reason: 'phiên tập trung 25 phút');
    expect(h.at(25, 2), 0, reason: 'phiên 1 phút không tính');
    expect(h.activeDays, 3);
    expect(h.level(2), 2);
  });

  test('giờ hiệu quả theo thứ và câu mô tả', () {
    final tasks = [
      for (var i = 0; i < 6; i++) done(i, DateTime(2026, 12, 8, 9 + i % 2)), // Thứ Ba 9–10h.
      done(10, DateTime(2026, 12, 6, 20)),
    ];
    final m = hourByWeekday(tasks, now);
    expect(m[1][9], 3);
    expect(totalsByWeekday(m)[1], 6);
    final b = bestSlot(m)!;
    expect(b.weekday, 2);
    expect(b.fromHour, lessThanOrEqualTo(9));
    expect(describeBestSlot(b), contains('thứ ba'));
    expect(bestSlot(hourByWeekday(tasks.take(3), now)), isNull);
  });

  test('đúng hạn (trễ ≤ 5 phút vẫn tính) và theo nhãn', () {
    final s = DateTime(2026, 12, 7), e = DateTime(2026, 12, 14);
    final tasks = [
      done(1, DateTime(2026, 12, 8, 9), due: DateTime(2026, 12, 8, 10), tag: 'Học'),
      done(2, DateTime(2026, 12, 8, 10, 4), due: DateTime(2026, 12, 8, 10), tag: 'Học'),
      done(3, DateTime(2026, 12, 9, 12), due: DateTime(2026, 12, 8, 10), tag: 'Nhà'),
      done(4, DateTime(2026, 12, 9, 12)),
    ];
    expect(onTimeRate(tasks, s, e), (onTime: 2, withDue: 3));
    expect(onTimeRate(const [], s, e), isNull);
    expect(doneByTag(tasks, s, e), [('Học', 2), ('Nhà', 1), ('Không nhãn', 1)]);
    final many = [for (var i = 0; i < 8; i++) done(i, DateTime(2026, 12, 8), tag: 't$i')];
    expect(doneByTag(many, s, e).last, ('Khác', 3));
  });

  testWidgets('màn Thống kê có phần mới, vừa 320dp chữ 200%', (tester) async {
    final s = sampleState(now: now);
    s.tasks = [
      ...s.tasks,
      for (var i = 0; i < 40; i++) done(500 + i, now.subtract(Duration(days: i * 3, hours: i % 5)), due: now.subtract(Duration(days: i * 3)), tag: i.isEven ? 'Học tập' : ''),
    ];
    await pumpApp(tester, const StatsScreen(), state: s, size: const Size(320, 640), textScale: 2);
    await tester.scrollUntilVisible(find.byType(HourMatrix), 300, scrollable: find.byType(Scrollable).first);
    expect(find.byType(HourMatrix), findsOneWidget);
    await tester.scrollUntilVisible(find.byType(HeatmapView), 300, scrollable: find.byType(Scrollable).first);
    expect(find.byType(HeatmapView), findsOneWidget);
    expect(tester.takeException(), isNull);
    await pumpApp(tester, const StatsScreen(), state: s, dark: true);
    expect(tester.takeException(), isNull);
  });
}
