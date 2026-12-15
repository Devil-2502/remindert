import 'auth.dart';
import 'config.dart';
import 'http.dart';

/// Một bản ghi trên máy chủ. `data` là các cột của hàng (khóa ngoại đã đổi
/// sang uid), `changedAt` là giờ đổi theo máy tạo ra thay đổi, `seq` là số
/// thứ tự do máy chủ cấp, dùng làm con trỏ khi kéo về.
class RemoteRecord {
  RemoteRecord({
    required this.tbl,
    required this.uid,
    required this.changedAt,
    this.data,
    this.deleted = false,
    this.seq = 0,
    this.scope,
    this.editedName,
  });

  final String tbl;
  final String uid;
  final Map<String, Object?>? data;
  final int changedAt;
  final bool deleted;
  int seq;

  /// uid của danh sách chia sẻ chứa bản ghi này (null nếu là dữ liệu riêng).
  final String? scope;

  /// Tên người sửa gần nhất (máy chủ điền, dùng cho "Xong bởi …").
  final String? editedName;

  Map<String, Object?> toJson() => {
    'tbl': tbl,
    'uid': uid,
    'data': data,
    'changed_at': changedAt,
    'deleted': deleted,
    'scope': scope,
  };

  factory RemoteRecord.fromJson(Map j) => RemoteRecord(
    tbl: j['tbl'] as String,
    uid: j['uid'] as String,
    data: (j['data'] as Map?)?.cast<String, Object?>(),
    changedAt: (j['changed_at'] as num).toInt(),
    deleted: j['deleted'] == true,
    seq: (j['seq'] as num?)?.toInt() ?? 0,
    scope: j['scope'] as String?,
    editedName: j['edited_name'] as String?,
  );
}

abstract class RemoteStore {
  /// Bản ghi có seq lớn hơn [afterSeq], tăng dần. [scope] để kéo riêng một
  /// danh sách vừa được mời vào (kể cả bản ghi cũ).
  Future<List<RemoteRecord>> pull(int afterSeq, {int limit = 500, String? scope});

  /// Gửi thay đổi. Máy chủ nhận bản gửi sau cùng (xung đột đã được phát hiện
  /// ở máy khi kéo về trước khi gửi), nên đồng hồ lệch giữa các máy không làm
  /// mất thay đổi. Trả về uid bị từ chối vì thiếu quyền.
  Future<Set<String>> push(List<RemoteRecord> rows);
}

/// Bản dùng Supabase: bảng `records` + hàm `push_records` (server/supabase/schema.sql).
class SupabaseRemote implements RemoteStore {
  SupabaseRemote(this.config, this.auth, {JsonHttp? http}) : http = http ?? auth.http;
  final OnlineConfig config;
  final OnlineAuth auth;
  final JsonHttp http;

  @override
  Future<List<RemoteRecord>> pull(int afterSeq, {int limit = 500, String? scope}) async {
    final q = {
      'select': 'tbl,uid,data,changed_at,deleted,seq,scope,edited_name',
      'seq': 'gt.$afterSeq',
      'order': 'seq.asc',
      'limit': '$limit',
      'scope': ?(scope == null ? null : 'eq.$scope'),
    };
    final r = await http.send('GET', config.api('/rest/v1/records', q), headers: await auth.authHeaders());
    return [for (final j in (r.orThrow() as List)) RemoteRecord.fromJson(j as Map)];
  }

  @override
  Future<Set<String>> push(List<RemoteRecord> rows) async {
    if (rows.isEmpty) return {};
    final r = await http.send(
      'POST',
      config.api('/rest/v1/rpc/push_records'),
      headers: await auth.authHeaders(),
      body: {
        'rows': [for (final x in rows) x.toJson()],
      },
    );
    final j = r.orThrow();
    return {
      if (j is List)
        for (final u in j) '$u',
    };
  }
}

/// Máy chủ giả trong bộ nhớ, mô phỏng đúng quy tắc của `push_records`.
/// Dùng cho kiểm thử và để thử luồng đồng bộ mà không cần mạng.
class MemoryRemote implements RemoteStore {
  final Map<String, RemoteRecord> rows = {};
  int _seq = 0;

  /// Quyền của người dùng hiện tại theo danh sách chia sẻ: owner/editor/viewer.
  final Map<String, String> roles = {};
  String userName = 'Tôi';
  bool offline = false;

  @override
  Future<List<RemoteRecord>> pull(int afterSeq, {int limit = 500, String? scope}) async {
    if (offline) throw const OfflineException();
    final all =
        rows.values
            .where((r) => r.seq > afterSeq && (scope == null || r.scope == scope))
            .where((r) => r.scope == null || roles.containsKey(r.scope))
            .toList()
          ..sort((a, b) => a.seq.compareTo(b.seq));
    return all.take(limit).toList();
  }

  @override
  Future<Set<String>> push(List<RemoteRecord> list) async {
    if (offline) throw const OfflineException();
    final rejected = <String>{};
    for (final r in list) {
      final key = '${r.tbl}/${r.uid}';
      final old = rows[key];
      final scope = r.scope ?? old?.scope;
      if (scope != null && roles.containsKey(scope) && roles[scope] == 'viewer') {
        rejected.add(r.uid);
        continue;
      }
      rows[key] = RemoteRecord(
        tbl: r.tbl,
        uid: r.uid,
        data: r.data,
        changedAt: r.changedAt,
        deleted: r.deleted,
        scope: r.scope,
        editedName: userName,
        seq: ++_seq,
      );
    }
    return rejected;
  }

  /// Giả lập một thiết bị khác ghi lên máy chủ.
  void put(RemoteRecord r) {
    r.seq = ++_seq;
    rows['${r.tbl}/${r.uid}'] = r;
  }
}
