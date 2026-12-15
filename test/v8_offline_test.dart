import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/global_search.dart';
import 'package:app_remind/data/lock.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/quick_parse.dart';
import 'package:app_remind/data/v8_db.dart';
import 'package:app_remind/ui/note_format.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// GĐ4: khoá app, ghi chú bí mật, checklist, tìm kiếm, kế hoạch mẫu, giọng nói.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 8, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v8_off');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  group('Khoá app và mã hoá', () {
    test('mã hoá rồi giải mã đúng; khoá khác thì không mở được', () async {
      final k1 = VaultCrypto.randomBytes(32), k2 = VaultCrypto.randomBytes(32);
      final s = await VaultCrypto.encryptText(k1, 'Mật khẩu wifi: abc');
      expect(s.contains('wifi'), isFalse);
      expect(await VaultCrypto.decryptText(k1, s), 'Mật khẩu wifi: abc');
      await expectLater(VaultCrypto.decryptText(k2, s), throwsA(anything));
    });

    test('PIN đúng mở được; sai 5 lần phải chờ, PIN đúng cũng không mở trong lúc chờ', () async {
      final lock = LockController(iterations: 1000);
      await lock.load();
      await lock.setPin('1234');
      lock.lockNow();
      expect(lock.unlocked, isFalse);
      for (var i = 0; i < 5; i++) {
        expect(await lock.unlockWithPin('9999'), isFalse);
      }
      expect(lock.waitLeft, isNotNull);
      expect(await lock.unlockWithPin('1234'), isFalse);
      expect(lock.unlocked, isFalse);
      // Hết thời gian chờ: PIN đúng mở được, đếm sai về 0.
      lock.clock = () => DateTime.now().add(const Duration(minutes: 31));
      expect(await lock.unlockWithPin('1234'), isTrue);
      expect(lock.fails, 0);
    });

    test('đổi PIN giữ khoá dữ liệu, ghi chú cũ vẫn đọc được', () async {
      final lock = LockController(iterations: 1000);
      await lock.load();
      await lock.setPin('1234');
      final c = await lock.encrypt('bí mật');
      await lock.setPin('567890');
      lock.lockNow();
      expect(await lock.unlockWithPin('1234'), isFalse);
      expect(await lock.unlockWithPin('567890'), isTrue);
      expect(await lock.decrypt(c), 'bí mật');
    });

    test('PIN chỉ 4–6 chữ số', () {
      expect(isValidPin('123'), isFalse);
      expect(isValidPin('1234'), isTrue);
      expect(isValidPin('123456'), isTrue);
      expect(isValidPin('1234567'), isFalse);
      expect(isValidPin('12a4'), isFalse);
    });

    test('ghi chú bí mật: DB không có chữ rõ, sao lưu và khôi phục vẫn mở được bằng PIN cũ', () async {
      final state = AppState()..clock = () => now;
      state.lock = LockController(iterations: 1000);
      await state.load();
      await state.lock.setPin('2468');
      final saved = await state.saveNote(Note(title: 'Tài khoản', content: 'pass 123', secret: true, updatedAt: now));
      final row = (await (await db.db).query('notes', where: 'id = ?', whereArgs: [saved.id])).single;
      expect(row['title'], '');
      expect(row['content'], '');
      expect((row['cipher'] as String).contains('pass'), isFalse);

      final backup = jsonDecode(jsonEncode(await state.exportData())) as Map<String, dynamic>;
      expect(jsonEncode(backup).contains('pass 123'), isFalse);
      await (await db.db).delete('notes');
      await state.restore(backup);
      expect(state.lock.unlocked, isFalse);
      expect(await state.lock.unlockWithPin('2468'), isTrue);
      final n = state.notes.single;
      expect((await state.openSecret(n)).content, 'pass 123');
    });

    test('quên PIN: xoá ghi chú bí mật, giữ ghi chú thường', () async {
      final state = AppState()..clock = () => now;
      state.lock = LockController(iterations: 1000);
      await state.load();
      await state.lock.setPin('1111');
      await state.saveNote(Note(title: 'Bí mật', secret: true, updatedAt: now));
      await state.saveNote(Note(title: 'Thường', updatedAt: now));
      expect(await state.lock.resetForgotPin(), 1);
      await state.load();
      expect(state.notes.map((n) => n.title), ['Thường']);
      expect(state.lock.hasPin, isFalse);
    });
  });

  group('Checklist kéo thả', () {
    test('đổi thứ tự mục, dòng thường giữ chỗ', () {
      const c = 'Đi chợ\n- [ ] rau\n- [x] thịt\nghi chú\n- [ ] cá';
      expect(todoLineIndexes(c), [1, 2, 4]);
      expect(reorderTodos(c, [2, 0, 1]), 'Đi chợ\n- [ ] cá\n- [ ] rau\nghi chú\n- [x] thịt');
      expect(reorderTodos(c, [0, 0, 1]), c); // Thứ tự sai thì giữ nguyên.
    });
  });

  group('Tìm kiếm toàn app', () {
    final tasks = [
      Task(id: 1, title: 'Họp nhóm', tag: 'Công việc', dueAt: DateTime(2026, 12, 8, 15), createdAt: now),
      Task(id: 2, title: 'Nộp báo cáo họp', done: true, completedAt: DateTime(2026, 12, 1), dueAt: DateTime(2026, 12, 1), createdAt: now),
      Task(id: 3, title: 'Họp cũ đã xoá', deletedAt: now, createdAt: now),
    ];
    final notes = [
      Note(id: 1, title: 'Biên bản họp', updatedAt: now),
      Note(id: 2, title: '', content: '', secret: true, cipher: 'x', updatedAt: now),
    ];

    SearchResults run(String q, [SearchFilter f = const SearchFilter()]) =>
        globalSearch(query: q, filter: f, now: now, tasks: tasks, notes: notes, habits: const [], lists: const []);

    test('không dấu, bỏ thùng rác và ghi chú bí mật', () {
      final r = run('hop');
      expect(r.tasks.map((t) => t.id), [1, 2]);
      expect(r.notes.map((n) => n.id), [1]);
    });
    test('lọc loại, nhãn, trạng thái, ngày', () {
      expect(run('hop', const SearchFilter(kinds: {SearchKind.note})).tasks, isEmpty);
      expect(run('hop', const SearchFilter(tag: 'Công việc')).tasks.map((t) => t.id), [1]);
      expect(run('hop', const SearchFilter(status: SearchStatus.done)).tasks.map((t) => t.id), [2]);
      expect(run('hop', const SearchFilter(status: SearchStatus.done)).notes, isEmpty);
      expect(run('hop', const SearchFilter(range: SearchRange.today)).tasks.map((t) => t.id), [1]);
      expect(run('hop', const SearchFilter(range: SearchRange.week)).tasks.map((t) => t.id), [1]);
      expect(run('hop', const SearchFilter(range: SearchRange.month)).tasks.map((t) => t.id), [1, 2]);
    });
    test('lưu 5 lần tìm gần nhất, không trùng', () async {
      final state = AppState()..clock = () => now;
      await state.load();
      for (final q in ['a1', 'b2', 'c3', 'd4', 'e5', 'f6', 'C3']) {
        await state.addRecentSearch(q);
      }
      expect(state.recentSearches, ['C3', 'f6', 'e5', 'd4', 'b2']);
      final again = AppState()..clock = () => now;
      await again.load();
      expect(again.recentSearches, state.recentSearches);
    });
  });

  group('Kế hoạch mẫu', () {
    test('đủ 5 mẫu có sẵn', () {
      expect(builtInPlans.map((p) => p.name), ['Buổi sáng', 'Ôn thi', 'Dọn nhà', 'Du lịch', 'Đi chợ']);
    });
    test('đổi mục thành việc: giờ, thời lượng, ngày lệch; mục trống bị bỏ', () {
      final ts = planToTasks(const [
        PlanItem('Ôn bài', dayOffset: 1, minute: 19 * 60, durationMin: 50),
        PlanItem('Mua bút'),
        PlanItem('  '),
      ], DateTime(2026, 12, 8, 14), now);
      expect(ts.length, 2);
      expect(ts[0].startAt, DateTime(2026, 12, 9, 19));
      expect(ts[0].dueAt, DateTime(2026, 12, 9, 19, 50));
      expect(ts[1].dueAt, isNull);
      expect(ts[1].durationMin, 0);
    });
    test('tạo nhiều việc một lần và lưu mẫu riêng', () async {
      final state = AppState()..clock = () => now;
      await state.load();
      final r = await state.createPlanTasks(planToTasks(builtInPlans[0].items, now, now));
      expect(r.changed, 4);
      expect(state.tasks.length, 4);
      await state.savePlanTemplate('Sáng của tôi', builtInPlans[0].items.take(2).toList());
      expect(state.planTemplates.single.name, 'Sáng của tôi');
      expect(state.planTemplates.single.items.map((i) => i.title), ['Uống một cốc nước', 'Vươn vai, tập nhẹ']);
    });
  });

  group('Nói để thêm việc', () {
    test('"mai 8 giờ họp nhóm" thành "Họp nhóm", 8:00 ngày mai', () {
      final p = parseQuickAdd('mai 8 giờ họp nhóm', now);
      expect(capitalizeFirst(p.title), 'Họp nhóm');
      expect(p.due, DateTime(2026, 12, 9, 8));
    });
  });
}
