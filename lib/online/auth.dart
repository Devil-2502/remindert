import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'config.dart';
import 'http.dart';

/// Nơi giữ phiên đăng nhập. Mặc định là kho bảo mật của hệ điều hành.
abstract class SessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureSessionStore implements SessionStore {
  const SecureSessionStore();
  static const _key = 'online_session_v1';
  FlutterSecureStorage get _s => const FlutterSecureStorage();
  @override
  Future<String?> read() => _s.read(key: _key);
  @override
  Future<void> write(String value) => _s.write(key: _key, value: value);
  @override
  Future<void> clear() => _s.delete(key: _key);
}

class MemorySessionStore implements SessionStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String v) async => value = v;
  @override
  Future<void> clear() async => value = null;
}

class OnlineSession {
  const OnlineSession({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    required this.userId,
    required this.email,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
  final String userId;
  final String email;

  factory OnlineSession.fromAuth(Map<String, dynamic> j, DateTime now) {
    final user = (j['user'] as Map?) ?? const {};
    return OnlineSession(
      accessToken: j['access_token'] as String,
      refreshToken: j['refresh_token'] as String,
      expiresAt: now.add(Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 3600)),
      userId: '${user['id'] ?? ''}',
      email: '${user['email'] ?? ''}',
    );
  }

  Map<String, Object> toJson() => {
    'a': accessToken,
    'r': refreshToken,
    'e': expiresAt.millisecondsSinceEpoch,
    'u': userId,
    'm': email,
  };

  static OnlineSession? tryParse(String? s) {
    if (s == null || s.isEmpty) return null;
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      return OnlineSession(
        accessToken: j['a'] as String,
        refreshToken: j['r'] as String,
        expiresAt: DateTime.fromMillisecondsSinceEpoch(j['e'] as int),
        userId: j['u'] as String,
        email: j['m'] as String,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Đăng nhập bằng email + mật khẩu qua Supabase Auth (GoTrue REST).
/// 5.4: thêm đăng nhập bằng Google (ID token), xem docs/GOOGLE.md.
class OnlineAuth {
  OnlineAuth(this.config, {JsonHttp? http, SessionStore? store, DateTime Function()? clock})
    : http = http ?? IoJsonHttp(),
      store = store ?? const SecureSessionStore(),
      clock = clock ?? DateTime.now;

  final OnlineConfig config;
  final JsonHttp http;
  final SessionStore store;
  final DateTime Function() clock;

  OnlineSession? _session;
  OnlineSession? get session => _session;
  bool get signedIn => _session != null;

  Map<String, String> get _h => {'apikey': config.anonKey};

  Future<OnlineSession?> restore() async => _session ??= OnlineSession.tryParse(await store.read());

  Future<void> _save(Object? json) async {
    _session = OnlineSession.fromAuth((json as Map).cast<String, dynamic>(), clock());
    await store.write(jsonEncode(_session!.toJson()));
  }

  Future<void> signIn(String email, String password) async {
    final r = await http.send(
      'POST',
      config.api('/auth/v1/token', {'grant_type': 'password'}),
      headers: _h,
      body: {'email': email.trim(), 'password': password},
    );
    await _save(r.orThrow());
  }

  /// 5.4: đăng nhập bằng mã nhận dạng (ID token) của Google lấy từ máy.
  /// Supabase cần bật nhà cung cấp Google và thêm Web Client ID vào
  /// "Authorized Client IDs" (xem docs/GOOGLE.md).
  Future<void> signInWithIdToken(String provider, String idToken) async {
    final r = await http.send(
      'POST',
      config.api('/auth/v1/token', {'grant_type': 'id_token'}),
      headers: _h,
      body: {'provider': provider, 'id_token': idToken},
    );
    await _save(r.orThrow());
  }

  /// Trả về true nếu đã đăng nhập luôn, false nếu cần xác nhận email trước.
  Future<bool> signUp(String email, String password) async {
    final r = await http.send(
      'POST',
      config.api('/auth/v1/signup'),
      headers: _h,
      body: {'email': email.trim(), 'password': password},
    );
    final j = r.orThrow();
    if (j is Map && j['access_token'] != null) {
      await _save(j);
      return true;
    }
    return false;
  }

  /// Mã truy cập còn hạn; tự làm mới khi sắp hết hạn.
  Future<String> accessToken() async {
    final s = await restore();
    if (s == null) throw const OnlineError(401, 'Chưa đăng nhập');
    if (s.expiresAt.isAfter(clock().add(const Duration(minutes: 1)))) return s.accessToken;
    final r = await http.send(
      'POST',
      config.api('/auth/v1/token', {'grant_type': 'refresh_token'}),
      headers: _h,
      body: {'refresh_token': s.refreshToken},
    );
    if (r.status == 400 || r.status == 401) {
      await signOut(remote: false);
      throw const OnlineError(401, 'Phiên đăng nhập đã hết, hãy đăng nhập lại');
    }
    await _save(r.orThrow());
    return _session!.accessToken;
  }

  Future<Map<String, String>> authHeaders() async => {..._h, 'Authorization': 'Bearer ${await accessToken()}'};

  Future<void> signOut({bool remote = true}) async {
    final s = _session;
    if (remote && s != null) {
      try {
        await http.send(
          'POST',
          config.api('/auth/v1/logout'),
          headers: {..._h, 'Authorization': 'Bearer ${s.accessToken}'},
        );
      } catch (_) {}
    }
    _session = null;
    await store.clear();
  }
}
