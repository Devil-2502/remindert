import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/background.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/suggest_times.dart';
import 'package:app_remind/screens/reminder_behavior.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// GĐ5 (5.1): giờ yên tĩnh, nhắc lại đến khi xác nhận, gợi ý giờ, tích Xong từ widget.
void main() {
  group('Giờ yên tĩnh', () {
    const q = QuietHours(on: true, from: 22 * 60, to: 7 * 60);
    test('Khoảng qua nửa đêm: 22:00–07:00', () {
      expect(q.contains(DateTime(2026, 12, 9, 21, 59)), isFalse);
      expect(q.contains(DateTime(2026, 12, 9, 22)), isTrue);
      expect(q.contains(DateTime(2026, 12, 10, 3)), isTrue);
      expect(q.contains(DateTime(2026, 12, 10, 7)), isFalse);
    });
    test('Dời tới cuối giờ yên tĩnh, đúng ngày', () {
      expect(q.defer(DateTime(2026, 12, 9, 23, 15)), DateTime(2026, 12, 10, 7));
      expect(q.defer(DateTime(2026, 12, 10, 5)), DateTime(2026, 12, 10, 7));
      expect(q.defer(DateTime(2026, 12, 10, 9)), DateTime(2026, 12, 10, 9));
    });
    test('Tắt hoặc từ = đến thì không chặn gì', () {
      expect(QuietHours.off.contains(DateTime(2026, 12, 9, 23)), isFalse);
      expect(const QuietHours(on: true, from: 600, to: 600).contains(DateTime(2026, 12, 9, 10)), isFalse);
    });
    test('Khoảng trong ngày: 12:00–13:30', () {
      const noon = QuietHours(on: true, from: 12 * 60, to: 13 * 60 + 30);
      expect(noon.contains(DateTime(2026, 12, 9, 13, 29)), isTrue);
      expect(noon.defer(DateTime(2026, 12, 9, 12, 10)), DateTime(2026, 12, 9, 13, 30));
    });
  });

  group('Nhắc lại đến khi xác nhận', () {
    final first = DateTime(2026, 12, 9, 9);
    test('Mỗi 10 phút, 3 lần', () {
      expect(nagTimes(first, 10, 3, QuietHours.off), [
        DateTime(2026, 12, 9, 9, 10),
        DateTime(2026, 12, 9, 9, 20),
        DateTime(2026, 12, 9, 9, 30),
      ]);
    });
    test('Tắt thì không có lần nào; số lần bị giới hạn', () {
      expect(nagTimes(first, 0, 3, QuietHours.off), isEmpty);
      expect(nagTimes(first, 5, 99, QuietHours.off).length, maxNagCount);
    });
    test('Bỏ các lần rơi vào giờ yên tĩnh', () {
      final late = DateTime(2026, 12, 9, 21, 45);
      const q = QuietHours(on: true, from: 22 * 60, to: 7 * 60);
      expect(nagTimes(late, 10, 3, q), [DateTime(2026, 12, 9, 21, 55)]);
    });
    test('Mã thông báo nhắc lại không trùng giữa các việc', () {
      final ids = {for (var id = 1; id < 50; id++) for (var k = 1; k <= maxNagCount; k++) nagNotificationId(id, k)};
      expect(ids.length, 49 * maxNagCount);
    });
  });

  group('Gợi ý giờ nhắc trên máy', () {
    final now = DateTime(2026, 12, 9, 8);
    Task at(int h, int m, {int ago = 1}) =>
        Task(title: 'x', dueAt: DateTime(2026, 12, 9, h, m), createdAt: now.subtract(Duration(days: ago)));
    test('Giờ bạn hay chọn (làm tròn 15 phút), nhiều nhất trước', () {
      final tasks = [
        for (var i = 0; i < 4; i++) at(6, 28),
        for (var i = 0; i < 3; i++) at(17, 45),
        at(11, 0), at(11, 0),
      ];
      expect(suggestReminderMinutes(tasks, now), [6 * 60 + 30, 17 * 60 + 45]);
    });
    test('Bỏ việc cũ, giờ trùng chip mặc định và việc cả ngày', () {
      final tasks = [
        for (var i = 0; i < 5; i++) at(8, 0),
        for (var i = 0; i < 5; i++) at(0, 0),
        for (var i = 0; i < 5; i++) at(15, 0, ago: 90),
      ];
      expect(suggestReminderMinutes(tasks, now), isEmpty);
    });
    test('Lần kế tiếp của một giờ', () {
      expect(nextAtMinute(now, 9 * 60), DateTime(2026, 12, 9, 9));
      expect(nextAtMinute(now, 8 * 60 + 5), DateTime(2026, 12, 10, 8, 5));
    });
  });

  group('Tích Xong từ widget khi app tắt', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    late Directory dir;
    final db = AppDatabase.instance;
    setUp(() async {
      await db.close();
      dir = await Directory.systemTemp.createTemp('widget_done');
      AppDatabase.pathOverride = '${dir.path}/test.db';
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    test('Xong một lần; bấm lại (đã xong) thì bỏ qua; Hoàn tác mở lại', () async {
      final t = await db.insertTask(Task(title: 'Uống thuốc', dueAt: DateTime.now().add(const Duration(hours: 1)), createdAt: DateTime.now()));
      final s = AppState();
      await s.load();
      expect(await completeFromWidget(s, t.id!), isTrue);
      expect(s.taskById(t.id!)!.done, isTrue);
      expect(await completeFromWidget(s, t.id!), isFalse);
      // App mở lại sau đó: đọc đúng trạng thái từ cơ sở dữ liệu.
      final again = AppState();
      await again.load();
      expect(again.taskById(t.id!)!.done, isTrue);
      expect(await reopenFromWidget(again, t.id!), isTrue);
      expect(again.taskById(t.id!)!.done, isFalse);
    });

    test('Việc lặp: tích từ widget tạo đúng một lần kế tiếp', () async {
      final t = await db.insertTask(Task(
        title: 'Tưới cây',
        dueAt: DateTime.now().add(const Duration(hours: 1)),
        rule: const RepeatRule(kind: Repeat.daily),
        createdAt: DateTime.now(),
      ));
      final s = AppState();
      await s.load();
      await Future.wait([completeFromWidget(s, t.id!), completeFromWidget(s, t.id!)]);
      expect(s.tasks.length, 2);
      expect(s.tasks.where((x) => !x.done).length, 1);
    });

    test('Việc đã xoá (vào thùng rác) thì không tích', () async {
      final t = await db.insertTask(Task(title: 'Cũ', createdAt: DateTime.now(), deletedAt: DateTime.now()));
      final s = AppState();
      await s.load();
      expect(await completeFromWidget(s, t.id!), isFalse);
      expect(await completeFromWidget(s, 99999), isFalse);
    });
  });

  testWidgets('Mục "Cách nhắc": chọn 10 phút thì hiện số lần và giải thích', (t) async {
    final s = sampleState();
    await pumpApp(t, const Scaffold(body: SingleChildScrollView(child: ReminderBehaviorSection())), state: s);
    expect(find.text('Đang tắt: mỗi lời nhắc báo một lần.'), findsOneWidget);
    expect(find.text('3 lần'), findsNothing);
    await t.tap(find.text('10 phút'));
    await t.pumpAndSettle();
    expect(s.nagEvery, 10);
    expect(find.text('3 lần'), findsOneWidget);
    expect(find.textContaining('Mỗi 10 phút'), findsOneWidget);
    await t.tap(find.text('Giờ yên tĩnh'));
    await t.pumpAndSettle();
    expect(s.quietHours.on, isTrue);
    expect(find.textContaining('22:00'), findsWidgets);
  });
}
