import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/attachments.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/context_triggers.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/task_attachments.dart';
import 'package:app_remind/screens/task_editor.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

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

  group('Tên và định dạng tệp đính kèm', () {
    test('tên lưu an toàn, giữ phần mở rộng', () {
      expect(attachmentFileName('Hoá đơn tháng 12.PDF', 1, 'ab12cd34'), 'att_1_ab12cd34.pdf');
      expect(attachmentFileName('khong_duoi', 1, 'x'), 'att_1_x.bin');
      expect(attachmentFileName('../../etc/passwd', 1, 'x'), 'att_1_x.bin');
      expect(isSafeAttachmentName('att_1_ab.pdf'), isTrue);
      expect(isSafeAttachmentName('../att_1.pdf'), isFalse);
      expect(isSafeAttachmentName('img_1.jpg'), isFalse);
      expect(guessKind('a.JPG'), AttachKind.image);
      expect(guessKind('b.m4a'), AttachKind.audio);
      expect(guessKind('c.docx'), AttachKind.file);
      expect(formatBytes(512), '512 B');
      expect(formatBytes(1536), '2 KB');
      expect(formatBytes(1200000), '1,1 MB');
      expect(formatClip(65000), '1:05');
    });

    test('file sao lưu: đính kèm của việc không có hoặc tên lạ bị từ chối', () {
      expect(() => validateAttachments({'task_attachments': [{'task_id': 9, 'file': 'att_1.pdf'}]}, {1}),
          throwsA(isA<BackupFormatException>()));
      expect(() => validateAttachments({'task_attachments': [{'task_id': 1, 'file': '../x.pdf'}]}, {1}),
          throwsA(isA<BackupFormatException>()));
      expect(() => validateAttachments({'task_attachment_files': {'/etc/x': 'AA=='}}, {1}),
          throwsA(isA<BackupFormatException>()));
      validateAttachments({}, {1}); // File cũ: không có phần này.
    });
  });

  group('Đính kèm trong cơ sở dữ liệu', () {
    late Directory dir;
    final db = AppDatabase.instance;
    setUp(() async {
      await db.close();
      dir = await Directory.systemTemp.createTemp('v54_att');
      AppDatabase.pathOverride = '${dir.path}/test.db';
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    test('thêm, đổi tên, gỡ; xoá hẳn việc thì xoá cả tệp', () async {
      final now = DateTime(2026, 12, 10, 9);
      final s = AppState()..clock = (() => now);
      final t = await db.insertTask(Task(title: 'Nộp hồ sơ', createdAt: now));
      await s.load();
      final a = await s.addAttachment(t.id!, utf8.encode('xin chào'), name: 'giay to.pdf');
      expect(a.kind, AttachKind.file);
      expect(a.size, 9);
      expect(File(s.attachmentPath(a)).existsSync(), isTrue);
      expect(s.attachmentsOf(t.id).single.name, 'giay to.pdf');
      await s.renameAttachment(a.id, 'Giấy tờ');
      expect(s.attachmentsOf(t.id).single.name, 'Giấy tờ');

      final b = await s.addAttachment(t.id!, [1, 2, 3], name: 'anh.png');
      expect(b.kind, AttachKind.image);
      await s.removeAttachment(b.id);
      expect(File(s.attachmentPath(b)).existsSync(), isFalse);

      // Ghi âm: tệp đã nằm sẵn trong thư mục đính kèm.
      final path = await s.newRecordingPath();
      await File(path).writeAsBytes([0, 1]);
      final r = await s.addRecording(t.id!, path, 4200);
      expect(r.kind, AttachKind.audio);
      expect(r.durationMs, 4200);
      expect(r.name, startsWith('Ghi âm'));

      await db.deleteTask(t.id!);
      await s.load();
      expect(s.attachmentsOf(t.id), isEmpty);
      expect(File(s.attachmentPath(a)).existsSync(), isFalse);
      expect(File(path).existsSync(), isFalse);
    });

    test('không gắn tệp nằm ngoài thư mục đính kèm, giới hạn số tệp', () async {
      final now = DateTime(2026, 12, 10, 9);
      final t = await db.insertTask(Task(title: 'A', createdAt: now));
      final outside = File('${dir.path}/att_1_x.pdf')..writeAsBytesSync([1]);
      expect(() => db.addAttachmentFile(t.id!, outside.path, now, kind: AttachKind.file, name: 'x'), throwsArgumentError);
      for (var i = 0; i < maxAttachmentsPerTask; i++) {
        await db.addAttachment(t.id!, [i], now, name: 'f$i.txt');
      }
      expect(() => db.addAttachment(t.id!, [1], now, name: 'nua.txt'), throwsStateError);
      expect(() => db.addAttachment(t.id!, List.filled(maxAttachmentBytes + 1, 0), now, name: 'to.bin'), throwsStateError);
    });

    test('ngữ cảnh: lưu, báo Android, nhắc một lần, theo sang lần lặp, sao lưu', () async {
      var now = DateTime(2026, 12, 10, 20);
      final watched = <String>[];
      final s = AppState()
        ..clock = (() => now)
        ..contextWatch = ({required bool charge, required List<String> bluetooth}) async =>
            watched.add('$charge|${bluetooth.join(',')}');
      final t = await db.insertTask(Task(
          title: 'Uống thuốc',
          dueAt: DateTime(2026, 12, 11, 8),
          rule: const RepeatRule(kind: Repeat.daily),
          repeatAnchor: DateTime(2026, 12, 11, 8),
          createdAt: now));
      await s.load();
      await s.setTaskContext(t.id!, const ContextTrigger(taskId: 0, kind: ContextKind.charge));
      expect(s.contextOf(t.id)?.kind, ContextKind.charge);
      expect(watched.last, 'true|');
      expect(await s.handleContextEvent('charge'), 1);
      expect(await s.handleContextEvent('charge'), 0, reason: 'vừa nhắc xong');
      now = now.add(const Duration(hours: 4));
      expect(await s.handleContextEvent('charge'), 1);

      final data = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;
      expect((data['task_contexts'] as List).single['kind'], 'charge');

      final o = await s.complete(s.taskById(t.id!)!);
      final next = o!.result.created!;
      expect(s.contextOf(next.id)?.kind, ContextKind.charge, reason: 'lần lặp kế tiếp vẫn nhắc khi sạc');
      expect(s.contextOf(next.id)?.lastFired, isNull);

      await s.setTaskContext(next.id!, null);
      expect(watched.last, 'false|');
      await db.importAll(data);
      await s.load();
      expect(s.contextOf(t.id)?.kind, ContextKind.charge);
    });

    test('sao lưu và khôi phục mang theo tệp đính kèm; file cũ làm trống phần này', () async {
      final now = DateTime(2026, 12, 10, 9);
      final s = AppState()..clock = (() => now);
      final t = await db.insertTask(Task(title: 'Có tệp', createdAt: now));
      await s.load();
      final a = await s.addAttachment(t.id!, [7, 7, 7], name: 've.pdf');
      final data = jsonDecode(jsonEncode(await db.exportAll(now: now, attachBudget: backupAttachBudget))) as Map<String, dynamic>;
      expect((data['task_attachments'] as List).length, 1);
      expect((data['task_attachment_files'] as Map).keys.single, a.file);

      await s.removeAttachment(a.id);
      expect(File(s.attachmentPath(a)).existsSync(), isFalse);
      await db.importAll(data);
      await s.load();
      expect(s.attachmentsOf(t.id).single.file, a.file);
      expect(File(s.attachmentPath(a)).readAsBytesSync(), [7, 7, 7]);

      final old = Map<String, dynamic>.from(data)
        ..remove('task_attachments')
        ..remove('task_attachment_files');
      await db.importAll(old);
      await s.load();
      expect(s.attachmentsOf(t.id), isEmpty);
      // Tệp mồ côi được chuyển vào thùng rác ở lần dọn sau (tệp cũ hơn 1 giờ).
      File(s.attachmentPath(a)).setLastModifiedSync(DateTime.now().subtract(const Duration(hours: 2)));
      expect(await db.purgeOrphanAttachments(), 1);
      expect(File(s.attachmentPath(a)).existsSync(), isFalse);
      expect(File('${await db.attachmentTrashDir}/${a.file}').existsSync(), isTrue);
    });
  });

  group('Nhắc theo ngữ cảnh: quy tắc', () {
    final now = DateTime(2026, 12, 10, 20);
    final tasks = [
      Task(id: 1, title: 'Sạc pin dự phòng', createdAt: now),
      Task(id: 2, title: 'Mua xăng', createdAt: now),
      Task(id: 3, title: 'Đã xong', done: true, createdAt: now),
      Task(id: 4, title: 'Đang hoãn', snoozedUntil: now.add(const Duration(hours: 1)), createdAt: now),
    ];
    final triggers = {
      1: const ContextTrigger(taskId: 1, kind: ContextKind.charge),
      2: const ContextTrigger(taskId: 2, kind: ContextKind.bluetooth, device: 'aa:bb:cc:dd:ee:ff', deviceName: 'Xe'),
      3: const ContextTrigger(taskId: 3, kind: ContextKind.charge),
      4: const ContextTrigger(taskId: 4, kind: ContextKind.charge),
    };
    test('chỉ việc còn mở, không đang hoãn, đúng sự kiện', () {
      expect(dueForEvent(tasks, triggers, 'charge', now).map((e) => e.$1.id), [1]);
      expect(dueForEvent(tasks, triggers, 'bt:AA:BB:CC:DD:EE:FF', now).map((e) => e.$1.id), [2]);
      expect(dueForEvent(tasks, triggers, 'bt:11:22:33:44:55:66', now), isEmpty);
    });
    test('không nhắc lại trong 3 giờ', () {
      final fired = {
        1: ContextTrigger(taskId: 1, kind: ContextKind.charge, lastFired: now.subtract(const Duration(hours: 1))),
      };
      expect(dueForEvent(tasks, fired, 'charge', now), isEmpty);
      expect(dueForEvent(tasks, fired, 'charge', now.add(const Duration(hours: 2, minutes: 1))), hasLength(1));
    });
    test('danh sách theo dõi cho Android bỏ việc đã xong', () {
      final w = watchSpec(tasks, triggers);
      expect(w.charge, isTrue);
      expect(w.bluetooth, ['AA:BB:CC:DD:EE:FF']);
      expect(watchSpec(tasks, {3: triggers[3]!}).charge, isFalse);
    });
    test('file sao lưu: địa chỉ Bluetooth lạ bị từ chối', () {
      expect(
          () => validateContexts({
                'task_contexts': [
                  {'task_id': 1, 'kind': 'bluetooth', 'device': 'xe của tôi'}
                ]
              }, {1}),
          throwsA(isA<BackupFormatException>()));
      validateContexts({
        'task_contexts': [
          {'task_id': 1, 'kind': 'charge', 'device': ''}
        ]
      }, {1});
    });
  });

  group('Giao diện đính kèm', () {
    testWidgets('màn sửa việc có mục Đính kèm, việc mới giữ tệp nháp', (tester) async {
      final s = sampleState();
      await pumpApp(tester, const TaskEditor(task: null), state: s, size: const Size(320, 640), textScale: 2);
      await tester.scrollUntilVisible(find.textContaining('Thêm chi tiết'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.textContaining('Thêm chi tiết').first);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Ghi âm'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Đính kèm'), findsOneWidget);
      expect(find.text('Tệp'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('bản nháp hiện tên, dung lượng và nút bỏ', (tester) async {
      var drafts = [
        const AttachmentDraft(bytes: [1, 2, 3], name: 'hop dong.pdf', kind: AttachKind.file),
        const AttachmentDraft(path: '/x/att_1_a.m4a', name: 'Ghi âm 09:00', kind: AttachKind.audio, durationMs: 7000),
      ];
      await pumpApp(
        tester,
        Scaffold(
          body: StatefulBuilder(
            builder: (ctx, set) => ListView(children: [
              AttachmentsSection(taskId: null, drafts: drafts, onDrafts: (d) => set(() => drafts = d)),
            ]),
          ),
        ),
        size: const Size(320, 640),
        textScale: 2,
      );
      expect(find.text('Đính kèm (2)'), findsOneWidget);
      expect(find.textContaining('0:07'), findsOneWidget);
      await tester.tap(find.byTooltip('Bỏ "hop dong.pdf"'));
      await tester.pumpAndSettle();
      expect(find.text('Đính kèm (1)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
