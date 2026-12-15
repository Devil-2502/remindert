import 'package:app_remind/data/device_calendar.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/device_events.dart';
import 'package:app_remind/screens/quick_add.dart';
import 'package:app_remind/screens/repeat_editor.dart';
import 'package:app_remind/screens/share_intake.dart';
import 'package:app_remind/screens/task_tile.dart';
import 'package:app_remind/screens/today_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// 5.3 nhóm 2: lặp tháng kiểu mới, ô Ưu tiên cao tự sáng, chia sẻ vào dùng
/// bộ đọc câu, lịch tuần máy tính bảng có sự kiện, ô tiến độ khi chữ to.
void main() {
  group('Lặp hằng tháng kiểu mới', () {
    test('thứ Hai đầu tiên: các lần lặp đúng ngày, bỏ tháng gốc nếu đã qua', () {
      final rule = RepeatRule(kind: Repeat.monthly, weekdays: monthlyNth(1, DateTime.monday));
      final anchor = DateTime(2026, 12, 9, 8); // Thứ Hai đầu tiên của tháng 12 (7/12) đã qua.
      final a = slotAfter(anchor, rule, anchor)!;
      expect(a.at, DateTime(2027, 1, 4, 8));
      expect(a.index, 0);
      expect(slotAfter(anchor, rule, a.at)!.at, DateTime(2027, 2, 1, 8));
      expect(rule.describe(anchor), 'lặp hằng tháng vào thứ Hai đầu tiên');
    });
    test('thứ Sáu cuối cùng và ngày cuối tháng (tháng 2, năm nhuận)', () {
      final lastFri = RepeatRule(kind: Repeat.monthly, weekdays: monthlyNth(5, DateTime.friday));
      final a0 = DateTime(2026, 12, 1, 17);
      expect(slotAfter(a0, lastFri, a0)!.at, DateTime(2026, 12, 25, 17));
      expect(slotAfter(a0, lastFri, DateTime(2026, 12, 26))!.at, DateTime(2027, 1, 29, 17));
      const last = RepeatRule(kind: Repeat.monthly, weekdays: monthlyLastDay);
      final b0 = DateTime(2028, 1, 31, 9);
      expect(slotAfter(b0, last, b0)!.at, DateTime(2028, 2, 29, 9));
      expect(slotAfter(b0, last, DateTime(2028, 3, 1))!.at, DateTime(2028, 3, 31, 9));
      expect(last.describe(b0), 'lặp hằng tháng vào ngày cuối tháng');
      expect(shortRepeat(last, b0), 'Hằng tháng · ngày cuối');
    });
    test('đếm số lần tính từ lần đầu không sớm hơn mốc gốc', () {
      final rule = RepeatRule(kind: Repeat.monthly, weekdays: monthlyNth(2, DateTime.tuesday), count: 2);
      final anchor = DateTime(2026, 12, 9, 9); // Thứ Ba tuần thứ 2 = 8/12 đã qua.
      final first = slotAfter(anchor, rule, anchor)!;
      expect(first.at, DateTime(2027, 1, 12, 9));
      final second = slotAfter(anchor, rule, first.at)!;
      expect(second.at, DateTime(2027, 2, 9, 9));
      expect(slotAfter(anchor, rule, second.at), isNull);
    });
    test('kiểu cũ (cùng ngày) không đổi', () {
      const rule = RepeatRule(kind: Repeat.monthly);
      final anchor = DateTime(2026, 1, 31, 9);
      expect(slotAfter(anchor, rule, anchor)!.at, DateTime(2026, 2, 28, 9));
    });
    test('gõ nhanh: "thứ 2 đầu tiên mỗi tháng", "thứ 6 cuối cùng hằng tháng", "ngày cuối mỗi tháng"', () {
      final now = DateTime(2026, 12, 9, 21, 30);
      final a = parseQuickAdd('họp tổ thứ 2 đầu tiên mỗi tháng 8h sáng', now);
      expect(a.title, 'họp tổ');
      expect(a.rule.weekdays, monthlyNth(1, 1));
      expect(a.due, DateTime(2027, 1, 4, 8));
      final b = parseQuickAdd('tổng kết thứ 6 cuối cùng hằng tháng', now);
      expect(b.title, 'tổng kết');
      expect(b.due, DateTime(2026, 12, 25, 9));
      final c = parseQuickAdd('trả lương ngày cuối mỗi tháng', now);
      expect(c.title, 'trả lương');
      expect(c.rule.weekdays, monthlyLastDay);
      expect(c.due, DateTime(2026, 12, 31, 9));
      final d = parseQuickAdd('đóng tiền nhà ngày cuối tháng hằng tháng', now);
      expect(d.title, 'đóng tiền nhà');
      expect(d.rule.weekdays, monthlyLastDay);
      expect(parseQuickAdd('trả nợ ngày 15 hằng tháng', now).rule.weekdays, 0);
    });
    testWidgets('bảng Lặp lại có lựa chọn ngày trong tháng', (t) async {
      RepeatRule? out;
      await pumpApp(
        t,
        Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () async => out = await showRepeatEditor(
                c,
                const RepeatRule(kind: Repeat.monthly),
                DateTime(2026, 12, 28, 9), // Thứ Hai cuối cùng của tháng 12.
              ),
              child: const Text('Mở'),
            ),
          ),
        ),
        size: const Size(390, 1200),
      );
      await t.tap(find.text('Mở'));
      await t.pumpAndSettle();
      expect(find.text('Ngày 28'), findsOneWidget);
      expect(find.text('thứ Hai tuần thứ 4'), findsOneWidget);
      expect(find.text('Ngày cuối tháng'), findsOneWidget);
      await t.tap(find.text('thứ Hai cuối cùng'));
      await t.pumpAndSettle();
      expect(find.textContaining('lặp hằng tháng vào thứ Hai cuối cùng'), findsOneWidget);
      await t.tap(find.text('Xong'));
      await t.pumpAndSettle();
      expect(out?.weekdays, monthlyNth(5, DateTime.monday));
    });
  });

  testWidgets('gõ "!!" thì ô Ưu tiên cao tự sáng; bấm tắt thì giữ ý người dùng', (t) async {
    await pumpApp(t, const Scaffold(body: QuickAddSheet()), size: const Size(390, 900));
    FilterChip chip() => t.widget<FilterChip>(find.widgetWithText(FilterChip, 'Ưu tiên cao'));
    expect(chip().selected, isFalse);
    await t.enterText(find.byType(TextField), 'gửi mail sếp !!');
    await t.pump();
    expect(chip().selected, isTrue);
    await t.tap(find.widgetWithText(FilterChip, 'Ưu tiên cao'));
    await t.pump();
    expect(chip().selected, isFalse);
  });

  testWidgets('chia sẻ vào: hiện lặp lại và ưu tiên đọc được từ câu', (t) async {
    await pumpApp(t, const Scaffold(body: ShareIntakeSheet(text: 'Uống thuốc 8 giờ sáng mỗi ngày !!')),
        size: const Size(390, 900));
    expect(find.textContaining('lặp hằng ngày'), findsOneWidget);
    expect(find.textContaining('Ưu tiên cao'), findsOneWidget);
  });

  testWidgets('lịch tuần máy tính bảng: sự kiện có giờ ở làn phải, sự kiện cả ngày dưới ngày', (t) async {
    final day = DateTime(2026, 12, 9, 9, 40);
    final s = sampleState(now: day)
      ..deviceCalendarOn = true
      ..deviceCalendar = DeviceCalendar((_, _) async => [
            {
              'id': 1,
              'title': 'Họp nhóm đồ án',
              'begin': DateTime(2026, 12, 9, 10).millisecondsSinceEpoch,
              'end': DateTime(2026, 12, 9, 11, 30).millisecondsSinceEpoch,
              'calendar': 'Google',
            },
            {
              'id': 2,
              'title': 'Sinh nhật Lan',
              'begin': DateTime.utc(2026, 12, 10).millisecondsSinceEpoch,
              'end': DateTime.utc(2026, 12, 11).millisecondsSinceEpoch,
              'allDay': true,
            },
          ]);
    await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(1100, 900));
    await t.tap(find.text('Tuần'));
    await t.pumpAndSettle();
    expect(find.byType(DeviceEventBlock), findsOneWidget);
    expect(find.text('Sinh nhật Lan'), findsOneWidget);
    await t.tap(find.byType(DeviceEventBlock));
    await t.pumpAndSettle();
    expect(find.text('Lịch: Google'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final (w, scale) in [(320.0, 2.0), (390.0, 1.3), (390.0, 1.0)]) {
    testWidgets('ô tiến độ không tràn: rộng ${w.toInt()}, chữ ${(scale * 100).toInt()}%', (t) async {
      await pumpApp(t, const Scaffold(body: TodayScreen()),
          state: sampleState(now: DateTime(2026, 12, 9, 9, 40)), size: Size(w, 1600), textScale: scale);
      expect(find.textContaining('việc đã xong'), findsOneWidget);
      if (scale >= 1.3 || w < 360) expect(find.textContaining('· còn'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
