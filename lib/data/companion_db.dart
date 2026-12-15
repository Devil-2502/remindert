/// Lưu trữ Góc đồng hành: thú cưng, ví Hạt nắng, vật phẩm và giao dịch
/// phần thưởng. Mọi thay đổi số dư / tiến độ đi kèm với hành động gây ra nó
/// trong cùng một giao dịch SQLite, nên tắt app giữa chừng không để lại dữ
/// liệu dở dang. Ràng buộc UNIQUE(source, source_key) ở bảng reward_tx chặn
/// thưởng trùng ngay ở tầng lưu trữ.
library;

import 'package:sqflite/sqflite.dart';

import 'companion_models.dart';
import 'database.dart';
import 'planner_models.dart' show dayKey;

/// Tạo các bảng của phiên bản 7 (không đụng tới dữ liệu cũ).
Future<void> createCompanionTables(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE IF NOT EXISTS pets (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      species TEXT NOT NULL,
      name TEXT NOT NULL,
      coat TEXT NOT NULL,
      adopted_at INTEGER NOT NULL,
      growth INTEGER NOT NULL DEFAULT 0 CHECK (growth >= 0),
      stage_seen INTEGER NOT NULL DEFAULT 0,
      accessory TEXT NOT NULL DEFAULT '',
      toy TEXT NOT NULL DEFAULT 'toy_yarn',
      room TEXT NOT NULL DEFAULT 'room_cream',
      plant TEXT NOT NULL DEFAULT '',
      active INTEGER NOT NULL DEFAULT 1
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS pet_milestones (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      pet_id INTEGER NOT NULL,
      kind TEXT NOT NULL,
      at INTEGER NOT NULL,
      UNIQUE (pet_id, kind)
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS wallet (
      id INTEGER PRIMARY KEY CHECK (id = 1),
      balance INTEGER NOT NULL DEFAULT 0 CHECK (balance >= 0),
      earned INTEGER NOT NULL DEFAULT 0
    )''');
  await db.execute('INSERT OR IGNORE INTO wallet (id, balance, earned) VALUES (1, 0, 0)');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS owned_items (
      item_id TEXT PRIMARY KEY,
      qty INTEGER NOT NULL DEFAULT 1 CHECK (qty >= 0),
      acquired_at INTEGER NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE IF NOT EXISTS reward_tx (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      source TEXT NOT NULL,
      source_key TEXT NOT NULL,
      day INTEGER NOT NULL,
      amount INTEGER NOT NULL,
      growth INTEGER NOT NULL DEFAULT 0,
      pet_id INTEGER,
      granted_at INTEGER NOT NULL,
      rules_version INTEGER NOT NULL,
      UNIQUE (source, source_key)
    )''');
  await db.execute('CREATE INDEX IF NOT EXISTS idx_reward_day ON reward_tx(source, day)');
}

/// Cài đặt Góc đồng hành đọc trong giao dịch (để nút "Xong" trên thông báo
/// lúc app tắt cũng dùng đúng quy tắc).
class CompanionFlags {
  final bool rewards; // Có cấp Hạt nắng không.
  final bool petGrowth; // Có cộng điểm phát triển cho thú không.
  const CompanionFlags(this.rewards, this.petGrowth);

  static Future<CompanionFlags> read(DatabaseExecutor e) async {
    final rows = await e.query('settings',
        where: 'key IN (?, ?)', whereArgs: const ['companion_corner', 'companion_mode']);
    final m = {for (final r in rows) r['key'] as String: r['value'] as String};
    final mode = m['companion_mode'] ?? '';
    final on = m['companion_corner'] != '0' && const {'garden', 'pet', 'both'}.contains(mode);
    return CompanionFlags(on, on && (mode == 'pet' || mode == 'both'));
  }
}

/// Thú chính (nhận điểm phát triển): theo cài đặt `main_pet_id`, nếu không
/// có thì là bé nhận nuôi sớm nhất.
Future<Map<String, Object?>?> mainPetRow(DatabaseExecutor e) async {
  final pets = await e.query('pets', where: 'active = 1', orderBy: 'id');
  if (pets.isEmpty) return null;
  final set = await e.query('settings', where: 'key = ?', whereArgs: const ['main_pet_id']);
  final id = set.isEmpty ? null : int.tryParse(set.first['value'] as String);
  return pets.firstWhere((p) => p['id'] == id, orElse: () => pets.first);
}

/// Cấp thưởng cho một nguồn (gọi bên trong giao dịch của hành động).
/// Không làm gì nếu người dùng tắt trò chơi hoá. Nguồn đã thưởng → [RewardGrant.duplicate].
Future<RewardGrant> grantReward(
  Transaction txn, {
  required RewardSource source,
  required String key,
  required int seeds,
  required int growth,
  required DateTime now,
  int? occurrence,
}) async {
  if (seeds <= 0 && growth <= 0) return RewardGrant.none;
  final flags = await CompanionFlags.read(txn);
  if (!flags.rewards) return RewardGrant.none;
  final exists = await txn.query('reward_tx',
      columns: ['id'], where: 'source = ? AND source_key = ?', whereArgs: [source.key, key], limit: 1);
  if (exists.isNotEmpty) return const RewardGrant(duplicate: true);

  final day = dayKey(now);
  final used = (await txn.rawQuery(
          'SELECT COALESCE(SUM(amount), 0) AS s FROM reward_tx WHERE source = ? AND day = ?', [source.key, day]))
      .first['s'] as int;
  final room = (RewardRules.dailyCap(source) - used).clamp(0, 1 << 30);
  final give = seeds < room ? seeds : room;
  final capped = give < seeds;
  var grow = seeds == 0 ? growth : (growth * give) ~/ seeds;

  int? petId;
  int? newStage;
  if (flags.petGrowth && grow > 0) {
    final row = await mainPetRow(txn);
    if (row != null) {
      final pet = Pet.fromMap(row);
      petId = pet.id;
      final after = (pet.growth + grow).clamp(0, RewardRules.maxGrowth);
      grow = after - pet.growth;
      await txn.update('pets', {'growth': after}, where: 'id = ?', whereArgs: [petId]);
      final before = pet.stage;
      final stage = petStage(after, pet.kind.stageGoals);
      final at = now.millisecondsSinceEpoch;
      for (var s = before + 1; s <= stage; s++) {
        await txn.insert('pet_milestones', {'pet_id': petId, 'kind': 'stage$s', 'at': at},
            conflictAlgorithm: ConflictAlgorithm.ignore);
        newStage = s;
      }
      for (final (limit, kind) in const [(100, 'growth100'), (500, 'growth500')]) {
        if (pet.growth < limit && after >= limit) {
          await txn.insert('pet_milestones', {'pet_id': petId, 'kind': kind, 'at': at},
              conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
    } else {
      grow = 0;
    }
  } else {
    grow = 0;
  }

  // Ghi nhận cả khi đã chạm giới hạn (số 0) để nguồn này không được thưởng lại.
  await txn.insert('reward_tx', {
    'source': source.key,
    'source_key': key,
    'day': day,
    'amount': give,
    'growth': grow,
    'pet_id': petId,
    'granted_at': now.millisecondsSinceEpoch,
    'rules_version': RewardRules.version,
  });
  if (give > 0) {
    await txn.rawUpdate('UPDATE wallet SET balance = MIN(balance + ?, ?), earned = earned + ? WHERE id = 1',
        [give, RewardRules.maxBalance, give]);
  }
  return RewardGrant(seeds: give, growth: grow, capped: capped, newStage: newStage);
}

/// Ảnh chụp dữ liệu Góc đồng hành.
class CompanionData {
  /// Thú chính (hiện trên Hôm nay / Tập trung, nhận điểm phát triển).
  final Pet? pet;
  /// Mọi thú đang nuôi (mỗi loài tối đa một bé), cũ trước.
  final List<Pet> pets;
  /// Cột mốc của mọi thú (theo mã thú).
  final Map<int, List<PetMilestone>> allMilestones;
  final int balance;
  final int earned;
  final Map<String, int> owned; // item_id → số lượng.
  final List<PetMilestone> milestones;
  final Map<RewardSource, int> todaySeeds;
  final int todayGrowth;
  const CompanionData({
    this.pet,
    this.pets = const [],
    this.allMilestones = const {},
    this.balance = 0,
    this.earned = 0,
    this.owned = const {},
    this.milestones = const [],
    this.todaySeeds = const {},
    this.todayGrowth = 0,
  });

  bool owns(ShopItem i) => i.free || (owned[i.id] ?? 0) > 0;
  int qty(String id) => owned[id] ?? 0;
  int get seedsToday => todaySeeds.values.fold(0, (a, b) => a + b);

  Pet? petOf(String species) {
    for (final p in pets) {
      if (p.species == species) return p;
    }
    return null;
  }

  Pet? petById(int? id) {
    for (final p in pets) {
      if (p.id == id) return p;
    }
    return null;
  }
}

extension CompanionDb on AppDatabase {
  Future<CompanionData> getCompanion(DateTime now) async {
    final d = await db;
    final all = (await d.query('pets', where: 'active = 1', orderBy: 'id')).map(Pet.fromMap).toList();
    final mainRow = await mainPetRow(d);
    final pet = mainRow == null ? null : Pet.fromMap(mainRow);
    final allMs = <int, List<PetMilestone>>{};
    for (final r in await d.query('pet_milestones', orderBy: 'at')) {
      final m = PetMilestone(r['pet_id'] as int, r['kind'] as String, DateTime.fromMillisecondsSinceEpoch(r['at'] as int));
      (allMs[m.petId] ??= []).add(m);
    }
    final w = await d.query('wallet', where: 'id = 1');
    final owned = {
      for (final r in await d.query('owned_items')) r['item_id'] as String: r['qty'] as int,
    };
    final ms = pet == null ? const <PetMilestone>[] : (allMs[pet.id] ?? const <PetMilestone>[]);
    final today = await d.rawQuery(
        "SELECT source, SUM(amount) AS s, SUM(growth) AS g FROM reward_tx WHERE day = ? AND source != 'purchase' GROUP BY source",
        [dayKey(now)]);
    var growth = 0;
    final seeds = <RewardSource, int>{};
    for (final r in today) {
      final s = RewardSourceKey.parse(r['source'] as String);
      if (s == null) continue;
      seeds[s] = (r['s'] as int?) ?? 0;
      growth += (r['g'] as int?) ?? 0;
    }
    return CompanionData(
      pet: pet,
      pets: all,
      allMilestones: allMs,
      balance: w.isEmpty ? 0 : w.first['balance'] as int,
      earned: w.isEmpty ? 0 : w.first['earned'] as int,
      owned: owned,
      milestones: ms,
      todaySeeds: seeds,
      todayGrowth: growth,
    );
  }

  /// Nhận nuôi (mỗi loài một bé; nuôi được cả mèo và gấu trúc). Loài đó đã
  /// có bé thì trả về bé hiện có.
  Future<Pet> adoptPet({required String name, required String coat, String species = 'cat', required DateTime now}) async {
    final clean = cleanPetName(name);
    if (clean == null) throw ArgumentError('Tên không hợp lệ');
    final sp = speciesById(species);
    if (sp == null || !sp.available) throw ArgumentError('Loài chưa hỗ trợ');
    return (await db).transaction((txn) async {
      final existing = await txn.query('pets', where: 'active = 1 AND species = ?', whereArgs: [species], orderBy: 'id', limit: 1);
      if (existing.isNotEmpty) return Pet.fromMap(existing.first);
      final coats = coatsFor(species);
      final pet = Pet(
        species: species,
        name: clean,
        coat: coats.any((c) => c.id == coat) ? coat : coats.first.id,
        adoptedAt: now,
        toy: defaultToy(species),
        room: defaultRoom(species),
      );
      final id = await txn.insert('pets', pet.toMap()..remove('id'));
      await txn.insert('pet_milestones', {'pet_id': id, 'kind': 'adopted', 'at': now.millisecondsSinceEpoch},
          conflictAlgorithm: ConflictAlgorithm.ignore);
      final (gift, n) = adoptionGift;
      if (species != 'cat') return pet.copyWith(id: id); // Gấu trúc ăn món miễn phí.
      await txn.rawInsert(
          'INSERT INTO owned_items (item_id, qty, acquired_at) VALUES (?, ?, ?) '
          'ON CONFLICT(item_id) DO UPDATE SET qty = qty + excluded.qty',
          [gift, n, now.millisecondsSinceEpoch]);
      return pet.copyWith(id: id);
    });
  }

  /// Đổi tên / màu lông. Không đụng tới tiến độ.
  Future<void> updatePetLook(int petId, {String? name, String? coat}) async {
    final values = <String, Object?>{};
    if (name != null) {
      final clean = cleanPetName(name);
      if (clean == null) throw ArgumentError('Tên không hợp lệ');
      values['name'] = clean;
    }
    if (coat != null) {
      final row = await (await db).query('pets', columns: ['species'], where: 'id = ?', whereArgs: [petId]);
      final species = row.isEmpty ? 'cat' : row.first['species'] as String;
      if (!coatsFor(species).any((c) => c.id == coat)) throw ArgumentError('Màu không hợp lệ');
      values['coat'] = coat;
    }
    if (values.isEmpty) return;
    await (await db).update('pets', values, where: 'id = ?', whereArgs: [petId]);
  }

  Future<void> markStageSeen(int petId, int stage) async =>
      (await db).update('pets', {'stage_seen': stage}, where: 'id = ? AND stage_seen < ?', whereArgs: [petId, stage]);

  /// Mua vật phẩm. Trừ Hạt nắng và ghi sở hữu trong một giao dịch; không
  /// bao giờ làm số dư âm, không mua trùng đồ không tiêu hao.
  Future<ShopResult> buyItem(String itemId, DateTime now) async {
    final item = itemById(itemId);
    if (item == null) return ShopResult.unknown;
    return (await db).transaction((txn) async {
      final owned = await txn.query('owned_items', where: 'item_id = ?', whereArgs: [itemId]);
      final has = owned.isNotEmpty && (owned.first['qty'] as int) > 0;
      if (!item.consumable && (item.free || has)) return ShopResult.alreadyOwned;
      if (item.minStage > 0) {
        // Mở khoá khi có ít nhất một bé đạt giai đoạn yêu cầu.
        final pets = await txn.query('pets', where: 'active = 1');
        final stage = pets.map((p) => Pet.fromMap(p).stage).fold(0, (a, b) => a > b ? a : b);
        if (stage < item.minStage) return ShopResult.locked;
      }
      final n = await txn.rawUpdate(
          'UPDATE wallet SET balance = balance - ? WHERE id = 1 AND balance >= ?', [item.price, item.price]);
      if (n != 1) return ShopResult.notEnough;
      final firstItem = (await txn.rawQuery(
              "SELECT COUNT(*) AS c FROM owned_items WHERE item_id NOT IN (?)", [adoptionGift.$1]))
          .first['c'] as int ==
          0;
      if (item.consumable) {
        await txn.rawInsert(
            'INSERT INTO owned_items (item_id, qty, acquired_at) VALUES (?, 1, ?) '
            'ON CONFLICT(item_id) DO UPDATE SET qty = MIN(qty + 1, 999)',
            [itemId, now.millisecondsSinceEpoch]);
      } else {
        await txn.insert('owned_items', {'item_id': itemId, 'qty': 1, 'acquired_at': now.millisecondsSinceEpoch});
      }
      var key = itemId;
      if (item.consumable) {
        // Đồ tiêu hao mua được nhiều lần: mỗi lần mua có số thứ tự riêng.
        final n = (await txn.rawQuery(
                "SELECT COUNT(*) AS c FROM reward_tx WHERE source = 'purchase' AND source_key LIKE ?", ['$itemId#%']))
            .first['c'] as int;
        key = '$itemId#${n + 1}';
      }
      await txn.insert('reward_tx', {
        'source': RewardSource.purchase.key,
        'source_key': key,
        'day': dayKey(now),
        'amount': -item.price,
        'growth': 0,
        'granted_at': now.millisecondsSinceEpoch,
        'rules_version': RewardRules.version,
      });
      if (firstItem && !item.consumable) {
        final main = await mainPetRow(txn);
        if (main != null) {
          await txn.insert('pet_milestones', {'pet_id': main['id'], 'kind': 'first_item', 'at': now.millisecondsSinceEpoch},
              conflictAlgorithm: ConflictAlgorithm.ignore);
        }
      }
      return ShopResult.ok;
    });
  }

  /// Cho ăn một món thưởng: chỉ trừ khi còn (số lượng không bao giờ âm).
  Future<ShopResult> useTreat(String itemId) async {
    final item = itemById(itemId);
    if (item == null || !item.consumable) return ShopResult.unknown;
    final n = await (await db)
        .rawUpdate('UPDATE owned_items SET qty = qty - 1 WHERE item_id = ? AND qty > 0', [itemId]);
    return n == 1 ? ShopResult.ok : ShopResult.noneLeft;
  }

  /// Trang bị (hoặc tháo nếu [itemId] rỗng) cho ô [category].
  Future<ShopResult> equip(int petId, ItemCategory category, String itemId) async {
    final column = switch (category) {
      ItemCategory.accessory => 'accessory',
      ItemCategory.toy => 'toy',
      ItemCategory.room => 'room',
      ItemCategory.plant => 'plant',
      ItemCategory.treat => null,
    };
    if (column == null) return ShopResult.unknown;
    return (await db).transaction((txn) async {
      final row = await txn.query('pets', columns: ['species'], where: 'id = ?', whereArgs: [petId]);
      if (row.isEmpty) return ShopResult.unknown;
      final species = row.first['species'] as String;
      var value = itemId;
      if (itemId.isEmpty) {
        // Tháo ra: đồ chơi và phòng quay về đồ có sẵn của loài.
        value = switch (category) {
          ItemCategory.toy => defaultToy(species),
          ItemCategory.room => defaultRoom(species),
          _ => '',
        };
      } else {
        final item = itemById(itemId);
        if (item == null || item.category != category || !item.fits(species)) return ShopResult.unknown;
        if (!item.free) {
          final owned = await txn.query('owned_items', where: 'item_id = ? AND qty > 0', whereArgs: [itemId]);
          if (owned.isEmpty) return ShopResult.notOwned;
        }
      }
      await txn.update('pets', {column: value}, where: 'id = ?', whereArgs: [petId]);
      return ShopResult.ok;
    });
  }
}
