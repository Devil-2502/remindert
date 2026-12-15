import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 5.3 tốc độ: sau mỗi thao tác chỉ đọc lại phần dữ liệu đã đổi; chỉ mục DB;
/// tra việc theo mã nhanh; người chỉ dùng thói quen không bị hỏi lại hướng dẫn.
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
  final now = DateTime(2026, 12, 9, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v53_perf');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> seed({int open = 1000, int done = 2000, int notes = 300}) async {
    final d = await db.db;
    final batch = d.batch();
    for (var i = 0; i < open + done; i++) {
      final isDone = i >= open;
      final due = now.add(Duration(hours: isDone ? -(i % 700) * 24 : i % 500));
      batch.insert('tasks', {
        ...Task(title: 'Việc $i', dueAt: due, createdAt: now, done: isDone, completedAt: isDone ? due : null).toMap(),
      }..remove('id'));
    }
    for (var i = 0; i < notes; i++) {
      batch.insert('notes', {...Note(title: 'Ghi chú $i', content: 'Nội dung ' * 40, updatedAt: now).toMap()}..remove('id'));
    }
    await batch.commit(noResult: true);
  }

  test('có chỉ mục cho danh sách việc và thống kê', () async {
    final d = await db.db;
    final names = [for (final r in await d.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index'")) r['name']];
    expect(names, containsAll(['idx_tasks_state', 'idx_tasks_completed', 'idx_focus_started']));
  });

  test('đọc lại phần việc: thấy việc mới, không đọc lại ghi chú, nhanh hơn đọc toàn bộ', () async {
    await seed();
    final s = AppState()..clock = (() => now);
    await s.load();
    expect(s.tasks.length, 3000);
    expect(s.notes.length, 300);

    await db.insertTask(Task(title: 'Việc mới', createdAt: now));
    await db.insertNote(Note(title: 'Ghi chú mới', content: '', updatedAt: now));
    var notified = 0;
    s.addListener(() => notified++);
    await s.reloadTasks();
    expect(s.tasks.any((t) => t.title == 'Việc mới'), isTrue);
    expect(s.notes.length, 300, reason: 'phần ghi chú không đọc lại');
    expect(notified, 1);
    await s.reloadNotes();
    expect(s.notes.length, 301);

    // So thời gian (lấy giá trị nhỏ nhất của vài lần để ổn định).
    Future<int> best(Future<void> Function() f) async {
      var m = 1 << 30;
      for (var i = 0; i < 5; i++) {
        final w = Stopwatch()..start();
        await f();
        if (w.elapsedMicroseconds < m) m = w.elapsedMicroseconds;
      }
      return m;
    }

    final full = await best(s.load);
    final part = await best(s.reloadTasks);
    // ignore: avoid_print
    print('3000 việc + 300 ghi chú: load() ${full ~/ 1000} ms, reloadTasks() ${part ~/ 1000} ms');
    expect(part, lessThan(full));
  });

  test('tra việc theo mã đúng sau khi danh sách đổi', () async {
    await seed(open: 50, done: 0, notes: 0);
    final s = AppState()..clock = (() => now);
    await s.load();
    final t = s.tasks[10];
    expect(s.taskById(t.id!), same(t));
    expect(s.taskById(999999), isNull);
    s.tasks = [t.copyWith(title: 'Đã đổi')];
    expect(s.taskById(t.id!)!.title, 'Đã đổi');
    expect(s.taskById(s.tasks.first.id! + 1), isNull);
  });

  test('chỉ dùng thói quen (chưa có việc, ghi chú): không hiện lại màn chào mừng', () async {
    await db.saveHabit(Habit(name: 'Uống nước', target: 8, createdAt: now));
    final s = AppState()..clock = (() => now);
    await s.load();
    expect(s.tasks, isEmpty);
    expect(s.onboarded, isTrue);
  });

  test('máy mới hoàn toàn vẫn hiện màn chào mừng', () async {
    final s = AppState()..clock = (() => now);
    await s.load();
    expect(s.onboarded, isFalse);
  });
}
