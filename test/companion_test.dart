import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/companion_db.dart';
import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/data/planner_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Kiểm thử Góc đồng hành với SQLite thật: phần thưởng, chống trùng, mua đồ,
/// thú cưng, nâng cấp và sao lưu.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 8, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('companion_test');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  Future<void> mode(String m) => db.setSetting('companion_mode', m);
  Future<int> balance() async => (await db.getCompanion(now)).balance;
  Future<Task> addTask(String title) => db.insertTask(Task(title: title, createdAt: now));
  Future<int> txCount() async => (await (await db.db).query('reward_tx')).length;

  group('Thưởng khi hoàn thành việc', () {
    test('Chỉ thưởng một lần; bỏ xong rồi xong lại không thưởng thêm', () async {
      await mode('both');
      final t = await addTask('Nộp bài');
      final r1 = await db.completeTask(t.id!, now);
      expect(r1.reward.seeds, RewardRules.taskSeeds);
      expect(await balance(), 1);
      await db.reopenTask(t.id!);
      final r2 = await db.completeTask(t.id!, now);
      expect(r2.reward.any, isFalse);
      expect(r2.reward.duplicate, isTrue);
      expect(await balance(), 1);
      expect(await txCount(), 1);
    });

    test('Bấm nhanh nhiều lần cùng lúc chỉ thưởng một lần', () async {
      await mode('garden');
      final t = await addTask('Gọi mẹ');
      await Future.wait([for (var i = 0; i < 5; i++) db.completeTask(t.id!, now)]);
      expect(await balance(), 1);
      expect(await txCount(), 1);
    });

    test('Bỏ qua lần này không được thưởng', () async {
      await mode('garden');
      final t = await addTask('Tập thể dục');
      final r = await db.completeTask(t.id!, now, skip: true);
      expect(r.reward.any, isFalse);
      expect(await balance(), 0);
    });

    test('Mỗi lần lặp là một nguồn riêng', () async {
      await mode('garden');
      final due = DateTime(2026, 12, 8, 9);
      final t = await db.insertTask(Task(
          title: 'Uống thuốc', dueAt: due, rule: const RepeatRule(kind: Repeat.daily), repeatAnchor: due, createdAt: now));
      final r = await db.completeTask(t.id!, now);
      await db.completeTask(r.created!.id!, now);
      expect(await balance(), 2);
    });

    test('Giới hạn ngày: việc vẫn xong, Hạt nắng dừng ở mức giới hạn', () async {
      await mode('garden');
      for (var i = 0; i < RewardRules.taskDailyCap + 3; i++) {
        final t = await addTask('Việc $i');
        final r = await db.completeTask(t.id!, now);
        expect(r.task!.done, isTrue);
      }
      expect(await balance(), RewardRules.taskDailyCap);
      // Hôm sau lại được thưởng.
      final t = await addTask('Ngày mới');
      await db.completeTask(t.id!, now.add(const Duration(days: 1)));
      expect(await balance(), RewardRules.taskDailyCap + 1);
    });

    test('Tắt trò chơi hoá: việc vẫn xong bình thường, không ghi giao dịch', () async {
      await mode('garden');
      await db.setSetting('companion_corner', '0');
      final t = await addTask('Học bài');
      final r = await db.completeTask(t.id!, now);
      expect(r.task!.done, isTrue);
      expect(await txCount(), 0);
    });

    test('Chưa chọn chế độ (người dùng mới): chưa cấp thưởng', () async {
      final t = await addTask('Học bài');
      await db.completeTask(t.id!, now);
      expect(await balance(), 0);
    });

    test('Lỗi giữa giao dịch: việc không bị đánh dấu xong, không có tiền dở dang', () async {
      await mode('garden');
      final t = await addTask('Việc');
      await (await db.db).execute('DROP TABLE reward_tx');
      await expectLater(db.completeTask(t.id!, now), throwsA(anything));
      expect((await db.getTask(t.id!))!.done, isFalse);
      expect((await (await db.db).query('wallet')).single['balance'], 0);
    });
  });

  group('Thói quen', () {
    test('Đạt mục tiêu, giảm rồi tăng lại trong ngày chỉ thưởng một lần', () async {
      await mode('garden');
      final h = await db.saveHabit(Habit(name: 'Uống nước', target: 3, createdAt: now));
      final day = dayKey(now);
      expect((await db.setHabitValue(h.id!, day, 2, now: now)).any, isFalse);
      expect((await db.setHabitValue(h.id!, day, 3, now: now)).seeds, RewardRules.habitSeeds);
      await db.setHabitValue(h.id!, day, 1, now: now);
      final again = await db.setHabitValue(h.id!, day, 4, now: now);
      expect(again.any, isFalse);
      expect(await balance(), RewardRules.habitSeeds);
    });

    test('Sửa ngày cũ không được thưởng hồi tố', () async {
      await mode('garden');
      final h = await db.saveHabit(Habit(name: 'Đọc sách', createdAt: now));
      final r = await db.setHabitValue(h.id!, dayKey(now.subtract(const Duration(days: 3))), 1, now: now);
      expect(r.any, isFalse);
      expect(await balance(), 0);
    });
  });

  group('Tập trung', () {
    FocusSession session({required int sec, bool isBreak = false, DateTime? start}) {
      final s = start ?? now;
      return FocusSession(
          startedAt: s, endedAt: s.add(Duration(seconds: sec)), plannedSec: 1500, actualSec: sec, isBreak: isBreak, completed: sec >= 1500);
    }

    test('Thưởng theo phút thực tế khi kết thúc sớm', () async {
      await mode('both');
      RewardGrant? g;
      await db.finishFocusSession(session(sec: 12 * 60 + 40), now: now, onReward: (x) => g = x);
      expect(g!.seeds, 2); // 12 phút → 2 lần 5 phút.
      expect(await balance(), 2);
    });

    test('Giờ nghỉ không được thưởng; dưới 5 phút không thưởng', () async {
      await mode('both');
      await db.finishFocusSession(session(sec: 900, isBreak: true), now: now);
      await db.finishFocusSession(session(sec: 200, start: now.add(const Duration(hours: 1))), now: now);
      expect(await balance(), 0);
    });

    test('Kết thúc cùng một phiên từ hai luồng chỉ thưởng một lần, cây không lớn hai lần', () async {
      await mode('both');
      final s = session(sec: 1500);
      await Future.wait([
        db.finishFocusSession(s, gardenKind: 'mam', now: now),
        db.finishFocusSession(s, gardenKind: 'mam', now: now),
      ]);
      expect(await balance(), 5);
      expect((await db.getGarden()).single.grownMin, 25);
      expect((await db.getFocusSessions()).length, 1);
    });

    test('Một phiên góp cho cả cây và mèo khi bật cả hai', () async {
      await mode('both');
      await db.adoptPet(name: 'Mochi', coat: 'cam', now: now);
      await db.finishFocusSession(session(sec: 1500), gardenKind: 'mam', now: now);
      final c = await db.getCompanion(now);
      expect(c.pet!.growth, 5);
      expect(c.balance, 5);
      expect((await db.getGarden()).single.grownMin, 25);
    });

    test('Chỉ trồng cây: mèo (nếu có) không lớn thêm, cây vẫn lớn', () async {
      await mode('both');
      await db.adoptPet(name: 'Mochi', coat: 'cam', now: now);
      await mode('garden');
      await db.finishFocusSession(session(sec: 1500), gardenKind: 'mam', now: now);
      final c = await db.getCompanion(now);
      expect(c.pet!.growth, 0);
      expect(c.balance, 5);
    });
  });

  group('Thú cưng', () {
    test('Nhận nuôi, đổi tên và màu lông không mất tiến độ, giữ sau khi mở lại', () async {
      await mode('pet');
      final p = await db.adoptPet(name: '  Bé   Mướp  ', coat: 'xam', now: now);
      expect(p.name, 'Bé Mướp');
      for (var i = 0; i < 3; i++) {
        final t = await addTask('Việc $i');
        await db.completeTask(t.id!, now);
      }
      await db.updatePetLook(p.id!, name: 'Ổi Đường Phèn', coat: 'tam');
      await db.close();
      final c = await db.getCompanion(now);
      expect(c.pet!.name, 'Ổi Đường Phèn');
      expect(c.pet!.coat, 'tam');
      expect(c.pet!.growth, 3);
      expect(c.milestones.map((m) => m.kind), contains('adopted'));
      expect(c.qty('treat_fish'), 3);
    });

    test('Tên rỗng hoặc quá dài bị từ chối', () {
      expect(cleanPetName('   '), isNull);
      expect(cleanPetName('a' * 21), isNull);
      expect(cleanPetName('Đậu Hũ Non Mềm Mại'), 'Đậu Hũ Non Mềm Mại');
    });

    test('Nhận nuôi hai lần không tạo bé thứ hai', () async {
      await db.adoptPet(name: 'A', coat: 'cam', now: now);
      await db.adoptPet(name: 'B', coat: 'kem', now: now);
      expect((await (await db.db).query('pets')).length, 1);
    });

    test('Ba giai đoạn, thanh tiến độ không vượt giới hạn, trưởng thành vẫn tiếp tục', () {
      Pet p(int g) => Pet(name: 'M', adoptedAt: now, growth: g);
      expect(p(0).stage, 0);
      expect(p(59).nextProgress.ratio, lessThan(1));
      expect(p(60).stage, 1);
      expect(p(60).nextProgress.have, 0);
      expect(p(200).stage, 2);
      expect(p(5000).nextProgress.ratio, 1.0);
      expect(p(5000).stageName, 'Mèo trưởng thành');
    });

    test('Lên giai đoạn ghi cột mốc', () async {
      await mode('pet');
      final p = await db.adoptPet(name: 'Mochi', coat: 'cam', now: now);
      await (await db.db).update('pets', {'growth': 58}, where: 'id = ?', whereArgs: [p.id]);
      final h = await db.saveHabit(Habit(name: 'Đi bộ', createdAt: now));
      final g = await db.setHabitValue(h.id!, dayKey(now), 1, now: now);
      expect(g.newStage, 1);
      final c = await db.getCompanion(now);
      expect(c.milestones.map((m) => m.kind), contains('stage1'));
    });

    test('Không mở app nhiều ngày: thú và cây giữ nguyên thành quả', () async {
      await mode('both');
      await db.adoptPet(name: 'Mochi', coat: 'cam', now: now);
      await db.finishFocusSession(
          FocusSession(startedAt: now, endedAt: now, plannedSec: 1500, actualSec: 1500, completed: true),
          gardenKind: 'mam',
          now: now);
      final later = now.add(const Duration(days: 40));
      final state = AppState()..clock = () => later;
      await state.load();
      expect(state.pet!.growth, 5);
      expect(state.garden.single.grownMin, 25);
      expect(state.companion.balance, 5);
    });
  });

  group('Mua và dùng vật phẩm', () {
    Future<void> give(int n) async => (await db.db).update('wallet', {'balance': n});

    test('Không đủ Hạt nắng: không mua, số dư không âm', () async {
      await give(5);
      expect(await db.buyItem('acc_bow', now), ShopResult.notEnough);
      expect(await balance(), 5);
    });

    test('Mua đồng thời nhiều lần chỉ trừ một lần, không mua lại đồ đã có', () async {
      await give(100);
      final rs = await Future.wait([for (var i = 0; i < 4; i++) db.buyItem('acc_bow', now)]);
      expect(rs.where((r) => r == ShopResult.ok).length, 1);
      expect(await balance(), 85);
      expect(await db.buyItem('acc_bow', now), ShopResult.alreadyOwned);
      expect(await db.buyItem('toy_yarn', now), ShopResult.alreadyOwned); // Đồ có sẵn.
    });

    test('Đồ khoá theo giai đoạn', () async {
      await give(100);
      await db.adoptPet(name: 'M', coat: 'cam', now: now);
      expect(await db.buyItem('acc_crown', now), ShopResult.locked);
      expect(await balance(), 100);
    });

    test('Món thưởng: lưu số lượng, chỉ trừ khi còn, không âm', () async {
      await give(10);
      await db.buyItem('treat_milk', now);
      await db.buyItem('treat_milk', now);
      expect(await db.useTreat('treat_milk'), ShopResult.ok);
      expect(await db.useTreat('treat_milk'), ShopResult.ok);
      expect(await db.useTreat('treat_milk'), ShopResult.noneLeft);
      expect((await db.getCompanion(now)).qty('treat_milk'), 0);
      expect(await balance(), 2);
    });

    test('Trang bị và tháo được lưu; không trang bị đồ chưa có', () async {
      await give(50);
      final p = await db.adoptPet(name: 'M', coat: 'cam', now: now);
      expect(await db.equip(p.id!, ItemCategory.accessory, 'acc_bell'), ShopResult.notOwned);
      await db.buyItem('acc_bell', now);
      expect(await db.equip(p.id!, ItemCategory.accessory, 'acc_bell'), ShopResult.ok);
      await db.close();
      expect((await db.getCompanion(now)).pet!.accessory, 'acc_bell');
      await db.equip(p.id!, ItemCategory.accessory, '');
      expect((await db.getCompanion(now)).pet!.accessory, '');
      await db.equip(p.id!, ItemCategory.room, '');
      expect((await db.getCompanion(now)).pet!.room, 'room_cream');
    });
  });

  group('Nâng cấp và sao lưu', () {
    test('Nâng cấp từ bản 6: giữ vườn, không thưởng hồi tố, giữ lựa chọn vườn', () async {
      // Tạo CSDL bản 7 rồi đưa về dạng bản 6 (bỏ bảng mới, đặt lại phiên bản).
      final d = await db.db;
      await d.insert('garden', {'kind': 'hoa', 'grown_min': 125, 'goal_min': 125, 'planted_at': 1, 'completed_at': 2});
      await d.insert('garden', {'kind': 'mam', 'grown_min': 40, 'goal_min': 125, 'planted_at': 3});
      await d.insert('tasks', {'title': 'Việc cũ đã xong', 'done': 1, 'completed_at': 5, 'created_at': 1});
      for (final t in AppDatabase.companionTables) {
        await d.execute('DROP TABLE $t');
      }
      await d.setVersion(6);
      await db.close();

      final state = AppState()..clock = () => now;
      await state.load();
      expect(state.garden.length, 2);
      expect(state.companionMode, 'garden');
      expect(state.showGarden, isTrue);
      expect(state.companion.balance, 0);
      expect(await txCount(), 0);
      expect(await (await db.db).getVersion(), AppDatabase.version);
    });

    test('Người dùng cũ đã tắt vườn: giữ tắt, không bắt chọn lại', () async {
      await db.setSetting('onboarded', '1');
      await db.setSetting('garden', '0');
      final state = AppState()..clock = () => now;
      await state.load();
      expect(state.companionMode, 'later');
      expect(state.showGarden, isFalse);
      expect(state.companionChosen, isTrue);
    });

    test('Sao lưu / khôi phục giữ đúng tiền, thú, vật phẩm, vườn; khôi phục không nhân đôi', () async {
      await mode('both');
      final p = await db.adoptPet(name: 'Mochi', coat: 'kem', now: now);
      await (await db.db).update('wallet', {'balance': 40});
      await db.buyItem('acc_bow', now);
      await db.equip(p.id!, ItemCategory.accessory, 'acc_bow');
      await db.finishFocusSession(
          FocusSession(startedAt: now, endedAt: now, plannedSec: 1500, actualSec: 1500, completed: true),
          gardenKind: 'mam',
          now: now);
      final data = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;
      final summary = validateBackup(data, currentVersion: AppDatabase.version);
      expect(summary.hasCompanion, isTrue);
      expect(summary.balance, 30);

      // Sau sao lưu: tiêu thêm rồi khôi phục.
      await db.buyItem('toy_mouse', now);
      await db.importAll(data);
      await db.importAll(data); // Khôi phục hai lần vẫn vậy.
      final c = await db.getCompanion(now);
      expect(c.balance, 30);
      expect(c.pet!.name, 'Mochi');
      expect(c.pet!.accessory, 'acc_bow');
      expect(c.pet!.growth, 5);
      expect(c.owns(itemById('toy_mouse')!), isFalse);
      expect((await db.getGarden()).single.grownMin, 25);
      // Phiên đã thưởng không được thưởng lại sau khôi phục.
      await db.finishFocusSession(
          FocusSession(startedAt: now, endedAt: now, plannedSec: 1500, actualSec: 1500, completed: true),
          gardenKind: 'mam',
          now: now);
      expect((await db.getCompanion(now)).balance, 30);
    });

    test('File cũ chưa có dữ liệu thú: nhập được và giữ thú / Hạt nắng hiện có', () async {
      await mode('pet');
      await db.adoptPet(name: 'Mochi', coat: 'cam', now: now);
      await (await db.db).update('wallet', {'balance': 12});
      final data = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;
      for (final t in AppDatabase.companionTables) {
        data.remove(t);
      }
      data['version'] = 6;
      expect(validateBackup(data, currentVersion: AppDatabase.version).hasCompanion, isFalse);
      await db.importAll(data);
      final c = await db.getCompanion(now);
      expect(c.pet!.name, 'Mochi');
      expect(c.balance, 12);
    });

    Map<String, dynamic> base() => {
          'app': backupAppId,
          'version': 7,
          'tasks': [],
          'notes': [],
          'pets': [
            {'id': 1, 'species': 'cat', 'name': 'Mochi', 'coat': 'cam', 'adopted_at': 1, 'growth': 10, 'accessory': ''},
          ],
          'pet_milestones': [
            {'pet_id': 1, 'kind': 'adopted', 'at': 1},
          ],
          'wallet': [
            {'id': 1, 'balance': 10, 'earned': 10},
          ],
          'owned_items': [
            {'item_id': 'acc_bow', 'qty': 1, 'acquired_at': 1},
          ],
          'reward_tx': [
            {'source': 'task', 'source_key': '1', 'day': 20261208, 'amount': 1, 'granted_at': 1, 'rules_version': 1},
          ],
        };

    test('Từ chối dữ liệu đồng hành không hợp lệ trước khi thay dữ liệu', () {
      expect(validateBackup(base(), currentVersion: 7).pets, 1);
      void rejects(void Function(Map<String, dynamic>) change) {
        final d = base();
        change(d);
        expect(() => validateBackup(d, currentVersion: 7), throwsA(isA<BackupFormatException>()));
      }

      rejects((d) => (d['wallet'] as List).first['balance'] = -5);
      rejects((d) => (d['owned_items'] as List).first['item_id'] = 'acc_khong_co');
      rejects((d) => (d['owned_items'] as List).first['qty'] = 2);
      rejects((d) => (d['pets'] as List).first['accessory'] = 'toy_yarn');
      rejects((d) => (d['pets'] as List).first['name'] = '   ');
      rejects((d) => (d['pets'] as List).first['growth'] = -1);
      rejects((d) => (d['pet_milestones'] as List).first['pet_id'] = 9);
      rejects((d) {
        final l = d['reward_tx'] as List;
        l.add(Map<String, Object>.from(l.first as Map));
      });
      rejects((d) => d.remove('wallet'));
    });

    test('Khôi phục file lỗi không đổi dữ liệu hiện tại', () async {
      await (await db.db).update('wallet', {'balance': 7});
      final bad = base();
      (bad['wallet'] as List).first['balance'] = -1;
      await expectLater(db.importAll(bad), throwsA(isA<BackupFormatException>()));
      expect(await balance(), 7);
    });
  });

  test('Đổi giờ máy lùi lại không cấp lại thưởng cho cùng một nguồn', () async {
    await mode('garden');
    final t = await addTask('Việc');
    await db.completeTask(t.id!, now);
    await db.reopenTask(t.id!);
    await db.completeTask(t.id!, now.subtract(const Duration(days: 2)));
    expect(await balance(), 1);
  });

  test('Quy tắc tính tập trung theo phút thực tế', () {
    expect(RewardRules.focusSeeds(299), 0);
    expect(RewardRules.focusSeeds(300), 1);
    expect(RewardRules.focusSeeds(25 * 60), 5);
    expect(plantGoalMinutes, 125);
  });
}
