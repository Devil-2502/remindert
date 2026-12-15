import 'dart:convert';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/online/auth.dart';
import 'package:app_remind/online/config.dart';
import 'package:app_remind/online/http.dart';
import 'package:app_remind/online/online_service.dart';
import 'package:app_remind/online/remote.dart';
import 'package:app_remind/online/sharing.dart';

const testConfig = OnlineConfig(
  supabaseUrl: 'https://demo.supabase.co',
  anonKey: 'anon-demo',
  aiProxyUrl: 'https://demo.supabase.co/functions/v1/ai-breakdown',
);

/// Máy chủ giả trả lời đăng nhập, danh sách thành viên và AI.
class FakeOnlineHttp implements JsonHttp {
  final calls = <String>[];
  Object? lastBody;
  @override
  Future<HttpReply> send(String method, Uri url, {Map<String, String> headers = const {}, Object? body}) async {
    calls.add('$method ${url.path}');
    lastBody = body;
    if (url.path.endsWith('/token')) {
      return const HttpReply(200,
          '{"access_token":"tok","refresh_token":"r","expires_in":3600,"user":{"id":"u1","email":"lan@example.com"}}');
    }
    if (url.path.endsWith('/list_members')) {
      return HttpReply(200, jsonEncode([
        {'user_id': 'u1', 'display_name': 'Lan', 'role': 'owner'},
        {'user_id': 'u2', 'display_name': 'Minh', 'role': 'editor'},
        {'user_id': 'u3', 'display_name': 'Bà ngoại', 'role': 'viewer'},
      ]));
    }
    if (url.path.endsWith('/ai-breakdown')) {
      return HttpReply(200, jsonEncode({
        'subtasks': [
          {'title': 'Liệt kê các mục cần dọn', 'minutes': 5},
          {'title': 'Dọn bàn học', 'minutes': 15},
        ],
      }));
    }
    return const HttpReply(404, '{"message":"not found"}');
  }
}

/// Gắn dịch vụ trực tuyến giả vào trạng thái mẫu; [signedIn] để giả lập đã đăng nhập.
Future<OnlineService> attachOnline(AppState s, {bool signedIn = false, bool syncOn = true, FakeOnlineHttp? http}) async {
  final store = MemorySessionStore();
  if (signedIn) {
    store.value = jsonEncode(OnlineSession(
      accessToken: 'tok',
      refreshToken: 'r',
      expiresAt: DateTime(2100),
      userId: 'u1',
      email: 'lan@example.com',
    ).toJson());
  }
  final svc = OnlineService(testConfig, http: http ?? FakeOnlineHttp(), store: store, remote: MemoryRemote());
  await svc.auth.restore();
  svc
    ..syncOn = signedIn && syncOn
    ..displayName = signedIn ? 'Lan' : ''
    ..aiConsent = true
    ..lastSyncAt = signedIn ? DateTime(2026, 12, 9, 9, 41) : null;
  s.online = svc;
  return svc;
}

SharedInfo sharedInfo(ShareRole role, {String owner = 'Lan'}) => SharedInfo('list-uid-1', role, owner);
