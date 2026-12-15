import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/attachments.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  setUpAll(() async {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      return switch (call.method) {
        'areNotificationsEnabled' || 'canScheduleExactNotifications' => true,
        'pendingNotificationRequests' || 'getActiveNotifications' => <Object>[],
        _ => null,
      };
    });
    await initTimezone();
  });

  late Directory dir;
  final db = AppDatabase.instance;
  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v541');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });
  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Sao lưu không phình to vì tệp đính kèm', () {
    test('bản tự động / dự phòng không kèm nội dung tệp; bản ra file kèm tệp nhỏ trước, đến giới hạn', () async {
      final now = DateTime(2026, 12, 10, 9);
      final t = await db.insertTask(Task(title: 'Hồ sơ', createdAt: now));
      final small = await db.addAttachment(t.id!, List.filled(3, 1), now, name: 'nho.txt');
      final big = await db.addAttachment(t.id!, List.filled(10, 2), now, name: 'to.pdf');

      final auto = await db.exportAll(now: now);
      expect((auto['task_attachments'] as List).length, 2, reason: 'vẫn ghi danh sách tệp');
      expect(auto['task_attachment_files'], isEmpty);
      expect(auto['task_attachment_skipped'], 2);

      final capped = await db.exportAll(now: now, attachBudget: 5);
      expect((capped['task_attachment_files'] as Map).keys, [small.file]);
      expect(capped['task_attachment_skipped'], 1);

      final full = await db.exportAll(now: now, attachBudget: backupAttachBudget);
      expect((full['task_attachment_files'] as Map).keys.toSet(), {small.file, big.file});
      expect(full.containsKey('task_attachment_skipped'), isFalse);
    });

    test('khôi phục: tệp trong thùng rác được đưa về; tệp không còn ở đâu thì bỏ dòng', () async {
      final now = DateTime(2026, 12, 10, 9);
      final s = AppState()..clock = (() => now);
      final t = await db.insertTask(Task(title: 'A', createdAt: now));
      await s.load();
      final a = await s.addAttachment(t.id!, [1, 2], name: 'a.pdf');
      final b = await s.addAttachment(t.id!, [3, 4], name: 'b.pdf');
      // Bản dự phòng (không kèm nội dung tệp).
      final safety = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;

      // Khôi phục một bản không có đính kèm: tệp thành mồ côi, lần dọn sau vào thùng rác.
      final empty = Map<String, dynamic>.from(safety)
        ..['task_attachments'] = []
        ..['task_attachment_files'] = {};
      await db.importAll(empty);
      for (final x in [a, b]) {
        File(s.attachmentPath(x)).setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));
      }
      expect(await db.purgeOrphanAttachments(), 2);
      // Tệp b mất hẳn (ví dụ đã quá 7 ngày).
      await File('${await db.attachmentTrashDir}/${b.file}').delete();

      // Quay lại bản dự phòng: a về lại, b không còn nên dòng của b bị bỏ.
      await db.importAll(safety);
      await s.load();
      expect(s.attachmentsOf(t.id).map((x) => x.file), [a.file]);
      expect(File(s.attachmentPath(a)).readAsBytesSync(), [1, 2]);
    });

    test('thùng rác tệp đính kèm tự xoá sau 7 ngày', () async {
      final now = DateTime(2026, 12, 10, 9);
      final t = await db.insertTask(Task(title: 'A', createdAt: now));
      final a = await db.addAttachment(t.id!, [1], now, name: 'a.txt');
      await db.removeAttachment(a.id); // Gỡ hẳn: xoá tệp ngay.
      final stray = File('${await db.attachmentsDir}/att_1_lac.txt')..writeAsBytesSync([9]);
      stray.setLastModifiedSync(now.subtract(const Duration(days: 1)));
      await db.purgeOrphanAttachments(now: now);
      final inTrash = File('${await db.attachmentTrashDir}/att_1_lac.txt');
      expect(inTrash.existsSync(), isTrue);
      await db.purgeOrphanAttachments(now: now.add(const Duration(days: 6)));
      expect(inTrash.existsSync(), isTrue);
      await db.purgeOrphanAttachments(now: now.add(const Duration(days: 8)));
      expect(inTrash.existsSync(), isFalse);
    });
  });

  test('việc lặp: lần kế tiếp giữ tệp đính kèm, gỡ ở một lần không mất tệp của lần kia', () async {
    final now = DateTime(2026, 12, 10, 9);
    final s = AppState()..clock = (() => now);
    final t = await db.insertTask(Task(
        title: 'Đóng tiền nhà',
        dueAt: DateTime(2026, 12, 11, 8),
        rule: const RepeatRule(kind: Repeat.monthly),
        repeatAnchor: DateTime(2026, 12, 11, 8),
        createdAt: now));
    await s.load();
    final a = await s.addAttachment(t.id!, [5, 5], name: 'hop_dong.pdf');
    final o = await s.complete(s.taskById(t.id!)!);
    final next = o!.result.created!;
    expect(s.attachmentsOf(next.id).single.file, a.file);
    await s.removeAttachment(s.attachmentsOf(next.id).single.id);
    expect(File(s.attachmentPath(a)).existsSync(), isTrue, reason: 'lần trước vẫn dùng tệp này');
    expect(s.attachmentsOf(t.id), hasLength(1));
  });

  test('nút "Để lần sau" chỉ đóng thông báo, không đổi việc', () async {
    final now = DateTime(2026, 12, 10, 9);
    final t = await db.insertTask(Task(title: 'Sạc pin', createdAt: now));
    await handleResponse(NotificationResponse(
      notificationResponseType: NotificationResponseType.selectedNotificationAction,
      actionId: actionContextLater,
      payload: payloadFor(t.id!),
    ));
    final after = await db.getTask(t.id!);
    expect(after!.done, isFalse);
    expect(after.snoozedUntil, isNull);
  });
}
