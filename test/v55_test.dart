import 'dart:convert';
import 'dart:io';

import 'package:app_remind/data/backup_crypto.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/crash_log.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/task_import.dart';
import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/screens/crash_screen.dart';
import 'package:app_remind/screens/import_screen.dart';
import 'package:app_remind/ui/feature_tips.dart';
import 'package:app_remind/ui/palette.dart';
import 'package:app_remind/ui/widget_colors.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  final now = DateTime(2026, 12, 13, 14, 0); // Chủ nhật.

  group('Mật khẩu sao lưu', () {
    test('Khoá rồi mở lại đúng nội dung, sai mật khẩu bị từ chối', () async {
      final data = <String, Object?>{'format': 'remindert', 'exported_at': '2026-12-13T10:00:00', 'tasks': [1, 2, 3]};
      final k = await BackupCrypto.derive('matkhau123', iterations: 2000);
      final sealed = await BackupCrypto.seal(data, k);
      expect(BackupCrypto.isEncrypted(sealed), isTrue);
      expect(jsonEncode(sealed).contains('tasks'), isFalse);
      expect(sealed['exported_at'], '2026-12-13T10:00:00');
      final back = await BackupCrypto.open(jsonDecode(jsonEncode(sealed)) as Map, 'matkhau123');
      expect(back['tasks'], [1, 2, 3]);
      await expectLater(BackupCrypto.open(sealed, 'sai-roi'), throwsA(isA<WrongBackupPassword>()));
      expect(await BackupCrypto.openWithKey(sealed, k), containsPair('format', 'remindert'));
    });

    test('File hỏng báo lỗi định dạng, không phải sai mật khẩu', () async {
      await expectLater(
          BackupCrypto.open({'format': encryptedBackupFormat, 'v': 1}, 'x'), throwsA(isA<BackupFormatException>()));
      await expectLater(BackupCrypto.open({'format': encryptedBackupFormat, 'v': 2, 'salt': 'AA==', 'iter': 2000, 'data': 'AA=='}, 'x'),
          throwsA(isA<BackupFormatException>()));
    });

    test('Mật khẩu ngắn bị từ chối; khoá cất và đọc lại được', () async {
      expect(BackupCrypto.checkPassword('12345'), isNotNull);
      expect(BackupCrypto.checkPassword('123456'), isNull);
      FlutterSecureStorage.setMockInitialValues({});
      final store = BackupKeyStore();
      expect(await store.read(), isNull);
      final k = await BackupCrypto.derive('abcdef', iterations: 1000);
      await store.write(k);
      final r = await store.read();
      expect(r!.key, k.key);
      expect(r.iterations, 1000);
      await store.clear();
      expect(await store.read(), isNull);
    });
  });

  group('Nhật ký lỗi', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('crash'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('Ghi, gộp lỗi lặp, đọc cả lỗi Android, cắt bớt khi dài', () async {
      final log = CrashLog(maxBytes: 3000, keep: 5)..directory = dir;
      log.record(StateError('hỏng 1'), StackTrace.current, at: now);
      log.record(StateError('hỏng 1'), StackTrace.current, at: now.add(const Duration(seconds: 2)));
      log.record(StateError('hỏng 2'), null, source: 'flutter', at: now.add(const Duration(minutes: 1)));
      File('${dir.path}/android.jsonl').writeAsStringSync(
          '${jsonEncode({'at': '2026-12-13T15:00:00.000', 'src': 'android', 'msg': 'java.lang.RuntimeException: x', 'stack': '', 'ver': '5.5.0+13'})}\nrác\n');
      var list = await log.read();
      expect(list.length, 3);
      expect(list.first.fatal, isTrue);
      expect(list.first.sourceLabel, 'App bị đóng đột ngột');
      final report = CrashLog.report(list, device: 'samsung SM-S928B');
      expect(report, contains('samsung SM-S928B'));
      expect(report, contains('hỏng 2'));
      for (var i = 0; i < 40; i++) {
        log.record(StateError('lỗi số $i ${'x' * 100}'), null, at: now.add(Duration(minutes: 10 + i)));
      }
      list = await log.read();
      expect(list.length, lessThanOrEqualTo(30));
      await log.clear();
      expect(await log.read(), isEmpty);
    });
  });

  group('Nhập lịch .ics', () {
    const ics = 'BEGIN:VCALENDAR\r\n'
        'VERSION:2.0\r\n'
        'BEGIN:VEVENT\r\n'
        'UID:a1\r\n'
        'DTSTART:20261215T020000Z\r\n'
        'DTEND:20261215T033000Z\r\n'
        'SUMMARY:Họp nhóm\\, dự án\r\n'
        'DESCRIPTION:Dòng 1\\nDòng 2 rất dài được gập\r\n'
        '  lại\r\n'
        'PRIORITY:1\r\n'
        'BEGIN:VALARM\r\n'
        'TRIGGER:-PT15M\r\n'
        'ACTION:DISPLAY\r\n'
        'END:VALARM\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'UID:a2\r\n'
        'DTSTART;TZID=Asia/Ho_Chi_Minh:20261214T070000\r\n'
        'DTEND;TZID=Asia/Ho_Chi_Minh:20261214T073000\r\n'
        'RRULE:FREQ=WEEKLY;BYDAY=MO,WE,FR;COUNT=10\r\n'
        'SUMMARY:Chạy bộ\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'UID:a2\r\n'
        'RECURRENCE-ID;TZID=Asia/Ho_Chi_Minh:20261216T070000\r\n'
        'DTSTART;TZID=Asia/Ho_Chi_Minh:20261216T080000\r\n'
        'SUMMARY:Chạy bộ (dời)\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART;VALUE=DATE:20261224\r\n'
        'SUMMARY:Giáng sinh\r\n'
        'RRULE:FREQ=YEARLY\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261201T020000Z\r\n'
        'SUMMARY:Đã qua\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VEVENT\r\n'
        'DTSTART:20261220T020000Z\r\n'
        'SUMMARY:Bị huỷ\r\n'
        'STATUS:CANCELLED\r\n'
        'END:VEVENT\r\n'
        'BEGIN:VTODO\r\n'
        'SUMMARY:Mua quà\r\n'
        'DUE;VALUE=DATE:20261220\r\n'
        'END:VTODO\r\n'
        'END:VCALENDAR\r\n';

    test('Đọc sự kiện, giờ, thời lượng, lặp, nhắc trước', () {
      final r = parseImport(ics, name: 'lich.ics', now: now);
      expect(r.source, ImportSource.ics);
      expect(r.skipped, 2); // Bản dời của sự kiện lặp và sự kiện bị huỷ.
      final byTitle = {for (final d in r.drafts) d.title: d};
      final meet = byTitle['Họp nhóm, dự án']!;
      expect(meet.start, DateTime.utc(2026, 12, 15, 2).toLocal());
      expect(meet.durationMin, 90);
      expect(meet.priority, Priority.high);
      expect(meet.remindBefore, 15);
      expect(meet.description, 'Dòng 1\nDòng 2 rất dài được gập lại');
      final run = byTitle['Chạy bộ']!;
      expect(run.start, DateTime.utc(2026, 12, 14, 0).toLocal());
      expect(run.rule.kind, Repeat.weekly);
      expect(run.rule.count, 10);
      expect(run.rule.weekdays, weekdayBit(1) | weekdayBit(3) | weekdayBit(5));
      final xmas = byTitle['Giáng sinh']!;
      expect(xmas.start, DateTime(2026, 12, 24, 9));
      expect(xmas.rule.interval, 12);
      expect(xmas.warning, contains('cả ngày'));
      expect(byTitle['Đã qua']!.suggested, isFalse);
      expect(byTitle['Mua quà']!.start, DateTime(2026, 12, 20, 9));
      final t = meet.toTask(now);
      expect(t.dueAt, meet.start!.add(const Duration(minutes: 90)));
      expect(t.isBlock, isTrue);
      expect(t.remindBefore, 15);
      final rt = run.toTask(now);
      expect(rt.repeatAnchor, rt.dueAt);
    });

    test('Lặp hằng tháng theo thứ và ngày cuối tháng', () {
      expect(icsRule('FREQ=MONTHLY;BYDAY=-1FR', now)!.weekdays, 5 * 8 + 5);
      expect(icsRule('FREQ=MONTHLY;BYDAY=2MO;INTERVAL=2', now)!.weekdays, 2 * 8 + 1);
      expect(icsRule('FREQ=MONTHLY;BYMONTHDAY=-1', now)!.weekdays, monthlyLastDay);
      expect(icsRule('FREQ=HOURLY', now), isNull);
      expect(icsRule('FREQ=DAILY;UNTIL=20270101T000000Z', now)!.until, isNotNull);
    });

    test('Tệp không phải lịch báo lỗi rõ ràng', () {
      expect(() => parseIcs('xin chào', now: now), throwsA(isA<ImportFormatException>()));
    });
  });

  group('Nhập Google Tasks, Todoist, CSV, chữ', () {
    test('Google Tasks từ Takeout', () {
      final j = jsonEncode({
        'kind': 'tasks#taskLists',
        'items': [
          {
            'title': 'Việc nhà',
            'items': [
              {'id': 'p', 'title': 'Dọn nhà', 'status': 'needsAction', 'due': '2026-12-20T00:00:00.000Z', 'notes': 'Phòng khách'},
              {'id': 'c', 'title': 'Lau kính', 'status': 'needsAction', 'parent': 'p'},
              {'id': 'd', 'title': 'Đã làm', 'status': 'completed'},
              {'id': 'x', 'title': 'Đã xoá', 'status': 'needsAction', 'deleted': true},
            ],
          },
        ],
      });
      final r = parseImport(j, name: 'Tasks.json', now: now);
      expect(r.source, ImportSource.googleTasks);
      expect(r.drafts.length, 3);
      expect(r.skipped, 1);
      expect(r.drafts[0].start, DateTime(2026, 12, 20, 9));
      expect(r.drafts[0].tag, 'Việc nhà');
      expect(r.drafts[1].description, contains('Việc con của: Dọn nhà'));
      expect(r.drafts[2].suggested, isFalse);
    });

    test('Todoist CSV: ưu tiên, nhãn, mục, ghi chú, hạn tiếng Anh', () {
      const csv = 'TYPE,CONTENT,DESCRIPTION,PRIORITY,INDENT,AUTHOR,RESPONSIBLE,DATE,DATE_LANG,TIMEZONE,DURATION,DURATION_UNIT\n'
          'section,Công việc,,,,,,,,,,\n'
          'task,Gửi email @work,,1,1,,,tomorrow 9am,en,,30,minute\n'
          'note,Nhớ đính kèm file,,,,,,,,,,\n'
          'task,Viết phần mở đầu,,4,2,,,Dec 20,en,,,None\n'
          'task,Tập gym,,3,1,,,every monday at 6pm,en,,,None\n'
          'task,"Việc ""lạ""",,4,1,,,someday maybe,en,,,None\n';
      final r = parseImport(csv, name: 'todoist.csv', now: now);
      expect(r.source, ImportSource.todoist);
      expect(r.drafts.length, 4);
      final mail = r.drafts[0];
      expect(mail.title, 'Gửi email');
      expect(mail.tag, 'work');
      expect(mail.priority, Priority.high);
      expect(mail.start, DateTime(2026, 12, 14, 9));
      expect(mail.durationMin, 30);
      expect(mail.description, 'Nhớ đính kèm file');
      expect(r.drafts[1].tag, 'Công việc');
      expect(r.drafts[1].description, contains('Việc con của: Gửi email'));
      expect(r.drafts[1].start, DateTime(2026, 12, 20, 9));
      final gym = r.drafts[2];
      expect(gym.priority, Priority.low);
      expect(gym.rule.kind, Repeat.weekly);
      expect(gym.start, DateTime(2026, 12, 14, 18));
      expect(r.drafts[3].title, 'Việc "lạ"');
      expect(r.drafts[3].start, isNull);
      expect(r.drafts[3].warning, contains('someday'));
    });

    test('CSV của ReminderT (dấu ; kiểu Excel) đọc lại được', () {
      const csv = '﻿Tên việc;Mô tả;Bắt đầu;Hạn;Thời lượng (phút);Ưu tiên;Nhãn;Danh sách;Trạng thái;Xong lúc\n'
          'Ôn thi;Chương 3;2026-12-15 08:00;2026-12-15 09:30;90;Cao;Học;;Chưa xong;\n'
          'Cũ;;;2026-12-01 10:00;;Thấp;;;Xong;2026-12-01 10:05\n'
          'Rác;;;;;;;;Thùng rác;\n';
      final r = parseImport(csv, name: 'ReminderT_viec.csv', now: now);
      expect(r.source, ImportSource.csv);
      expect(r.drafts.length, 2);
      expect(r.skipped, 1);
      final a = r.drafts[0];
      expect(a.start, DateTime(2026, 12, 15, 8));
      expect(a.dueAt, DateTime(2026, 12, 15, 9, 30));
      expect(a.priority, Priority.high);
      expect(a.tag, 'Học');
      expect(r.drafts[1].done, isTrue);
      expect(r.drafts[1].priority, Priority.low);
    });

    test('Danh sách chữ dùng cách đọc của Thêm nhanh', () {
      final r = parseImport('- Mua sữa\n2. mai 9h họp nhóm\n[x] Đã xong rồi\n\n* thứ 6 nộp báo cáo !!', now: now);
      expect(r.source, ImportSource.text);
      expect(r.drafts.map((d) => d.title), ['Mua sữa', 'họp nhóm', 'Đã xong rồi', 'nộp báo cáo']);
      expect(r.drafts[1].start, DateTime(2026, 12, 14, 9));
      expect(r.drafts[2].done, isTrue);
      expect(r.drafts[3].priority, Priority.high);
    });

    test('Ngày tiếng Anh', () {
      expect(parseEnglishDate('today', now)!.$1, DateTime(2026, 12, 13, 9));
      expect(parseEnglishDate('20 december 2027 14:30', now)!.$1, DateTime(2027, 12, 20, 14, 30));
      expect(parseEnglishDate('jan 5', now)!.$1, DateTime(2027, 1, 5, 9));
      expect(parseEnglishDate('every weekday', now)!.$2.weekdays, 31);
      expect(parseEnglishDate('every 2 days', now)!.$2.interval, 2);
      expect(parseEnglishDate('friday 7pm', now)!.$1, DateTime(2026, 12, 18, 19));
      expect(parseEnglishDate('blah', now), isNull);
    });
  });

  group('Giao diện 5.5', () {
    for (final (w, scale) in [(320.0, 1.0), (320.0, 2.0), (390.0, 1.0)]) {
      testWidgets('Xem trước khi nhập không tràn: rộng $w, chữ ${(scale * 100).round()}%', (t) async {
        final r = parseCsvTasks(
            'Tên việc,Hạn\nMột việc có cái tên rất là dài để thử xem chữ có xuống dòng đúng hay không,2026-12-20 10:00\n'
            'Việc hai,someday\n',
            now: now);
        await pumpApp(t, ImportPreviewScreen(result: r), size: Size(w, 700), textScale: scale);
        expect(t.takeException(), isNull);
        expect(find.text('Thêm 2 việc'), findsOneWidget);
        await t.tap(find.byTooltip('Bỏ chọn hết'));
        await t.pump();
        expect(find.text('Thêm 0 việc'), findsOneWidget);
      });
    }

    testWidgets('Nhật ký lỗi hiện lỗi và nút gửi', (t) async {
      final dir = Directory.systemTemp.createTempSync('crashui');
      addTearDown(() => dir.deleteSync(recursive: true));
      final log = CrashLog()..directory = dir;
      log.record(StateError('Không mở được màn hình'), StackTrace.current, at: now);
      await t.runAsync(() async {
        await pumpApp(t, CrashScreen(log: log), size: const Size(320, 700), textScale: 2, settle: false);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump();
      }
      expect(t.takeException(), isNull);
      await t.drag(find.byType(ListView), const Offset(0, -500));
      await t.pump();
      expect(t.takeException(), isNull);
      expect(find.text('Gửi báo lỗi'), findsOneWidget);
      expect(find.text('Lỗi trong lúc chạy'), findsOneWidget);
    });
  });

  group('Widget theo màu app, mẹo', () {
    test('Bộ màu widget đủ vai trò, chữ đọc được trên nền', () {
      for (final p in appPalettes) {
        for (final dark in [false, true]) {
          final set = widgetColorSet(p, dark: dark);
          expect(set.keys.toSet(), {'bg', 'row', 'text', 'subtle', 'accent', 'onAccent', 'tile', 'onTile'});
          Color c(String k) => Color(int.parse(set[k]!.substring(1), radix: 16));
          double ratio(Color a, Color b) {
            final la = a.computeLuminance(), lb = b.computeLuminance();
            return (la > lb ? la + .05 : lb + .05) / (la > lb ? lb + .05 : la + .05);
          }
          expect(ratio(c('text'), c('bg')), greaterThan(4.5), reason: '${p.id} dark=$dark');
          expect(ratio(c('onAccent'), c('accent')), greaterThan(2.5), reason: '${p.id} dark=$dark');
          expect(set['bg'], matches(RegExp(r'^#[0-9A-F]{8}$')));
        }
      }
    });

    test('Dữ liệu widget chỉ có màu khi bật', () {
      final s = sampleState(now: now);
      expect(widgetPayload(s).containsKey('theme'), isFalse);
      s.widgetAppColors = true;
      final theme = widgetPayload(s)['theme'] as Map;
      expect((theme['light'] as Map)['accent'], hexOf(s.palette.primary));
    });

    test('Mỗi ngày một mẹo chưa xem, tắt thì thôi', () async {
      final s = sampleState(now: now);
      final a = await s.takeDailyTip();
      expect(a, isNotNull);
      expect(await s.takeDailyTip(), isNull);
      s.clock = () => now.add(const Duration(days: 1));
      final b = await s.takeDailyTip();
      expect(b!.id, isNot(a!.id));
      s.clock = () => now.add(const Duration(days: 2));
      s.tipsOn = false;
      expect(await s.takeDailyTip(), isNull);
      expect(featureTips.map((t) => t.id).toSet().length, featureTips.length);
    });

    testWidgets('Màn mẹo không tràn ở 320dp, chữ 200%', (t) async {
      await pumpApp(t, const TipsScreen(), size: const Size(320, 640), textScale: 2);
      expect(t.takeException(), isNull);
    });
  });

  test('Thêm nhiều việc: tách theo dấu phẩy nhưng giữ "thứ 2, 4, 6"', () {
    expect(parseBrainDump('8h họp, 10h nộp bài, chiều 4h đi chợ', now).length, 3);
    expect(parseBrainDump('tập yoga thứ 2, 4, 6 6h sáng', now), isEmpty);
    expect(parseQuickAdd('tập yoga thứ 2, 4, 6 6h sáng', now).rule.kind, Repeat.weekly);
  });
}
