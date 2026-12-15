import 'dart:convert';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/backup_format.dart';
import 'package:app_remind/data/companion_db.dart';
import 'package:app_remind/data/companion_models.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/v8_db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Bản 8 (ReminderT 5.0): nâng cấp an toàn, gấu trúc, nuôi cả hai, sao lưu.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  final db = AppDatabase.instance;
  final now = DateTime(2026, 12, 8, 10);

  setUp(() async {
    await db.close();
    dir = await Directory.systemTemp.createTemp('v8_test');
    AppDatabase.pathOverride = '${dir.path}/test.db';
  });

  tearDown(() async {
    await db.close();
    await dir.delete(recursive: true);
  });

  /// Đưa CSDL vừa tạo về đúng dạng bản 7 (bỏ mọi bảng, cột, trigger của bản 8).
  Future<void> downgradeTo7() async {
    final d = await db.db;
    for (final t in syncedTables) {
      for (final k in ['ins', 'upd', 'del']) {
        await d.execute('DROP TRIGGER IF EXISTS trg_${t}_$k');
      }
      await d.execute('DROP INDEX IF EXISTS idx_${t}_uid');
    }
    for (final t in [...AppDatabase.v8Tables, 'tombstones']) {
      await d.execute('DROP TABLE IF EXISTS $t');
    }
    for (final t in syncedTables.where((t) => t != 'countdowns' && t != 'task_deps')) {
      await d.execute('ALTER TABLE $t DROP COLUMN uid');
      await d.execute('ALTER TABLE $t DROP COLUMN changed_at');
    }
    for (final c in ['alarm', 'dep_remind']) {
      await d.execute('ALTER TABLE tasks DROP COLUMN $c');
    }
    for (final c in ['secret', 'cipher']) {
      await d.execute('ALTER TABLE notes DROP COLUMN $c');
    }
    await d.setVersion(7);
  }

  test('Nâng cấp từ 4.0 (CSDL bản 7) giữ nguyên mèo, vườn, Hạt nắng, vật phẩm', () async {
    await db.setSetting('companion_mode', 'both');
    await downgradeTo7();
    final d = await db.db;
    await d.insert('pets', {'species': 'cat', 'name': 'Mochi', 'coat': 'kem', 'adopted_at': 1, 'growth': 77, 'accessory': 'acc_bow'});
    await d.update('wallet', {'balance': 42, 'earned': 99});
    await d.insert('owned_items', {'item_id': 'acc_bow', 'qty': 1, 'acquired_at': 1});
    await d.insert('garden', {'kind': 'hoa', 'grown_min': 125, 'goal_min': 125, 'planted_at': 1, 'completed_at': 2});
    await d.insert('tasks', {'title': 'Việc cũ', 'done': 0, 'created_at': 1});
    await d.insert('notes', {'title': 'Ghi chú cũ', 'content': 'abc', 'pinned': 1, 'updated_at': 1});
    await db.close();

    final state = AppState()..clock = () => now;
    await state.load();
    expect(await (await db.db).getVersion(), 8);
    expect(state.companion.pets.single.name, 'Mochi');
    expect(state.companion.pets.single.growth, 77);
    expect(state.companion.pets.single.accessory, 'acc_bow');
    expect(state.companion.balance, 42);
    expect(state.companion.owned['acc_bow'], 1);
    expect(state.garden.length, 1);
    expect(state.tasks.single.title, 'Việc cũ');
    expect(state.notes.single.content, 'abc');
    // Bản ghi cũ đã có mã toàn cục.
    final rows = await (await db.db).query('tasks', columns: ['uid', 'changed_at']);
    expect((rows.single['uid'] as String).length, 32);
    expect(rows.single['changed_at'] as int, greaterThan(0));
  });

  test('Bản ghi mới tự có mã toàn cục; xoá để lại dấu cho đồng bộ', () async {
    final t = await db.insertTask(Task(title: 'A', createdAt: now));
    final row = (await (await db.db).query('tasks', where: 'id = ?', whereArgs: [t.id])).single;
    expect((row['uid'] as String).length, 32);
    await db.deleteTask(t.id!);
    final tomb = await (await db.db).query('tombstones');
    expect(tomb.single['uid'], row['uid']);
  });

  group('Gấu trúc', () {
    test('Nuôi cả mèo và gấu trúc; điểm phát triển riêng, Hạt nắng chung', () async {
      await db.setSetting('companion_mode', 'pet');
      final state = AppState()..clock = () => now;
      await state.load();
      final cat = await state.adoptPet('Mochi', 'kem');
      final panda = await state.adoptPet('Tròn', 'p_mint', species: 'panda', makeMain: false);
      expect(state.companion.pets.length, 2);
      expect(state.pet!.id, cat.id); // Bé đầu tiên vẫn là nhân vật chính.
      expect(panda.room, 'room_bamboo');
      expect(panda.toy, 'toy_ball');
      // Không nhận nuôi trùng loài.
      final again = await db.adoptPet(name: 'Khác', coat: 'p_classic', species: 'panda', now: now);
      expect(again.id, panda.id);

      final t1 = await db.insertTask(Task(title: 'Một', createdAt: now));
      await db.completeTask(t1.id!, now);
      await state.setMainPet(panda.id!);
      expect(state.pet!.id, panda.id);
      final t2 = await db.insertTask(Task(title: 'Hai', createdAt: now));
      await db.completeTask(t2.id!, now);
      final c = await db.getCompanion(now);
      expect(c.petById(cat.id)!.growth, RewardRules.taskGrowth);
      expect(c.petById(panda.id)!.growth, RewardRules.taskGrowth);
      expect(c.balance, 2 * RewardRules.taskSeeds);
    });

    test('Đổi tên, màu, nhân vật chính rồi mở lại app vẫn giữ', () async {
      await db.setSetting('companion_mode', 'both');
      var state = AppState()..clock = () => now;
      await state.load();
      final p = await state.adoptPet('Tròn', 'p_classic', species: 'panda');
      await state.updatePetLook(name: '  Bé   Tre ', coat: 'p_peach');
      await db.close();
      state = AppState()..clock = () => now;
      await state.load();
      expect(state.pet!.id, p.id);
      expect(state.pet!.name, 'Bé Tre');
      expect(state.pet!.coat, 'p_peach');
      expect(state.petIsMain, isTrue);
      expect(() => state.updatePetLook(coat: 'cam'), throwsArgumentError); // Màu mèo không dùng cho gấu.
    });

    test('Đồ riêng loài: không đeo đồ của mèo cho gấu; mua không trùng', () async {
      await db.setSetting('companion_mode', 'pet');
      final panda = await db.adoptPet(name: 'Tròn', coat: 'p_classic', species: 'panda', now: now);
      await (await db.db).update('wallet', {'balance': 100});
      expect(await db.buyItem('acc_nonla', now), ShopResult.ok);
      expect(await db.buyItem('acc_nonla', now), ShopResult.alreadyOwned);
      expect(await db.buyItem('acc_bow', now), ShopResult.ok);
      expect(await db.equip(panda.id!, ItemCategory.accessory, 'acc_bow'), ShopResult.unknown);
      expect(await db.equip(panda.id!, ItemCategory.accessory, 'acc_nonla'), ShopResult.ok);
      expect(await db.equip(panda.id!, ItemCategory.room, 'room_lotus'), ShopResult.notOwned);
      expect(await db.equip(panda.id!, ItemCategory.room, ''), ShopResult.ok);
      final c = await db.getCompanion(now);
      expect(c.pet!.room, 'room_bamboo');
      expect(c.balance, 100 - 25 - 15);
    });

    test('Mã vật phẩm ổn định và không trùng', () {
      final ids = shopItems.map((i) => i.id).toList();
      expect(ids.toSet().length, ids.length);
      for (final id in ['acc_nonla', 'acc_panda_scarf', 'acc_leaf_bow', 'toy_ball', 'toy_swing', 'toy_pinwheel',
        'room_bamboo', 'room_lotus', 'room_moon', 'plant_bamboo', 'plant_lucky', 'plant_grove']) {
        expect(itemById(id), isNotNull, reason: id);
      }
      expect(pandaCoats.length, 5);
    });
  });

  group('Sao lưu bản 8', () {
    test('Sao lưu / khôi phục giữ gấu trúc, việc phụ thuộc, đếm ngược và ảnh ghi chú', () async {
      await db.setSetting('companion_mode', 'pet');
      await db.adoptPet(name: 'Tròn', coat: 'p_mint', species: 'panda', now: now);
      final a = await db.insertTask(Task(title: 'A', createdAt: now));
      final b = await db.insertTask(Task(title: 'B', createdAt: now));
      final d = await db.db;
      await d.insert('task_deps', {'task_id': b.id, 'depends_on': a.id});
      await d.insert('countdowns', {'name': 'Sinh nhật mẹ', 'month': 3, 'day': 8, 'lunar': 1, 'created_at': 1});
      final n = await db.insertNote(Note(title: 'Ảnh', updatedAt: now));
      final imgDir = Directory(await db.imagesDir)..createSync(recursive: true);
      File('${imgDir.path}/img_1.jpg').writeAsBytesSync([1, 2, 3, 4]);
      await d.insert('note_images', {'note_id': n.id, 'file': 'img_1.jpg', 'created_at': 1});

      final data = jsonDecode(jsonEncode(await db.exportAll(now: now))) as Map<String, dynamic>;
      expect(validateBackup(data, currentVersion: AppDatabase.version).pets, 1);
      // Xoá sạch rồi khôi phục.
      await d.delete('task_deps');
      await d.delete('countdowns');
      await d.delete('note_images');
      File('${imgDir.path}/img_1.jpg').deleteSync();
      await db.importAll(data);
      expect((await d.query('task_deps')).length, 1);
      expect((await d.query('countdowns')).single['lunar'], 1);
      expect(File('${imgDir.path}/img_1.jpg').readAsBytesSync(), [1, 2, 3, 4]);
      expect((await db.getCompanion(now)).pet!.species, 'panda');
      expect(await d.query('tombstones'), isEmpty); // Khôi phục không tạo "đã xoá" cho đồng bộ.
    });

    test('File sao lưu cũ (bản 7) vẫn nhập được và giữ đếm ngược hiện có', () async {
      final d = await db.db;
      await d.insert('countdowns', {'name': 'Tết', 'month': 1, 'day': 1, 'lunar': 1, 'created_at': 1});
      final old = {
        'app': backupAppId,
        'version': 7,
        'tasks': [
          {'id': 1, 'title': 'Cũ', 'done': 0, 'created_at': 1}
        ],
        'notes': [],
      };
      validateBackup(old, currentVersion: AppDatabase.version);
      await db.importAll(old);
      expect((await d.query('tasks')).single['title'], 'Cũ');
      expect((await d.query('countdowns')).single['name'], 'Tết');
    });

    test('Từ chối liên kết phụ thuộc trỏ tới việc không có và tên ảnh nguy hiểm', () {
      Map<String, dynamic> base() => {
            'app': backupAppId,
            'version': 8,
            'tasks': [
              {'id': 1, 'title': 'A', 'done': 0, 'created_at': 1}
            ],
            'notes': [
              {'id': 1, 'title': 'N', 'pinned': 0, 'updated_at': 1}
            ],
          };
      expect(
          () => validateBackup(base()..['task_deps'] = [
                {'task_id': 1, 'depends_on': 9}
              ], currentVersion: 8),
          throwsA(isA<BackupFormatException>()));
      expect(
          () => validateBackup(base()..['note_images'] = [
                {'id': 1, 'note_id': 1, 'file': '../../db.sqlite', 'created_at': 1}
              ], currentVersion: 8),
          throwsA(isA<BackupFormatException>()));
    });
  });
}
