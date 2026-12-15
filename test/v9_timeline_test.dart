import 'package:app_remind/data/auto_schedule.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// GĐ3 (5.1): dòng thời gian, vạch "bây giờ" tự chạy, gợi ý xếp lịch.
void main() {
  final now = DateTime(2026, 12, 9, 9, 7);
  Task block(int id, int h, int m, int len) =>
      Task(id: id, title: 'Khối $id', dueAt: DateTime(2026, 12, 9, h, m).add(Duration(minutes: len)), durationMin: len, createdAt: now);
  Task free(int id, {int len = 0, Priority p = Priority.medium, int ageMin = 0}) =>
      Task(id: id, title: 'Việc $id', durationMin: len, priority: p, createdAt: now.subtract(Duration(minutes: ageMin)));

  group('Gợi ý xếp lịch', () {
    test('Bắt đầu từ giờ hiện tại làm tròn 15 phút, tránh khối có sẵn + 10 phút đệm', () {
      final r = suggestSchedule(
        day: now,
        now: now,
        busy: [block(1, 9, 30, 60)], // 9:30–10:30
        candidates: [free(10, len: 30), free(11, len: 15)],
      );
      // 9:15 + 15 phút = 9:30 → còn vừa trước 9:20? Không: cần kết thúc trước 9:20.
      // Việc 15 phút (ngắn hơn) xếp trước: 9:15–9:30 vướng đệm → sau khối: 10:40.
      expect(r.noRoom, isEmpty);
      expect(r.placed.map((p) => (p.task.id, p.start)).toList(), [
        (11, DateTime(2026, 12, 9, 10, 40)),
        (10, DateTime(2026, 12, 9, 11, 5)),
      ]);
    });

    test('Ưu tiên cao xếp trước; thời lượng mặc định 30 phút', () {
      final r = suggestSchedule(
        day: DateTime(2026, 12, 10),
        now: now,
        busy: const [],
        candidates: [free(1, len: 15), free(2, p: Priority.high)],
      );
      expect(r.placed.first.task.id, 2);
      expect(r.placed.first.start, DateTime(2026, 12, 10, 8));
      expect(r.placed.first.minutes, 30);
      expect(r.placed[1].start, DateTime(2026, 12, 10, 8, 40));
    });

    test('Hết chỗ thì báo, ngày đã qua không gợi ý, việc đã có hạn bị bỏ qua', () {
      final full = suggestSchedule(
        day: now,
        now: DateTime(2026, 12, 9, 21, 20),
        busy: const [],
        candidates: [free(1, len: 60)],
      );
      expect(full.placed, isEmpty);
      expect(full.noRoom.single.id, 1);
      expect(suggestSchedule(day: DateTime(2026, 12, 8), now: now, busy: const [], candidates: [free(1)]).placed, isEmpty);
      final withDue = Task(id: 5, title: 'Có hạn', dueAt: now, createdAt: now);
      expect(suggestSchedule(day: now, now: now, busy: const [], candidates: [withDue]).placed, isEmpty);
    });

    test('Không bao giờ chồng lên nhau hay lên khối có sẵn', () {
      final busy = [block(1, 8, 0, 45), block(2, 10, 0, 120), block(3, 13, 30, 30)];
      final cands = [for (var i = 0; i < 12; i++) free(100 + i, len: 15 + (i % 4) * 15, ageMin: i)];
      final r = suggestSchedule(day: DateTime(2026, 12, 10), now: now, busy: [
        for (final b in busy) b.copyWith(dueAt: b.dueAt!.add(const Duration(days: 1))),
      ], candidates: cands);
      final all = [
        for (final b in busy) (b.startAt!.add(const Duration(days: 1)), b.dueAt!.add(const Duration(days: 1))),
        for (final p in r.placed) (p.start, p.end),
      ];
      for (var a = 0; a < all.length; a++) {
        for (var b = a + 1; b < all.length; b++) {
          expect(all[a].$1.isBefore(all[b].$2) && all[b].$1.isBefore(all[a].$2), isFalse, reason: '$a/$b chồng nhau');
        }
      }
      for (final p in r.placed) {
        expect(p.start.hour >= 8 && !p.end.isAfter(DateTime(2026, 12, 10, 22)), isTrue);
      }
      expect(r.placed.length + r.noRoom.length, cands.length);
    });
  });

  group('Dòng thời gian', () {
    testWidgets('Vạch "bây giờ" có nhãn giờ và tự dời sau một phút', (t) async {
      final s = sampleState(now: DateTime(2026, 12, 9, 9, 40, 30));
      var clock = DateTime(2026, 12, 9, 9, 40, 30);
      s.clock = () => clock;
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(390, 1400));
      expect(find.text('09:40'), findsWidgets);
      final y0 = t.getTopLeft(find.byType(NowLine)).dy;
      clock = DateTime(2026, 12, 9, 9, 41, 0);
      await t.pump(const Duration(seconds: 31));
      expect(t.getTopLeft(find.byType(NowLine)).dy, greaterThan(y0));
    });

    testWidgets('Gợi ý xếp: xem trước, bỏ chọn; Huỷ thì không đổi gì', (t) async {
      final s = sampleState(now: DateTime(2026, 12, 9, 9, 40));
      s.tasks = [...s.tasks, Task(id: 50, title: 'Viết email cho thầy', durationMin: 20, createdAt: DateTime(2026, 12, 9))];
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(390, 900));
      await t.tap(find.text('Gợi ý xếp'));
      await t.pumpAndSettle();
      expect(find.textContaining('Gợi ý xếp lịch'), findsOneWidget);
      Finder inSheet(String x) => find.descendant(of: find.byType(BottomSheet), matching: find.text(x));
      expect(inSheet('Đọc sách'), findsOneWidget);
      expect(inSheet('Viết email cho thầy'), findsOneWidget);
      expect(inSheet('Xếp 2 việc'), findsOneWidget);
      await t.tap(inSheet('Đọc sách'));
      await t.pumpAndSettle();
      expect(find.text('Xếp 1 việc'), findsOneWidget);
      await t.tap(find.text('Huỷ'));
      await t.pumpAndSettle();
      expect(s.unscheduled.length, 2, reason: 'Huỷ thì không đổi gì');
    });

    testWidgets('Kéo việc lên giờ đã có việc: báo trùng ngay dưới thứ đang kéo', (t) async {
      final s = sampleState(now: DateTime(2026, 12, 9, 9, 40));
      s.tasks = [...s.tasks, Task(id: 50, title: 'Viết email cho thầy', durationMin: 20, createdAt: DateTime(2026, 12, 9))];
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(390, 844));
      final from = t.getCenter(find.text('Viết email cho thầy'));
      final to = t.getCenter(find.textContaining('Học nhóm ở thư viện').last);
      final g = await t.startGesture(from);
      await t.pump(const Duration(milliseconds: 600));
      for (var i = 1; i <= 8; i++) {
        await g.moveTo(Offset.lerp(from, to, i / 8)!);
        await t.pump(const Duration(milliseconds: 30));
      }
      expect(find.text('Trùng giờ với "Học nhóm ở thư viện"'), findsOneWidget);
      // Kéo xuống giờ trống thì hết cảnh báo.
      await g.moveTo(to + const Offset(0, 400));
      await t.pump(const Duration(milliseconds: 50));
      expect(find.textContaining('Trùng giờ với'), findsNothing);
      await g.cancel();
      await t.pumpAndSettle();
    });
  });
}
