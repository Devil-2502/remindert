import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../online/http.dart' show OfflineException;

/// 5.4: sao lưu lên thư mục ẩn của app trên Google Drive (appDataFolder) qua
/// Drive REST API v3. Tệp nén gzip, tên `remindert-YYYYMMDD-HHmm.json.gz`,
/// giữ [keep] bản mới nhất.
class DriveFile {
  const DriveFile({required this.id, required this.name, required this.modified, this.size = 0});
  final String id;
  final String name;
  final DateTime modified;
  final int size;
}

class RawReply {
  const RawReply(this.status, this.body);
  final int status;
  final List<int> body;
  bool get ok => status >= 200 && status < 300;
  String get text => utf8.decode(body, allowMalformed: true);
}

/// Lớp HTTP tối giản (gửi / nhận byte), tách ra để kiểm thử.
abstract class RawHttp {
  Future<RawReply> send(String method, Uri url, {Map<String, String> headers = const {}, List<int>? body});
}

class IoRawHttp implements RawHttp {
  IoRawHttp({this.timeout = const Duration(seconds: 60)});
  final Duration timeout;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 15);

  @override
  Future<RawReply> send(String method, Uri url, {Map<String, String> headers = const {}, List<int>? body}) async {
    try {
      final req = await _client.openUrl(method, url);
      headers.forEach(req.headers.set);
      if (body != null) {
        req.contentLength = body.length;
        req.add(body);
      }
      final res = await req.close().timeout(timeout);
      final bytes = <int>[];
      await for (final chunk in res.timeout(timeout)) {
        bytes.addAll(chunk);
      }
      return RawReply(res.statusCode, bytes);
    } on SocketException catch (e) {
      throw OfflineException(e.message);
    } on HandshakeException catch (e) {
      throw OfflineException(e.message);
    } on TimeoutException {
      throw const OfflineException('hết thời gian chờ');
    } on HttpException catch (e) {
      throw OfflineException(e.message);
    }
  }
}

/// Lỗi Drive có lời giải thích.
class DriveError implements Exception {
  const DriveError(this.message, {this.status = 0});
  final String message;
  final int status;
  bool get needsSignIn => status == 401 || status == 403;
  @override
  String toString() => message;
}

final _nameRe = RegExp(r'^remindert-(\d{8})-(\d{4})\.json\.gz$');

String driveBackupName(DateTime at) {
  String two(int n) => n.toString().padLeft(2, '0');
  return 'remindert-${at.year}${two(at.month)}${two(at.day)}-${two(at.hour)}${two(at.minute)}.json.gz';
}

class DriveBackup {
  DriveBackup(this.http, this.token, {this.keep = 7});
  final RawHttp http;

  /// Lấy mã truy cập (null = chưa đăng nhập / chưa cấp quyền).
  final Future<String?> Function() token;
  final int keep;

  static final _api = Uri.parse('https://www.googleapis.com/drive/v3/files');
  static final _upload = Uri.parse('https://www.googleapis.com/upload/drive/v3/files');

  Future<Map<String, String>> _auth() async {
    final t = await token();
    if (t == null || t.isEmpty) throw const DriveError('Cần đăng nhập Google và cho phép lưu vào Drive.', status: 401);
    return {'Authorization': 'Bearer $t'};
  }

  Never _fail(RawReply r, String what) {
    var msg = r.text;
    try {
      final j = jsonDecode(msg);
      if (j is Map && j['error'] is Map) msg = '${(j['error'] as Map)['message']}';
    } catch (_) {}
    if (r.status == 401) throw DriveError('Phiên Google đã hết hạn. Đăng nhập lại rồi thử lần nữa.', status: 401);
    if (r.status == 403) {
      throw DriveError(
          msg.contains('storageQuota') || msg.toLowerCase().contains('quota')
              ? 'Google Drive đã đầy dung lượng.'
              : 'Google từ chối $what ($msg). Kiểm tra đã bật Google Drive API trong Google Cloud.',
          status: 403);
    }
    throw DriveError('Không $what được (lỗi ${r.status}): $msg', status: r.status);
  }

  /// Các bản sao lưu trên Drive, mới nhất trước.
  Future<List<DriveFile>> list() async {
    final r = await http.send('GET', _api.replace(queryParameters: {
      'spaces': 'appDataFolder',
      'fields': 'files(id,name,modifiedTime,size)',
      'orderBy': 'modifiedTime desc',
      'pageSize': '100',
    }), headers: await _auth());
    if (!r.ok) _fail(r, 'đọc danh sách bản sao lưu');
    final files = (jsonDecode(r.text) as Map)['files'] as List? ?? const [];
    final out = <DriveFile>[];
    for (final f in files.whereType<Map>()) {
      final name = '${f['name']}';
      if (!_nameRe.hasMatch(name)) continue;
      out.add(DriveFile(
        id: '${f['id']}',
        name: name,
        modified: DateTime.tryParse('${f['modifiedTime']}')?.toLocal() ?? DateTime(2000),
        size: int.tryParse('${f['size'] ?? 0}') ?? 0,
      ));
    }
    out.sort((a, b) => b.modified.compareTo(a.modified));
    return out;
  }

  /// Tải lên một bản (dữ liệu JSON), rồi xoá bớt bản cũ. Trả về tệp vừa tạo.
  Future<DriveFile> upload(Map<String, dynamic> data, DateTime at) async {
    final gz = gzip.encode(utf8.encode(jsonEncode(data)));
    final name = driveBackupName(at);
    const boundary = 'remindert_backup_boundary_7d1';
    final meta = jsonEncode({
      'name': name,
      'parents': ['appDataFolder'],
      'mimeType': 'application/gzip',
    });
    final body = <int>[
      ...utf8.encode('--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'),
      ...utf8.encode('--$boundary\r\nContent-Type: application/gzip\r\n\r\n'),
      ...gz,
      ...utf8.encode('\r\n--$boundary--\r\n'),
    ];
    final r = await http.send(
      'POST',
      _upload.replace(queryParameters: {'uploadType': 'multipart', 'fields': 'id,name,modifiedTime,size'}),
      headers: {...await _auth(), 'Content-Type': 'multipart/related; boundary=$boundary'},
      body: body,
    );
    if (!r.ok) _fail(r, 'tải bản sao lưu lên Drive');
    final j = jsonDecode(r.text) as Map;
    final file = DriveFile(
      id: '${j['id']}',
      name: name,
      modified: DateTime.tryParse('${j['modifiedTime']}')?.toLocal() ?? at,
      size: int.tryParse('${j['size'] ?? gz.length}') ?? gz.length,
    );
    // Giữ [keep] bản mới nhất; lỗi khi xoá bản cũ không làm hỏng lần sao lưu này.
    try {
      final all = await list();
      for (final old in all.skip(keep)) {
        await http.send('DELETE', _api.replace(path: '${_api.path}/${old.id}'), headers: await _auth());
      }
    } catch (_) {}
    return file;
  }

  /// Tải một bản về và giải nén thành dữ liệu sao lưu.
  Future<Map<String, dynamic>> download(DriveFile f) async {
    final r = await http.send('GET', _api.replace(path: '${_api.path}/${f.id}', queryParameters: {'alt': 'media'}),
        headers: await _auth());
    if (!r.ok) _fail(r, 'tải bản sao lưu về');
    try {
      final j = jsonDecode(utf8.decode(gzip.decode(r.body)));
      if (j is! Map<String, dynamic>) throw const FormatException();
      return j;
    } catch (_) {
      throw const DriveError('Bản sao lưu trên Drive bị hỏng hoặc không phải của ReminderT.');
    }
  }
}
