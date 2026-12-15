import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/screens/backup.dart' show parseBackup;
import 'package:app_remind/screens/task_editor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart' show AndroidFlutterLocalNotificationsPlugin;
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Kiểm thử các lỗi đã xác nhận và hành vi quan trọng về độ tin cậy.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  // Ghi lại các lệnh gửi tới plugin thông báo (không có điện thoại thật).
  final calls = <String>[];
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments;
      final id = args is Map ? args['id'] : args;
      calls.add('${call.method}:$id');
      return switch (call.method) {
        'areNotificationsEnabled' || 'canScheduleExactNotifications' => true,
        'getNotificationAppLaunchDetails' => null,
        _ => null,
      };
    });
    await initTimezone();
  });

  late Directory dir;
  final db = AppDatabase.instance;
  final created = DateTime(2026, 1, 1);

  setUp(() async {
    calls.clear();
    await db.close();
    dir = await Directory.systemTemp.createTemp('reminder_rel');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Task repeating(DateTime due, RepeatRule rule, {int remindBefore = 0}) => Task(
        title: 'Việc lặp',
        dueAt: due,
        rule: rule,
        repeatAnchor: due,
        occurrenceAt: due,
        remindBefore: remindBefore,
        createdAt: created,
      );

  group('Lịch lặp nâng cao', () {
    List<DateTime> first(DateTime anchor, RepeatRule rule, int n) {
      final out = <DateTime>[anchor];
      var cur = anchor;
      while (out.length < n) {
        final s = slotAfter(anchor, rule, cur);
        if (s == null) break;
        out.add(s.at);
        cur = s.at;
      }
      return out;
    }

    test('Nhiều thứ trong tuần: thứ Hai và thứ Tư', () {
      final mon = DateTime(2026, 12, 7, 9); // Thứ Hai
      final rule = RepeatRule(kind: Repeat.weekly, weekdays: weekdayBit(1) | weekdayBit(3));
      expect(first(mon, rule, 5), [
        DateTime(2026, 12, 7, 9),
        DateTime(2026, 12, 9, 9),
        DateTime(2026, 12, 14, 9),
        DateTime(2026, 12, 16, 9),
        DateTime(2026, 12, 21, 9),
      ]);
      expect(rule.describe(mon), 'lặp vào thứ Hai và thứ Tư');
    });

    test('Ngày làm việc: thứ Sáu → thứ Hai', () {
      final fri = DateTime(2026, 12, 11, 7, 30);
      const rule = RepeatRule(kind: Repeat.weekly, weekdays: workdaysMask);
      expect(slotAfter(fri, rule, fri)!.at, DateTime(2026, 12, 14, 7, 30));
      expect(rule.describe(fri), 'lặp vào các ngày làm việc');
    });

    test('Mỗi 3 ngày và mỗi 2 tuần', () {
      final d = DateTime(2026, 12, 1, 8);
      expect(first(d, const RepeatRule(kind: Repeat.daily, interval: 3), 3),
          [d, DateTime(2026, 12, 4, 8), DateTime(2026, 12, 7, 8)]);
      final tue = DateTime(2026, 12, 8, 20);
      expect(first(tue, const RepeatRule(kind: Repeat.weekly, interval: 2), 3),
          [tue, DateTime(2026, 12, 22, 20), DateTime(2027, 1, 5, 20)]);
    });

    test('Mỗi 2 tuần vào T2 và T4 nhảy đúng khối tuần, kể cả khi bắt đầu muộn', () {
      final wed = DateTime(2026, 12, 9, 9); // Thứ Tư
      final rule = RepeatRule(kind: Repeat.weekly, interval: 2, weekdays: weekdayBit(1) | weekdayBit(3));
      expect(first(wed, rule, 4), [
        wed,
        DateTime(2026, 12, 21, 9),
        DateTime(2026, 12, 23, 9),
        DateTime(2027, 1, 4, 9),
      ]);
      // Tính từ rất xa vẫn đúng chỉ số lần lặp.
      final far = slotAfter(wed, rule, DateTime(2027, 1, 4, 10))!;
      expect(far.at, DateTime(2027, 1, 6, 9));
      expect(far.index, 4);
    });

    test('Ngày kết thúc và số lần lặp', () {
      final d = DateTime(2026, 12, 1, 8);
      final until = RepeatRule(kind: Repeat.daily, until: DateTime(2026, 12, 3));
      expect(first(d, until, 10), [d, DateTime(2026, 12, 2, 8), DateTime(2026, 12, 3, 8)]);
      const count = RepeatRule(kind: Repeat.weekly, count: 2);
      expect(first(d, count, 10), [d, DateTime(2026, 12, 8, 8)]);
      expect(count.describe(d), 'lặp vào thứ Ba, tổng 2 lần');
    });

    test('Mỗi 2 tháng từ 31/01: 31/03, 31/05 (không kẹt ngày 30/28)', () {
      final d = DateTime(2026, 1, 31, 9);
      expect(first(d, const RepeatRule(kind: Repeat.monthly, interval: 2), 3),
          [d, DateTime(2026, 3, 31, 9), DateTime(2026, 5, 31, 9)]);
    });

    test('Giữ giờ địa phương qua nhiều tháng', () {
      final d = DateTime(2026, 3, 1, 6, 45);
      final s = slotAfter(d, const RepeatRule(kind: Repeat.daily), DateTime(2026, 10, 30, 7))!;
      expect((s.at.hour, s.at.minute), (6, 45));
    });
  });

  group('Sửa việc lặp', () {
    final now = DateTime(2026, 2, 1, 8);
    final feb = Task(
      id: 1,
      title: 'Tiền nhà',
      dueAt: DateTime(2026, 2, 28, 9),
      rule: const RepeatRule(kind: Repeat.monthly),
      repeatAnchor: DateTime(2026, 1, 31, 9),
      occurrenceAt: DateTime(2026, 2, 28, 9),
      occurrenceIndex: 1,
      createdAt: created,
    );

    Task edit({DateTime? due, RepeatRule? rule, int remind = 0, EditScope scope = EditScope.thisAndFuture}) =>
        buildEditedTask(
          old: feb,
          now: now,
          title: feb.title,
          description: '',
          due: due ?? feb.dueAt,
          rule: rule ?? feb.rule,
          remindBefore: remind,
          priority: feb.priority,
          tag: '',
          keepSnooze: false,
          scope: scope,
        );

    test('Chỉ đổi số phút nhắc trước: giữ mốc gốc → 31/01 → 28/02 → 31/03', () {
      final t = edit(remind: 15);
      expect(t.repeatAnchor, DateTime(2026, 1, 31, 9));
      expect(t.remindBefore, 15);
      expect(t.nextDue(now: DateTime(2026, 2, 28, 10)), DateTime(2026, 3, 31, 9));
    });

    test('Chỉ lần này: dời hạn, các lần sau theo lịch cũ', () {
      final t = edit(due: DateTime(2026, 3, 2, 9), scope: EditScope.thisOnly);
      expect(t.dueAt, DateTime(2026, 3, 2, 9));
      expect(t.repeatAnchor, DateTime(2026, 1, 31, 9));
      expect(t.nextDue(now: DateTime(2026, 3, 2, 10)), DateTime(2026, 3, 31, 9));
    });

    test('Lần này và các lần sau: lịch tính lại từ hạn mới', () {
      final t = edit(due: DateTime(2026, 2, 15, 9));
      expect(t.repeatAnchor, DateTime(2026, 2, 15, 9));
      expect(t.nextDue(now: DateTime(2026, 2, 15, 10)), DateTime(2026, 3, 15, 9));
    });

    test('Giới hạn số lần: giữ số lần còn lại khi đổi các lần sau', () {
      final limited = feb.copyWith(rule: const RepeatRule(kind: Repeat.monthly, count: 5));
      final t = buildEditedTask(
        old: limited, now: now, title: 'x', description: '', due: DateTime(2026, 2, 20, 9),
        rule: limited.rule, remindBefore: 0, priority: Priority.medium, tag: '', keepSnooze: false,
      );
      expect(t.rule.count, 4);
    });

    test('Câu tóm tắt lịch', () {
      final mon = DateTime(2026, 12, 14, 9);
      final s = scheduleSummary(
        due: mon,
        remindBefore: 15,
        rule: RepeatRule(kind: Repeat.weekly, weekdays: weekdayBit(1) | weekdayBit(3)),
        now: DateTime(2026, 12, 8, 8),
      );
      expect(s, 'Nhắc lúc 08:45, trước hạn 15 phút; lặp vào thứ Hai và thứ Tư');
      expect(scheduleSummary(due: null, remindBefore: 0, rule: RepeatRule.none, now: mon),
          'Chưa đặt hạn nên sẽ không có lời nhắc.');
    });
  });

  group('Cơ sở dữ liệu', () {
    test('Dồn lần lặp bị lỡ: chỉ một việc mở, đếm số lần lỡ, lần tới không mất', () async {
      final t = await db.insertTask(repeating(DateTime(2026, 3, 1, 8), const RepeatRule(kind: Repeat.daily)));
      final now = DateTime(2026, 3, 4, 12);
      final rolled = await db.rollForward(now);
      expect(rolled, hasLength(1));
      final back = (await db.getTask(t.id!))!;
      expect(back.dueAt, DateTime(2026, 3, 4, 8));
      expect(back.missedCount, 3);
      expect(back.followingSlot()!.at, DateTime(2026, 3, 5, 8));
      expect((await db.getTasks()).where((x) => !x.done), hasLength(1));
      // Gọi lại không đổi gì thêm.
      expect(await db.rollForward(now), isEmpty);
    });

    test('Bỏ qua lần này: tạo lần kế tiếp, không tính vào thống kê', () async {
      final t = await db.insertTask(repeating(DateTime(2026, 3, 10, 8), const RepeatRule(kind: Repeat.daily)));
      final r = await db.completeTask(t.id!, DateTime(2026, 3, 10, 9), skip: true);
      expect(r.task!.skipped, isTrue);
      expect(r.created!.dueAt, DateTime(2026, 3, 11, 8));
      final stats = Stats.from(await db.getTasks(), DateTime(2026, 3, 10, 12));
      expect(stats.last7Days.last, 0);
    });

    test('Lịch hết số lần thì không tạo lần kế tiếp', () async {
      final t = await db.insertTask(repeating(DateTime(2026, 3, 10, 8), const RepeatRule(kind: Repeat.daily, count: 1)));
      final r = await db.completeTask(t.id!, DateTime(2026, 3, 10, 9));
      expect(r.created, isNull);
    });

    test('Dời hạn lần này giữ nguyên lịch gốc', () async {
      final t = await db.insertTask(Task(
        title: 'x',
        dueAt: DateTime(2026, 2, 28, 9),
        rule: const RepeatRule(kind: Repeat.monthly),
        repeatAnchor: DateTime(2026, 1, 31, 9),
        occurrenceAt: DateTime(2026, 2, 28, 9),
        occurrenceIndex: 1,
        createdAt: created,
      ));
      final moved = (await db.rescheduleTask(t.id!, DateTime(2026, 3, 2, 18)))!;
      expect(moved.repeatAnchor, DateTime(2026, 1, 31, 9));
      final next = (await db.completeTask(t.id!, DateTime(2026, 3, 2, 19))).created!;
      expect(next.dueAt, DateTime(2026, 3, 31, 9));
    });

    test('Nhân bản: việc mới, checklist chưa tích', () async {
      final t = await db.insertTask(Task(title: 'Gốc', dueAt: DateTime(2030, 1, 1), createdAt: created));
      await db.replaceSubtasks(t.id!, const [Subtask(title: 'A', done: true)]);
      final copy = (await db.duplicateTask(t.id!, DateTime(2026, 5, 1)))!;
      expect(copy.id, isNot(t.id));
      expect(copy.title, 'Gốc (bản sao)');
      final subs = (await db.getAllSubtasks())[copy.id]!;
      expect(subs.single.done, isFalse);
    });

    test('Không ghi đè khi việc đã bị thay đổi ở nơi khác', () async {
      final t = await db.insertTask(Task(title: 'x', dueAt: DateTime(2030, 1, 1), createdAt: created));
      final opened = (await db.getTask(t.id!))!; // Mở màn sửa.
      await db.completeTask(t.id!, DateTime(2029, 12, 31)); // Bấm Xong trên thông báo.
      await expectLater(db.saveTaskWithSubtasks(opened.copyWith(title: 'sửa'), null),
          throwsA(isA<ConflictException>()));
      expect((await db.getTask(t.id!))!.done, isTrue);
    });

    test('Lưu thất bại giữa chừng không để lại dữ liệu nửa vời', () async {
      final t = await db.insertTask(Task(title: 'x', createdAt: created));
      final stale = (await db.getTask(t.id!))!;
      await db.updateTask(stale.copyWith(title: 'y'));
      await expectLater(
          db.saveTaskWithSubtasks(stale.copyWith(title: 'z'), const [Subtask(title: 'mới')]), throwsA(anything));
      expect((await db.getAllSubtasks())[t.id], isNull);
      expect((await db.getTask(t.id!))!.title, 'y');
    });
  });

  group('Sao lưu và khôi phục', () {
    Map<String, dynamic> valid() => {
          'app': 'ReminderT',
          'version': 4,
          'exported_at': '2026-12-01T08:00:00.000',
          'tasks': [
            {'id': 1, 'title': 'a', 'done': 0, 'created_at': 0, 'repeat_rule': 3, 'due_at': 1000},
          ],
          'subtasks': [
            {'id': 1, 'task_id': 1, 'title': 's', 'done': 1},
          ],
          'notes': [
            {'id': 1, 'title': 'n', 'pinned': 0, 'updated_at': 0},
          ],
          'tags': [
            {'name': 'Nhà', 'color': 0xFF2457C5},
          ],
        };

    test('Tóm tắt file hợp lệ', () {
      final s = validateBackup(valid(), currentVersion: 4);
      expect((s.tasks, s.openTasks, s.subtasks, s.notes, s.tags), (1, 1, 1, 1, 1));
      expect(s.exportedAt, DateTime(2026, 12, 1, 8));
    });

    for (final (name, mutate) in <(String, void Function(Map<String, dynamic>))>[
      ('không phải ReminderT', (m) => m['app'] = 'Khác'),
      ('phiên bản mới hơn', (m) => m['version'] = 99),
      ('thiếu phiên bản', (m) => m.remove('version')),
      ('thiếu phần việc', (m) => m.remove('tasks')),
      ('sai kiểu tiêu đề', (m) => (m['tasks'] as List).first['title'] = 5),
      ('sai kiểu done', (m) => (m['tasks'] as List).first['done'] = 'yes'),
      ('thiếu cột bắt buộc', (m) => (m['notes'] as List).first.remove('updated_at')),
      ('cột lạ', (m) => (m['tags'] as List).first['hack'] = 1),
      ('trùng mã', (m) => (m['tasks'] as List).add({'id': 1, 'title': 'b', 'done': 0, 'created_at': 0})),
      ('việc con mồ côi', (m) => (m['subtasks'] as List).first['task_id'] = 9),
      ('ngày sao lưu sai', (m) => m['exported_at'] = 'hôm qua'),
      ('phần việc không phải danh sách', (m) => m['tasks'] = {'a': 1}),
    ]) {
      test('Từ chối file: $name', () {
        final m = valid();
        mutate(m);
        expect(() => validateBackup(m, currentVersion: 4), throwsA(isA<BackupFormatException>()));
      });
    }

    test('Từ chối file không phải JSON với lời giải thích tiếng Việt', () {
      expect(() => parseBackup(utf8.encode('không phải json')),
          throwsA(isA<BackupFormatException>().having((e) => e.message, 'message', contains('JSON'))));
    });

    test('Chấp nhận file cũ phiên bản 1 (chưa có checklist và nhãn)', () async {
      final m = valid()
        ..['version'] = 1
        ..remove('subtasks')
        ..remove('tags');
      expect(validateBackup(m, currentVersion: 4).tags, 0);
      await db.importAll(m);
      final t = (await db.getTask(1))!;
      expect(t.repeatAnchor, DateTime.fromMillisecondsSinceEpoch(1000));
    });

    test('File lỗi không làm mất dữ liệu hiện có', () async {
      await db.insertTask(Task(title: 'giữ lại', createdAt: created));
      final bad = valid();
      (bad['tasks'] as List).first['title'] = 7;
      await expectLater(db.importAll(bad), throwsA(isA<BackupFormatException>()));
      expect((await db.getTasks()).single.title, 'giữ lại');
    });

    test('Khôi phục qua AppState: tạo bản dự phòng trước, giữ checklist, nhãn, mốc lặp và giờ hoãn', () async {
      final t = await db.insertTask(Task(
        title: 'Hằng tháng',
        dueAt: DateTime(2030, 2, 28, 8),
        rule: const RepeatRule(kind: Repeat.weekly, interval: 2, weekdays: 5, count: 7),
        repeatAnchor: DateTime(2030, 1, 31, 8),
        snoozedUntil: DateTime(2030, 2, 28, 9),
        createdAt: created,
      ));
      await db.replaceSubtasks(t.id!, const [Subtask(title: 'A', done: true)]);
      await db.upsertTag(const TagInfo(name: 'Nhà', color: 1));
      final backup = jsonDecode(jsonEncode(await db.exportAll())) as Map<String, dynamic>;
      await db.deleteTask(t.id!);
      await db.insertTask(Task(title: 'sẽ bị thay', createdAt: created));

      final state = AppState();
      final r = await state.restore(backup);
      expect(File(r.safetyBackupPath).existsSync(), isTrue);
      final safety = jsonDecode(File(r.safetyBackupPath).readAsStringSync());
      expect((safety['tasks'] as List).single['title'], 'sẽ bị thay');

      final back = (await db.getTask(t.id!))!;
      expect(back.rule, const RepeatRule(kind: Repeat.weekly, interval: 2, weekdays: 5, count: 7));
      expect(back.repeatAnchor, DateTime(2030, 1, 31, 8));
      expect(back.snoozedUntil, DateTime(2030, 2, 28, 9));
      expect((await db.getAllSubtasks())[t.id]!.single.done, isTrue);
      expect((await db.getTags()).single.name, 'Nhà');
    });
  });

  group('Thông báo', () {
    test('"Nhắc ngay" huỷ lịch nhắc cũ trước khi gửi', () async {
      final t = await db.insertTask(Task(
        title: 'x',
        dueAt: DateTime.now().add(const Duration(hours: 2)),
        remindBefore: 60,
        createdAt: created,
      ));
      await NotificationService.instance.schedule(t);
      expect(calls.where((c) => c.startsWith('zonedSchedule')), isNotEmpty);
      calls.clear();
      final r = await NotificationService.instance.showNow(t);
      expect(r.status, ScheduleStatus.shownNow);
      final cancelIdx = calls.indexOf('cancel:${t.id}');
      final showIdx = calls.indexOf('show:${t.id}');
      expect(cancelIdx, greaterThanOrEqualTo(0));
      expect(showIdx, greaterThan(cancelIdx));
    });

    test('Việc lặp chưa xong có thêm lời nhắc cho lần kế tiếp theo lịch', () async {
      final due = DateTime.now().add(const Duration(hours: 1));
      final t = await db.insertTask(repeating(due, const RepeatRule(kind: Repeat.daily)));
      final r = await NotificationService.instance.schedule(t);
      expect(r.status, ScheduleStatus.scheduled);
      expect(calls, contains('zonedSchedule:${seriesNotificationId(t.id!)}'));
    });

    test('Hoàn thành việc lặp: tách "đã tạo lần kế tiếp" và kết quả đặt nhắc', () async {
      final due = DateTime.now().subtract(const Duration(minutes: 5));
      final t = await db.insertTask(repeating(due, const RepeatRule(kind: Repeat.daily)));
      final o = await completeAndSchedule(t.id!);
      expect(o.created, isNotNull);
      expect(o.nextSchedule!.status, ScheduleStatus.scheduled);
      expect(o.nextSchedule!.at, o.created!.dueAt);
    });

    test('Mã việc trong thông báo đọc lại đúng', () {
      expect(taskIdFromPayload(payloadFor(42)), 42);
      expect(taskIdFromPayload('42'), 42);
      expect(taskIdFromPayload(null), isNull);
      expect(taskIdFromPayload('rác'), isNull);
    });
  });

  group('Tiến độ hôm nay', () {
    test('Đếm việc có hạn hôm nay và việc quá hạn; bỏ qua lần bị bỏ qua', () {
      final now = DateTime(2026, 12, 8, 12);
      final s = AppState()
        ..clock = (() => now)
        ..tasks = [
          Task(title: 'xong sáng', dueAt: DateTime(2026, 12, 8, 8), done: true, completedAt: now, createdAt: created),
          Task(title: 'chiều', dueAt: DateTime(2026, 12, 8, 17), createdAt: created),
          Task(title: 'quá hạn hôm qua', dueAt: DateTime(2026, 12, 7, 9), createdAt: created),
          Task(title: 'bỏ qua', dueAt: DateTime(2026, 12, 8, 7), done: true, skipped: true, createdAt: created),
          Task(title: 'ngày mai', dueAt: DateTime(2026, 12, 9, 9), createdAt: created),
        ];
      expect(s.todayProgress, (done: 1, total: 3, left: 2));
      expect(s.nextUp!.title, 'chiều');
    });
  });
}
