import 'package:sqflite/sqflite.dart';

import '../data/v8_db.dart' show newUid;
import 'auth.dart';
import 'config.dart';
import 'http.dart';
import 'sync.dart';

enum ShareRole { owner, editor, viewer }

const shareRoleLabels = {ShareRole.owner: 'Chủ', ShareRole.editor: 'Được sửa', ShareRole.viewer: 'Chỉ xem'};

ShareRole roleFrom(String? s) => ShareRole.values.asNameMap()[s] ?? ShareRole.viewer;

class ListMember {
  const ListMember(this.userId, this.name, this.role);
  final String userId;
  final String name;
  final ShareRole role;
}

/// Thông tin chia sẻ của một danh sách trên máy này.
class SharedInfo {
  const SharedInfo(this.listUid, this.role, this.ownerName);
  final String listUid;
  final ShareRole role;
  final String ownerName;
  bool get readOnly => role == ShareRole.viewer;
}

const invitePrefix = 'remindert://join/';

/// Lấy mã mời từ đường link hoặc mã dán vào.
String? parseInvite(String text) {
  var t = text.trim();
  final i = t.indexOf(invitePrefix);
  if (i >= 0) t = t.substring(i + invitePrefix.length);
  t = t.split(RegExp(r'[\s/?#]')).first;
  return RegExp(r'^[A-Za-z0-9_-]{16,80}$').hasMatch(t) ? t : null;
}

/// Gọi các hàm chia sẻ trên Supabase (server/supabase/schema.sql).
class SharingApi {
  SharingApi(this.config, this.auth, {JsonHttp? http}) : http = http ?? auth.http;
  final OnlineConfig config;
  final OnlineAuth auth;
  final JsonHttp http;

  Future<Object?> _rpc(String name, Map<String, Object?> args) async {
    final r = await http.send('POST', config.api('/rest/v1/rpc/$name'), headers: await auth.authHeaders(), body: args);
    return r.orThrow();
  }

  Future<void> share(String listUid, String myName) => _rpc('share_list', {'l': listUid, 'my_name': myName});

  Future<String> invite(String listUid, ShareRole role) async =>
      '$invitePrefix${await _rpc('create_invite', {'l': listUid, 'r': role.name})}';

  Future<(String, ShareRole)> join(String token, String myName) async {
    final j = (await _rpc('join_list', {'t': token, 'my_name': myName}) as Map);
    return (j['list_uid'] as String, roleFrom(j['role'] as String?));
  }

  Future<List<SharedInfo>> myShares() async => [
    for (final j in (await _rpc('my_shares', {}) as List? ?? const []))
      SharedInfo(j['list_uid'] as String, roleFrom(j['role'] as String?), '${j['owner_name'] ?? ''}'),
  ];

  Future<List<ListMember>> members(String listUid) async {
    final r = await http.send(
      'GET',
      config.api('/rest/v1/list_members', {
        'select': 'user_id,display_name,role',
        'list_uid': 'eq.$listUid',
        'order': 'role',
      }),
      headers: await auth.authHeaders(),
    );
    return [
      for (final j in (r.orThrow() as List))
        ListMember(j['user_id'] as String, '${j['display_name'] ?? ''}', roleFrom(j['role'] as String?)),
    ];
  }

  Future<void> setRole(String listUid, String userId, ShareRole role) =>
      _rpc('set_member_role', {'l': listUid, 'member': userId, 'r': role.name});

  Future<void> remove(String listUid, String userId) =>
      _rpc('set_member_role', {'l': listUid, 'member': userId, 'r': 'remove'});

  Future<void> leave(String listUid) => _rpc('leave_list', {'l': listUid});

  Future<void> deleteMyCloudData() => _rpc('delete_my_cloud_data', {});
}

/// Ghi lại các danh sách đang chia sẻ (từ máy chủ) vào máy.
Future<void> saveShares(Database db, List<SharedInfo> shares) async {
  await ensureSyncTables(db);
  await db.transaction((t) async {
    await t.delete('shared_lists');
    for (final s in shares) {
      await t.insert('shared_lists', {'list_uid': s.listUid, 'role': s.role.name, 'owner_name': s.ownerName});
    }
  });
}

/// Đọc thông tin chia sẻ, theo id trên máy: (danh sách -> quyền, việc -> người làm xong).
Future<(Map<int, SharedInfo>, Map<int, String>)> loadSharedInfo(DatabaseExecutor db) async {
  await ensureSyncTables(db);
  final lists = await db.rawQuery(
    'SELECT l.id, s.list_uid, s.role, s.owner_name FROM shared_lists s JOIN lists l ON l.uid = s.list_uid',
  );
  final done = await db.rawQuery('SELECT t.id, d.name FROM shared_done d JOIN tasks t ON t.uid = d.uid');
  return (
    {
      for (final r in lists)
        r['id'] as int: SharedInfo(r['list_uid'] as String, roleFrom(r['role'] as String?), '${r['owner_name']}'),
    },
    {for (final r in done) r['id'] as int: '${r['name']}'},
  );
}

/// Sau khi rời một danh sách: giữ bản sao trên máy thành danh sách riêng
/// (đổi uid để không đụng tới dữ liệu của người khác trên máy chủ).
Future<void> detachList(Database db, String listUid) async {
  await db.transaction((t) async {
    final l = await t.query('lists', columns: ['id'], where: 'uid = ?', whereArgs: [listUid]);
    await t.delete('shared_lists', where: 'list_uid = ?', whereArgs: [listUid]);
    if (l.isEmpty) return;
    final listId = l.first['id'];
    final tasks = await t.query('tasks', columns: ['id', 'uid'], where: 'list_id = ?', whereArgs: [listId]);
    for (final task in tasks) {
      await t.delete('shared_done', where: 'uid = ?', whereArgs: [task['uid']]);
      await t.update('tasks', {'uid': newUid()}, where: 'id = ?', whereArgs: [task['id']]);
      final subs = await t.query('subtasks', columns: ['id'], where: 'task_id = ?', whereArgs: [task['id']]);
      for (final s in subs) {
        await t.update('subtasks', {'uid': newUid()}, where: 'id = ?', whereArgs: [s['id']]);
      }
    }
    await t.update('lists', {'uid': newUid()}, where: 'id = ?', whereArgs: [listId]);
  });
}
