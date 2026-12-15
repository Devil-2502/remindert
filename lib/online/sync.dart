import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import 'remote.dart';

/// Lớp đồng bộ: dữ liệu trên máy luôn là bản gốc.
///
/// * Mỗi hàng có `uid` và `changed_at` (GĐ1). Bảng phụ `sync_state` ghi
///   `changed_at` của lần cuối hàng đó khớp với máy chủ. Hàng "bẩn" là hàng
///   có `changed_at` khác giá trị đó: cần gửi đi.
/// * Mỗi lần đồng bộ: kéo về trước, rồi mới gửi đi. Khi kéo về mà hàng
///   trên máy đang bẩn (sửa ở cả hai nơi) thì với việc và ghi chú, giữ cả hai
///   bản trong `sync_conflicts` để người dùng chọn; bảng khác lấy bản mới hơn.
/// * Bạn đồng hành (thú cưng) có đồng bộ: mỗi loài một con, hai máy cùng nuôi
///   một loài thì gộp làm một (theo uid nhỏ hơn), điểm phát triển lấy giá trị
///   lớn hơn chứ không cộng dồn, và thú không bao giờ bị xoá vì đồng bộ.
/// * Không đồng bộ: ví Hạt nắng, lịch sử thưởng, đồ đã mua (nên không bao giờ
///   nhân đôi Hạt nắng hay thưởng), ghi chú bí mật, ảnh ghi chú, cài đặt.
/// * Mất mạng giữa chừng: chưa đánh dấu gì thì lần sau gửi lại (hàng đợi
///   chính là các hàng bẩn, không mất khi tắt ứng dụng).
const syncOrder = ['lists', 'pets', 'habits', 'countdowns', 'notes', 'tasks', 'subtasks', 'habit_logs', 'task_deps'];

/// Khóa ngoại: cột -> bảng đích. Trên máy chủ lưu bằng uid.
const syncForeignKeys = {
  'tasks': {'list_id': 'lists', 'note_id': 'notes', 'next_id': 'tasks'},
  'subtasks': {'task_id': 'tasks'},
  'habit_logs': {'habit_id': 'habits'},
  'task_deps': {'task_id': 'tasks', 'depends_on': 'tasks'},
};

/// Khóa ngoại bắt buộc: thiếu hàng đích thì hoãn bản ghi lại.
const _requiredFk = {
  'subtasks': {'task_id'},
  'habit_logs': {'habit_id'},
  'task_deps': {'task_id', 'depends_on'},
};

const conflictTables = {'tasks', 'notes'};
const _meta = {'id', 'uid', 'changed_at'};

enum ConflictChoice { keepLocal, keepRemote, keepBoth }

class SyncConflict {
  const SyncConflict({
    required this.tbl,
    required this.uid,
    required this.local,
    required this.remote,
    required this.remoteChangedAt,
  });
  final String tbl;
  final String uid;
  final Map<String, Object?> local;
  final Map<String, Object?> remote;
  final int remoteChangedAt;
  String get title => '${local['title'] ?? remote['title'] ?? ''}';
}

class SyncReport {
  int pulled = 0;
  int pushed = 0;
  int conflicts = 0;
  int rejected = 0;
  int deferred = 0;
  @override
  String toString() => 'kéo $pulled, gửi $pushed, xung đột $conflicts, bị từ chối $rejected';
}

Future<void> ensureSyncTables(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS sync_state (tbl TEXT NOT NULL, uid TEXT NOT NULL, synced_at INTEGER NOT NULL, PRIMARY KEY (tbl, uid))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS sync_conflicts (tbl TEXT NOT NULL, uid TEXT NOT NULL, local TEXT NOT NULL, remote TEXT NOT NULL, remote_changed INTEGER NOT NULL, at INTEGER NOT NULL, PRIMARY KEY (tbl, uid))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS sync_pending (tbl TEXT NOT NULL, uid TEXT NOT NULL, rec TEXT NOT NULL, PRIMARY KEY (tbl, uid))',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS shared_lists (list_uid TEXT PRIMARY KEY, role TEXT NOT NULL, owner_name TEXT NOT NULL DEFAULT \'\')',
  );
  await db.execute('CREATE TABLE IF NOT EXISTS shared_done (uid TEXT PRIMARY KEY, name TEXT NOT NULL)');
}

/// Quên trạng thái đồng bộ (sau khi khôi phục bản sao lưu hoặc đăng xuất):
/// lần sau sẽ kéo lại toàn bộ và gửi lại mọi hàng. Không xóa dữ liệu.
Future<void> resetSyncState(Database db) async {
  await ensureSyncTables(db);
  await db.transaction((t) async {
    for (final x in ['sync_state', 'sync_conflicts', 'sync_pending', 'shared_lists', 'shared_done']) {
      await t.delete(x);
    }
    await t.delete('settings', where: "key IN ('sync_seq', 'sync_tomb_at')");
  });
}

class SyncEngine {
  SyncEngine(this.db, this.remote, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;
  final Database db;
  final RemoteStore remote;
  final DateTime Function() clock;

  final Map<String, Set<String>> _cols = {};

  Future<Set<String>> _columns(DatabaseExecutor x, String tbl) async =>
      _cols[tbl] ??= {for (final r in await x.rawQuery('PRAGMA table_info($tbl)')) r['name'] as String};

  Future<int> _int(String key) async {
    final r = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return r.isEmpty ? 0 : int.tryParse('${r.first['value']}') ?? 0;
  }

  Future<void> _setInt(DatabaseExecutor x, String key, int v) =>
      x.insert('settings', {'key': key, 'value': '$v'}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<int?> _idOf(DatabaseExecutor x, String tbl, String? uid) async {
    if (uid == null) return null;
    final r = await x.query(tbl, columns: ['id'], where: 'uid = ?', whereArgs: [uid]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  Future<String?> _uidOf(DatabaseExecutor x, String tbl, Object? id) async {
    if (id == null) return null;
    final r = await x.query(tbl, columns: ['uid'], where: 'id = ?', whereArgs: [id]);
    return r.isEmpty ? null : r.first['uid'] as String?;
  }

  Future<int?> _synced(DatabaseExecutor x, String tbl, String uid) async {
    final r = await x.query('sync_state', where: 'tbl = ? AND uid = ?', whereArgs: [tbl, uid]);
    return r.isEmpty ? null : r.first['synced_at'] as int;
  }

  Future<void> _markSynced(DatabaseExecutor x, String tbl, String uid, int at) =>
      x.insert('sync_state', {'tbl': tbl, 'uid': uid, 'synced_at': at}, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Một lần đồng bộ đầy đủ: kéo rồi gửi.
  Future<SyncReport> sync() async {
    await ensureSyncTables(db);
    final rep = SyncReport();
    await pull(rep);
    await push(rep);
    rep.conflicts = (await db.query('sync_conflicts')).length;
    return rep;
  }

  /// Kéo riêng một danh sách vừa tham gia (gồm cả bản ghi cũ).
  Future<void> pullScope(String scope, [SyncReport? rep]) async {
    await ensureSyncTables(db);
    var seq = 0;
    while (true) {
      final recs = await remote.pull(seq, scope: scope);
      if (recs.isEmpty) break;
      await _applyBatch(recs, rep ?? SyncReport());
      seq = recs.last.seq;
      if (recs.length < 500) break;
    }
  }

  Future<void> pull(SyncReport rep) async {
    var seq = await _int('sync_seq');
    while (true) {
      final recs = await remote.pull(seq);
      if (recs.isEmpty) break;
      await _applyBatch(recs, rep);
      seq = recs.map((r) => r.seq).reduce((a, b) => a > b ? a : b);
      await _setInt(db, 'sync_seq', seq);
      if (recs.length < 500) break;
    }
  }

  Future<void> _applyBatch(List<RemoteRecord> recs, SyncReport rep) async {
    await db.transaction((t) async {
      final pending = [
        for (final r in await t.query('sync_pending')) RemoteRecord.fromJson(jsonDecode(r['rec'] as String) as Map),
      ];
      await t.delete('sync_pending');
      final all = [...pending, ...recs];
      final nextFix = <(String, String)>[];
      for (final tbl in syncOrder) {
        for (final r in all.where((r) => r.tbl == tbl)) {
          final res = await _apply(t, r, nextFix);
          if (res == _Applied.deferred) {
            await t.insert('sync_pending', {
              'tbl': r.tbl,
              'uid': r.uid,
              'rec': jsonEncode({...r.toJson(), 'seq': r.seq}),
            }, conflictAlgorithm: ConflictAlgorithm.replace);
            rep.deferred++;
          } else if (res == _Applied.applied && !pending.contains(r)) {
            rep.pulled++;
          }
        }
      }
      // next_id trỏ tới việc có thể đến sau trong cùng đợt.
      for (final (taskUid, nextUid) in nextFix) {
        final id = await _idOf(t, 'tasks', nextUid);
        if (id != null) {
          // Đổi changed_at (+1) để trigger không đóng dấu giờ mới, rồi ghi là đã khớp.
          await t.rawUpdate('UPDATE tasks SET next_id = ?, changed_at = changed_at + 1 WHERE uid = ?', [id, taskUid]);
          final r = await t.query('tasks', columns: ['changed_at'], where: 'uid = ?', whereArgs: [taskUid]);
          if (r.isNotEmpty) await _markSynced(t, 'tasks', taskUid, r.first['changed_at'] as int);
        }
      }
    });
  }

  Future<_Applied> _apply(Transaction t, RemoteRecord r, List<(String, String)> nextFix) async {
    if (!syncOrder.contains(r.tbl)) return _Applied.skipped;
    final rows = await t.query(r.tbl, where: 'uid = ?', whereArgs: [r.uid]);
    final local = rows.isEmpty ? null : rows.first;
    final synced = await _synced(t, r.tbl, r.uid);
    final dirty = local != null && local['changed_at'] != synced;

    if (r.tbl == 'tasks' && r.scope != null) {
      final done = r.data?['done'] == 1 && !r.deleted;
      if (done && r.editedName != null) {
        await t.insert('shared_done', {
          'uid': r.uid,
          'name': r.editedName,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      } else if (!done) {
        await t.delete('shared_done', where: 'uid = ?', whereArgs: [r.uid]);
      }
    }

    if (r.tbl == 'pets') {
      if (r.deleted) return _Applied.skipped; // Thú không bao giờ mất vì đồng bộ.
      final values = await _toLocal(t, r, nextFix);
      return values == null ? _Applied.skipped : _applyPet(t, r, local, synced, values);
    }

    if (r.deleted) {
      if (local == null) {
        await t.delete('sync_state', where: 'tbl = ? AND uid = ?', whereArgs: [r.tbl, r.uid]);
        return _Applied.skipped;
      }
      // Sửa trên máy thắng xóa ở nơi khác: giữ lại, lần gửi sau sẽ tạo lại.
      if (dirty) return _Applied.skipped;
      await t.delete(r.tbl, where: 'uid = ?', whereArgs: [r.uid]);
      await t.delete('tombstones', where: 'tbl = ? AND uid = ?', whereArgs: [r.tbl, r.uid]);
      await t.delete('sync_state', where: 'tbl = ? AND uid = ?', whereArgs: [r.tbl, r.uid]);
      return _Applied.applied;
    }

    // Máy chủ vẫn là bản lần trước đã khớp (thường là chính máy này gửi lên).
    if (local != null && synced != null && r.changedAt == synced) return _Applied.skipped;
    if (local != null && local['changed_at'] == r.changedAt) {
      await _markSynced(t, r.tbl, r.uid, r.changedAt);
      return _Applied.skipped;
    }

    final values = await _toLocal(t, r, nextFix);
    if (values == null) return _Applied.deferred;

    if (local != null && dirty) {
      final same = values.entries.every((e) => e.key == 'next_id' || local[e.key] == e.value);
      if (same) {
        await _markSynced(t, r.tbl, r.uid, local['changed_at'] as int);
        return _Applied.skipped;
      }
      if (conflictTables.contains(r.tbl)) {
        await t.insert('sync_conflicts', {
          'tbl': r.tbl,
          'uid': r.uid,
          'local': jsonEncode(_strip(local)),
          'remote': jsonEncode(r.data),
          'remote_changed': r.changedAt,
          'at': clock().millisecondsSinceEpoch,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
        return _Applied.conflict;
      }
      if ((local['changed_at'] as int) > r.changedAt) return _Applied.skipped;
    }

    if (local != null) {
      await t.update(r.tbl, {...values, 'changed_at': r.changedAt}, where: 'uid = ?', whereArgs: [r.uid]);
    } else {
      await _insert(t, r.tbl, {...values, 'uid': r.uid, 'changed_at': r.changedAt});
    }
    await _markSynced(t, r.tbl, r.uid, r.changedAt);
    return _Applied.applied;
  }

  /// Gộp thú cưng: điểm phát triển và giai đoạn đã xem lấy giá trị lớn hơn;
  /// tên, màu, phụ kiện lấy bản sửa sau. Cùng loài khác uid thì hai máy cùng
  /// chọn uid nhỏ hơn, nên cuối cùng chỉ còn một con.
  Future<_Applied> _applyPet(
      Transaction t, RemoteRecord r, Map<String, Object?>? local, int? synced, Map<String, Object?> values) async {
    var row = local;
    if (row == null) {
      final same = await t.query('pets', where: 'species = ?', whereArgs: [values['species']]);
      if (same.isNotEmpty) {
        final mine = same.first;
        final keepMine = '${mine['uid']}'.compareTo(r.uid) < 0;
        int big(String k) => max((mine[k] as int?) ?? 0, (values[k] as int?) ?? 0);
        if (keepMine) {
          // Giữ con trên máy, chỉ nhận điểm lớn hơn; lần gửi sau đưa bản gộp lên.
          await t.update('pets', {'growth': big('growth'), 'stage_seen': big('stage_seen'), 'changed_at': (mine['changed_at'] as int) + 1},
              where: 'id = ?', whereArgs: [mine['id']]);
          return _Applied.applied;
        }
        await t.update('pets', {'uid': r.uid, 'changed_at': (mine['changed_at'] as int) + 1},
            where: 'id = ?', whereArgs: [mine['id']]);
        row = (await t.query('pets', where: 'id = ?', whereArgs: [mine['id']])).first;
      }
    }
    if (row == null) {
      await _insert(t, 'pets', {...values, 'uid': r.uid, 'changed_at': r.changedAt});
      await _markSynced(t, 'pets', r.uid, r.changedAt);
      return _Applied.applied;
    }
    int big(String k) => max((row![k] as int?) ?? 0, (values[k] as int?) ?? 0);
    final growth = big('growth'), seen = big('stage_seen');
    final localNewer = row['changed_at'] != synced && (row['changed_at'] as int) > r.changedAt;
    if (localNewer) {
      await t.update('pets', {'growth': growth, 'stage_seen': seen, 'changed_at': (row['changed_at'] as int) + 1},
          where: 'uid = ?', whereArgs: [r.uid]);
      return _Applied.applied;
    }
    final behind = growth != values['growth'] || seen != values['stage_seen'];
    // Nếu máy này có điểm cao hơn bản máy chủ, đổi changed_at để lần sau gửi bản gộp lên.
    final at = behind ? r.changedAt + 1 : r.changedAt;
    await t.update('pets', {...values, 'growth': growth, 'stage_seen': seen, 'changed_at': at},
        where: 'uid = ?', whereArgs: [r.uid]);
    await _markSynced(t, 'pets', r.uid, r.changedAt);
    return _Applied.applied;
  }

  /// Chèn hàng mới. Thói quen/ngày và phụ thuộc có ràng buộc duy nhất: nếu
  /// máy này đã có hàng trùng (tạo riêng ở hai máy), nhận uid của máy chủ.
  Future<void> _insert(Transaction t, String tbl, Map<String, Object?> v) async {
    String? where;
    List<Object?> args = const [];
    if (tbl == 'habit_logs') {
      where = 'habit_id = ? AND day = ?';
      args = [v['habit_id'], v['day']];
    } else if (tbl == 'task_deps') {
      where = 'task_id = ? AND depends_on = ?';
      args = [v['task_id'], v['depends_on']];
    }
    if (where != null && (await t.query(tbl, where: where, whereArgs: args)).isNotEmpty) {
      await t.update(tbl, v, where: where, whereArgs: args);
      return;
    }
    await t.insert(tbl, v);
  }

  Map<String, Object?> _strip(Map<String, Object?> row) => {
    for (final e in row.entries)
      if (!_meta.contains(e.key)) e.key: e.value,
  };

  /// Dữ liệu máy chủ -> cột trên máy (uid -> id). Null nếu phải hoãn.
  Future<Map<String, Object?>?> _toLocal(Transaction t, RemoteRecord r, List<(String, String)> nextFix) async {
    final cols = await _columns(t, r.tbl);
    final fks = syncForeignKeys[r.tbl] ?? const {};
    final out = <String, Object?>{};
    for (final e in (r.data ?? const {}).entries) {
      if (_meta.contains(e.key) || !cols.contains(e.key)) continue;
      final target = fks[e.key];
      if (target == null) {
        out[e.key] = e.value;
        continue;
      }
      final id = await _idOf(t, target, e.value as String?);
      if (id == null && e.value != null) {
        if (_requiredFk[r.tbl]?.contains(e.key) ?? false) return null;
        if (e.key == 'next_id') nextFix.add((r.uid, e.value as String));
      }
      out[e.key] = id;
    }
    return out;
  }

  /// Hàng trên máy -> dữ liệu gửi lên (id -> uid).
  Future<Map<String, Object?>> _toRemote(DatabaseExecutor x, String tbl, Map<String, Object?> row) async {
    final fks = syncForeignKeys[tbl] ?? const {};
    return {
      for (final e in row.entries)
        if (!_meta.contains(e.key)) e.key: fks.containsKey(e.key) ? await _uidOf(x, fks[e.key]!, e.value) : e.value,
    };
  }

  Future<Map<String, String>> _roles() async => {
    for (final r in await db.query('shared_lists')) r['list_uid'] as String: r['role'] as String,
  };

  /// uid danh sách chia sẻ chứa hàng này (để máy chủ biết ai được xem).
  Future<String?> _scope(String tbl, Map<String, Object?> row, Map<String, String> roles) async {
    if (roles.isEmpty) return null;
    String? listUid;
    if (tbl == 'lists') {
      listUid = row['uid'] as String?;
    } else if (tbl == 'tasks') {
      listUid = await _uidOf(db, 'lists', row['list_id']);
    } else if (tbl == 'subtasks') {
      final p = await db.query('tasks', columns: ['list_id'], where: 'id = ?', whereArgs: [row['task_id']]);
      if (p.isNotEmpty) listUid = await _uidOf(db, 'lists', p.first['list_id']);
    }
    return roles.containsKey(listUid) ? listUid : null;
  }

  Future<void> push(SyncReport rep) async {
    final roles = await _roles();
    final conflicted = {for (final r in await db.query('sync_conflicts')) '${r['tbl']}/${r['uid']}'};
    final out = <RemoteRecord>[];
    for (final tbl in syncOrder) {
      final rows = await db.rawQuery(
        'SELECT x.* FROM $tbl x LEFT JOIN sync_state s ON s.tbl = ? AND s.uid = x.uid '
        'WHERE s.synced_at IS NULL OR s.synced_at != x.changed_at',
        [tbl],
      );
      for (final row in rows) {
        final uid = row['uid'] as String;
        if (conflicted.contains('$tbl/$uid')) continue;
        final changed = row['changed_at'] as int;
        if (tbl == 'notes' && row['secret'] == 1) {
          // Ghi chú bí mật không rời máy; nếu trước đây đã gửi thì xóa trên máy chủ.
          if (await _synced(db, tbl, uid) != null) {
            out.add(RemoteRecord(tbl: tbl, uid: uid, changedAt: changed, deleted: true));
          }
          continue;
        }
        final scope = await _scope(tbl, row, roles);
        if (scope != null && roles[scope] == 'viewer') continue;
        out.add(
          RemoteRecord(tbl: tbl, uid: uid, changedAt: changed, data: await _toRemote(db, tbl, row), scope: scope),
        );
      }
    }
    final tombAt = await _int('sync_tomb_at');
    var maxTomb = tombAt;
    for (final r in await db.query('tombstones', where: 'at > ?', whereArgs: [tombAt])) {
      final tbl = r['tbl'] as String, uid = r['uid'] as String, at = r['at'] as int;
      if (at > maxTomb) maxTomb = at;
      if (!syncOrder.contains(tbl) || await _synced(db, tbl, uid) == null) continue;
      out.add(RemoteRecord(tbl: tbl, uid: uid, changedAt: at, deleted: true));
    }

    for (var i = 0; i < out.length; i += 200) {
      final batch = out.sublist(i, i + 200 > out.length ? out.length : i + 200);
      final rejected = await remote.push(batch);
      await db.transaction((t) async {
        for (final r in batch) {
          if (r.deleted) {
            await t.delete('sync_state', where: 'tbl = ? AND uid = ?', whereArgs: [r.tbl, r.uid]);
          } else {
            await _markSynced(t, r.tbl, r.uid, r.changedAt);
          }
        }
      });
      rep.rejected += rejected.length;
      rep.pushed += batch.length - rejected.length;
    }
    if (maxTomb > tombAt) await _setInt(db, 'sync_tomb_at', maxTomb);
  }

  Future<List<SyncConflict>> conflicts() async {
    await ensureSyncTables(db);
    return [
      for (final r in await db.query('sync_conflicts', orderBy: 'at'))
        SyncConflict(
          tbl: r['tbl'] as String,
          uid: r['uid'] as String,
          local: (jsonDecode(r['local'] as String) as Map).cast<String, Object?>(),
          remote: (jsonDecode(r['remote'] as String) as Map).cast<String, Object?>(),
          remoteChangedAt: r['remote_changed'] as int,
        ),
    ];
  }

  /// Giải quyết xung đột. "Giữ cả hai" lấy bản máy chủ cho hàng gốc và chép
  /// bản trên máy thành một hàng mới, không mất chữ nào.
  Future<void> resolve(SyncConflict c, ConflictChoice choice) async {
    final now = clock().millisecondsSinceEpoch;
    await db.transaction((t) async {
      final rows = await t.query(c.tbl, where: 'uid = ?', whereArgs: [c.uid]);
      await t.delete('sync_conflicts', where: 'tbl = ? AND uid = ?', whereArgs: [c.tbl, c.uid]);
      if (rows.isEmpty) return;
      final local = rows.first;
      if (choice == ConflictChoice.keepLocal) {
        await _markSynced(t, c.tbl, c.uid, c.remoteChangedAt);
        await t.update(
          c.tbl,
          {'changed_at': now > (local['changed_at'] as int) ? now : (local['changed_at'] as int) + 1},
          where: 'uid = ?',
          whereArgs: [c.uid],
        );
        return;
      }
      final values = await _toLocal(
        t,
        RemoteRecord(tbl: c.tbl, uid: c.uid, data: c.remote, changedAt: c.remoteChangedAt),
        [],
      );
      if (choice == ConflictChoice.keepBoth) {
        final copy = {
          for (final e in local.entries)
            if (!_meta.contains(e.key)) e.key: e.value,
        };
        if (copy.containsKey('title')) copy['title'] = '${copy['title']} (bản trên máy này)';
        if (c.tbl == 'tasks') copy['next_id'] = null;
        await t.insert(c.tbl, copy);
      }
      if (values != null) {
        await t.update(c.tbl, {...values, 'changed_at': c.remoteChangedAt}, where: 'uid = ?', whereArgs: [c.uid]);
      }
      await _markSynced(t, c.tbl, c.uid, c.remoteChangedAt);
    });
  }
}

enum _Applied { applied, skipped, deferred, conflict }
