import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_sign_in/google_sign_in.dart';

/// 5.4: liên kết tài khoản Google (đăng nhập + quyền vùng dữ liệu riêng của
/// app trên Google Drive).
///
/// Mã "Web client ID" đọc lúc biên dịch từ `--dart-define-from-file=env/google.json`
/// (khoá `GOOGLE_SERVER_CLIENT_ID`). Không có thì phần Google bị ẩn, app chạy
/// như cũ. Xem docs/GOOGLE.md.
const googleServerClientId = String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// Quyền duy nhất app xin: thư mục ẩn riêng của app trên Drive (không thấy,
/// không đọc được tệp khác của người dùng).
const driveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';

class GoogleUser {
  const GoogleUser({required this.email, this.name, this.photoUrl});
  final String email;
  final String? name;
  final String? photoUrl;
}

/// Lỗi đăng nhập có lời giải thích cho người dùng.
class GoogleAuthError implements Exception {
  const GoogleAuthError(this.message, {this.canceled = false});
  final String message;
  final bool canceled;
  @override
  String toString() => message;
}

/// Tách ra để kiểm thử dùng bản giả.
abstract class GoogleAuth {
  bool get configured;
  GoogleUser? get user;

  /// Đăng nhập lại im lặng khi mở app (không hiện gì nếu chưa đăng nhập).
  Future<GoogleUser?> restore();

  /// Đăng nhập (hiện bảng chọn tài khoản của Google).
  Future<GoogleUser> signIn();
  Future<void> signOut();

  /// Mã truy cập Drive. [interactive] = được hỏi người dùng cấp quyền (chỉ gọi
  /// khi người dùng vừa bấm nút); false = chỉ lấy nếu đã cấp, không thì null.
  Future<String?> driveToken({bool interactive = false});

  /// Mã định danh (ID token) để đăng nhập máy chủ đồng bộ bằng Google.
  Future<String?> idToken();
}

class PluginGoogleAuth implements GoogleAuth {
  PluginGoogleAuth({this.serverClientId = googleServerClientId});
  final String serverClientId;

  GoogleSignInAccount? _account;
  Future<void>? _init;

  @override
  bool get configured => serverClientId.isNotEmpty;

  @override
  GoogleUser? get user => _account == null
      ? null
      : GoogleUser(email: _account!.email, name: _account!.displayName, photoUrl: _account!.photoUrl);

  Future<void> _ensureInit() => _init ??= GoogleSignIn.instance.initialize(serverClientId: serverClientId);

  @override
  Future<GoogleUser?> restore() async {
    if (!configured) return null;
    try {
      await _ensureInit();
      _account = await GoogleSignIn.instance.attemptLightweightAuthentication();
    } catch (e) {
      debugPrint('Không đăng nhập lại Google được: $e');
    }
    return user;
  }

  @override
  Future<GoogleUser> signIn() async {
    if (!configured) throw const GoogleAuthError('Bản app này chưa được cấu hình đăng nhập Google.');
    try {
      await _ensureInit();
      _account = await GoogleSignIn.instance.authenticate(scopeHint: const [driveAppDataScope]);
      return user!;
    } on GoogleSignInException catch (e) {
      throw _explain(e);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _ensureInit();
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {}
    }
    _account = null;
  }

  @override
  Future<String?> driveToken({bool interactive = false}) async {
    final a = _account;
    if (a == null) return null;
    try {
      final got = await a.authorizationClient.authorizationForScopes(const [driveAppDataScope]);
      if (got != null) return got.accessToken;
      if (!interactive) return null;
      return (await a.authorizationClient.authorizeScopes(const [driveAppDataScope])).accessToken;
    } on GoogleSignInException catch (e) {
      if (!interactive) return null;
      throw _explain(e);
    }
  }

  @override
  Future<String?> idToken() async => _account?.authentication.idToken;

  GoogleAuthError _explain(GoogleSignInException e) => switch (e.code) {
        GoogleSignInExceptionCode.canceled => const GoogleAuthError(
            'Đã huỷ đăng nhập. Nếu bạn đã chọn tài khoản mà vẫn thấy dòng này, cấu hình Google Cloud có thể chưa đúng '
            '(mã SHA-1 hoặc tên gói). Xem docs/GOOGLE.md.',
            canceled: true),
        GoogleSignInExceptionCode.clientConfigurationError || GoogleSignInExceptionCode.providerConfigurationError =>
          const GoogleAuthError('Cấu hình Google Cloud chưa đúng (Client ID, SHA-1 hoặc tên gói). Xem docs/GOOGLE.md.'),
        GoogleSignInExceptionCode.uiUnavailable => const GoogleAuthError('Máy chưa có Dịch vụ Google Play hoặc chưa thêm tài khoản Google.'),
        _ => GoogleAuthError('Không đăng nhập Google được: ${e.description ?? e.code.name}'),
      };
}
