import 'dart:convert';
import 'dart:io';

import 'package:app_remind/data/ics_export.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/pdf_export.dart';
import 'package:app_remind/screens/export_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/widgets.dart' as pw;

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 12, 10, 9);

  group('Tệp lịch .ics', () {
    test('sự kiện, việc không giờ, ký tự đặc biệt, gập dòng', () {
      final ics = buildIcs([
        Task(
            id: 1,
            title: 'Họp nhóm; chốt slide, in tài liệu',
            description: 'Dòng 1\nDòng 2',
            dueAt: DateTime(2026, 12, 10, 15),
            durationMin: 60,
            remindBefore: 15,
            priority: Priority.high,
            createdAt: now),
        Task(id: 2, title: 'Đọc sách', createdAt: now),
        Task(id: 3, title: 'Đã xoá', deletedAt: now, createdAt: now),
        Task(id: 4, title: 'Tiêu đề rất dài ${'Nguyễn Văn Ánh ' * 10}', dueAt: DateTime(2026, 12, 11, 8), createdAt: now),
      ], now: now, subtasks: {
        2: const [Subtask(id: 1, taskId: 2, title: 'Chương 1', done: true)],
      });
      expect(ics, startsWith('BEGIN:VCALENDAR\r\n'));
      expect(ics, endsWith('END:VCALENDAR\r\n'));
      expect(ics, contains('SUMMARY:Họp nhóm\\; chốt slide\\, in tài liệu'));
      expect(ics, contains('DESCRIPTION:Dòng 1\\nDòng 2'));
      // 15:00 giờ Việt Nam (máy kiểm thử có thể ở múi giờ khác: so với toUtc).
      expect(ics, contains('DTEND:${icsTime(DateTime(2026, 12, 10, 15))}'));
      expect(ics, contains('DTSTART:${icsTime(DateTime(2026, 12, 10, 14))}'));
      expect(ics, contains('TRIGGER:-PT15M'));
      expect(ics, contains('PRIORITY:1'));
      expect(ics, contains('BEGIN:VTODO'));
      expect(ics, contains('[x] Chương 1'));
      expect(ics, isNot(contains('Đã xoá')));
      for (final line in ics.split('\r\n')) {
        expect(utf8.encode(line).length, lessThanOrEqualTo(75), reason: line);
      }
      // Gập lại đúng: bỏ "\r\n " là ra nội dung gốc.
      expect(ics.replaceAll('\r\n ', ''), contains('Nguyễn Văn Ánh Nguyễn Văn Ánh'));
    });

    test('lịch lặp chuyển sang RRULE', () {
      Task rep(RepeatRule r, DateTime due, {int index = 0}) =>
          Task(id: 9, title: 'x', dueAt: due, rule: r, repeatAnchor: due, occurrenceIndex: index, createdAt: now);
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.daily, interval: 2), now)), 'RRULE:FREQ=DAILY;INTERVAL=2');
      expect(icsRrule(rep(RepeatRule(kind: Repeat.weekly, weekdays: weekdayBit(1) | weekdayBit(3)), now)),
          'RRULE:FREQ=WEEKLY;BYDAY=MO,WE');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.monthly, weekdays: monthlyLastDay), now)),
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=-1');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.monthly, weekdays: 2 * 8 + 1), now)), 'RRULE:FREQ=MONTHLY;BYDAY=2MO');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.monthly, weekdays: 5 * 8 + 5), now)), 'RRULE:FREQ=MONTHLY;BYDAY=-1FR');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.monthly), DateTime(2026, 1, 30, 9))),
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=28,29,30;BYSETPOS=-1');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.daily, count: 5), now, index: 2)), 'RRULE:FREQ=DAILY;COUNT=3');
      expect(icsRrule(rep(const RepeatRule(kind: Repeat.daily, count: 5), now, index: 5)), isNull);
      expect(icsRrule(rep(RepeatRule(kind: Repeat.daily, until: DateTime(2026, 12, 31)), now)),
          'RRULE:FREQ=DAILY;UNTIL=${icsTime(DateTime(2026, 12, 31, 23, 59, 59))}');
    });
  });

  group('PDF kế hoạch', () {
    final tasks = [
      Task(id: 1, title: 'Quá hạn hôm qua', dueAt: now.subtract(const Duration(days: 1)), createdAt: now),
      Task(id: 2, title: 'Hôm nay', dueAt: now.add(const Duration(hours: 2)), createdAt: now),
      Task(id: 3, title: 'Tuần sau nữa', dueAt: now.add(const Duration(days: 9)), createdAt: now),
      Task(id: 4, title: 'Không giờ', createdAt: now),
      Task(id: 5, title: 'Xong rồi', done: true, dueAt: now, createdAt: now),
    ];
    test('phạm vi chọn đúng việc và sắp theo giờ', () {
      expect(tasksInRange(tasks, ExportRange.today, now).map((t) => t.id), [1, 2]);
      expect(tasksInRange(tasks, ExportRange.week, now).map((t) => t.id), [1, 2]);
      expect(tasksInRange(tasks, ExportRange.open, now).map((t) => t.id), [1, 2, 3, 4]);
      expect(groupForPrint(tasksInRange(tasks, ExportRange.open, now), now).map((g) => g.$1).toList(),
          ['Quá hạn', 'Hôm nay, 10/12', 'Thứ Bảy, 19/12', 'Không có giờ']);
    });

    test('tạo được PDF có chữ tiếng Việt', () async {
      final reg = pw.Font.ttf(File('assets/fonts/BeVietnamPro-Regular.ttf').readAsBytesSync().buffer.asByteData());
      final bold = pw.Font.ttf(File('assets/fonts/BeVietnamPro-SemiBold.ttf').readAsBytesSync().buffer.asByteData());
      final many = [for (var i = 0; i < 120; i++) Task(id: 100 + i, title: 'Việc số $i: ôn tập chương ${i % 9}', dueAt: now.add(Duration(hours: i)), createdAt: now)];
      final bytes = await buildPlanPdf(tasks: many, rangeLabel: 'Mọi việc', now: now, regular: reg, bold: bold);
      expect(ascii.decode(bytes.sublist(0, 5)), '%PDF-');
      expect(bytes.length, greaterThan(5000));
      final empty = await buildPlanPdf(tasks: const [], rangeLabel: 'Hôm nay', now: now, regular: reg, bold: bold);
      expect(ascii.decode(empty.sublist(0, 5)), '%PDF-');
    });
  });

  testWidgets('bảng Xuất kế hoạch vừa màn 320dp, chữ 200%', (tester) async {
    final s = sampleState(now: now);
    await pumpApp(tester, const Scaffold(body: ExportSheet()), state: s, size: const Size(320, 640), textScale: 2);
    expect(find.text('Xuất kế hoạch'), findsOneWidget);
    await tester.tap(find.text('Lịch .ics'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Google Calendar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
