import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Lỗi khi không có mạng hoặc máy chủ không trả lời.
class OfflineException implements Exception {
  const OfflineException([this.detail = '']);
  final String detail;
  @override
  String toString() => 'Không có kết nối mạng${detail.isEmpty ? '' : ' ($detail)'}';
}

/// Lỗi máy chủ trả về (mã HTTP khác 2xx).
class OnlineError implements Exception {
  const OnlineError(this.status, this.message);
  final int status;
  final String message;
  bool get unauthorized => status == 401;
  @override
  String toString() => 'Máy chủ báo lỗi $status: $message';
}

class HttpReply {
  const HttpReply(this.status, this.body);
  final int status;
  final String body;
  bool get ok => status >= 200 && status < 300;
  Object? get json => body.isEmpty ? null : jsonDecode(body);

  /// Ném [OnlineError] nếu không thành công, kèm thông báo của máy chủ nếu có.
  Object? orThrow() {
    if (ok) return json;
    var msg = body;
    try {
      final j = jsonDecode(body);
      if (j is Map) msg = '${j['msg'] ?? j['message'] ?? j['error_description'] ?? j['error'] ?? body}';
    } catch (_) {}
    throw OnlineError(status, msg);
  }
}

/// Lớp gửi JSON tối giản, tách ra để kiểm thử có thể thay bằng bản giả.
abstract class JsonHttp {
  Future<HttpReply> send(String method, Uri url, {Map<String, String> headers = const {}, Object? body});
}

class IoJsonHttp implements JsonHttp {
  IoJsonHttp({this.timeout = const Duration(seconds: 25)});
  final Duration timeout;
  final _client = HttpClient()..connectionTimeout = const Duration(seconds: 10);

  @override
  Future<HttpReply> send(String method, Uri url, {Map<String, String> headers = const {}, Object? body}) async {
    try {
      final req = await _client.openUrl(method, url);
      headers.forEach(req.headers.set);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.add(utf8.encode(jsonEncode(body)));
      }
      final res = await req.close().timeout(timeout);
      final text = await res.transform(utf8.decoder).join().timeout(timeout);
      return HttpReply(res.statusCode, text);
    } on SocketException catch (e) {
      throw OfflineException(e.message);
    } on TimeoutException {
      throw const OfflineException('quá thời gian chờ');
    } on HandshakeException catch (e) {
      throw OfflineException(e.message);
    }
  }
}
