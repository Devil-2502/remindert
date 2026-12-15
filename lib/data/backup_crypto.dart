/// Mật khẩu cho file sao lưu (5.5).
///
/// * Người dùng đặt một mật khẩu. Từ mật khẩu sinh khoá 256 bit bằng
///   PBKDF2-HMAC-SHA256 (muối ngẫu nhiên). Chỉ khoá đã sinh được cất trong
///   kho khoá an toàn của máy (để sao lưu tự động lên Drive / thư mục vẫn
///   chạy ngầm); mật khẩu không được lưu.
/// * Bản sao lưu ra ngoài máy (file tự lưu, thư mục sao lưu, Google Drive)
///   được nén gzip rồi mã hoá AES-GCM, bọc trong một JSON nhỏ:
///   `{"format":"remindert-encrypted","v":1,"kdf":"pbkdf2-sha256","iter":…,
///   "salt":…,"exported_at":…,"data":…}`.
/// * Bản tự sao lưu trong máy và bản dự phòng khi khôi phục vẫn để thường,
///   vì chúng nằm trong vùng riêng của app.
/// * Quên mật khẩu thì không mở được các file đã mã hoá. Không có cửa hậu.
library;

import 'dart:convert';
import 'dart:io' show gzip;

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'backup_format.dart';
import 'lock.dart' show VaultCrypto;

const encryptedBackupFormat = 'remindert-encrypted';
const backupPasswordMin = 6;
const _storeKey = 'backup_key_v1';

/// Mật khẩu sai hoặc file đã bị sửa.
class WrongBackupPassword implements Exception {
  const WrongBackupPassword();
  @override
  String toString() => 'Mật khẩu không đúng.';
}

class BackupKey {
  final List<int> key;
  final List<int> salt;
  final int iterations;
  const BackupKey(this.key, this.salt, this.iterations);

  Map<String, Object> toJson() => {'k': base64Encode(key), 's': base64Encode(salt), 'i': iterations};

  static BackupKey? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return BackupKey(base64Decode(j['k'] as String), base64Decode(j['s'] as String), j['i'] as int);
    } catch (_) {
      return null;
    }
  }
}

abstract final class BackupCrypto {
  static const defaultIterations = 120000;

  static bool isEncrypted(Object? decoded) => decoded is Map && decoded['format'] == encryptedBackupFormat;

  static String? checkPassword(String pw) {
    if (pw.trim().length < backupPasswordMin) return 'Mật khẩu cần ít nhất $backupPasswordMin ký tự.';
    return null;
  }

  static Future<BackupKey> derive(String password, {List<int>? salt, int iterations = defaultIterations}) async {
    final s = salt ?? VaultCrypto.randomBytes(16);
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
    final k = await kdf.deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: s);
    return BackupKey(await k.extractBytes(), s, iterations);
  }

  /// Bọc [data] (bản sao lưu thường) thành bản mã hoá.
  static Future<Map<String, Object?>> seal(Map<String, Object?> data, BackupKey k) async {
    final plain = gzip.encode(utf8.encode(jsonEncode(data)));
    return {
      'format': encryptedBackupFormat,
      'v': 1,
      'kdf': 'pbkdf2-sha256',
      'iter': k.iterations,
      'salt': base64Encode(k.salt),
      if (data['exported_at'] != null) 'exported_at': data['exported_at'],
      'data': await VaultCrypto.seal(k.key, plain),
    };
  }

  /// Mở bản mã hoá bằng [password]. Ném [WrongBackupPassword] nếu sai, hoặc
  /// [BackupFormatException] nếu file hỏng.
  static Future<Map<String, dynamic>> open(Map wrapper, String password) async {
    final (salt, iter, _) = _parts(wrapper);
    return openWithKey(wrapper, await derive(password, salt: salt, iterations: iter));
  }

  static (List<int>, int, String) _parts(Map wrapper) {
    final List<int> salt;
    final int iter;
    final String sealed;
    try {
      salt = base64Decode(wrapper['salt'] as String);
      iter = wrapper['iter'] as int;
      sealed = wrapper['data'] as String;
    } catch (_) {
      throw const BackupFormatException('File sao lưu mã hoá bị hỏng hoặc thiếu phần dữ liệu.');
    }
    if ((wrapper['v'] as int? ?? 1) > 1) {
      throw const BackupFormatException('File được tạo bởi phiên bản ReminderT mới hơn. Hãy cập nhật app rồi thử lại.');
    }
    if (iter < 1000 || iter > 5000000) throw const BackupFormatException('File sao lưu mã hoá không hợp lệ.');
    return (salt, iter, sealed);
  }

  /// Mở bằng khoá đã sinh sẵn (cùng muối và số vòng với file).
  static Future<Map<String, dynamic>> openWithKey(Map wrapper, BackupKey k) async {
    final (_, _, sealed) = _parts(wrapper);
    List<int> plain;
    try {
      plain = await VaultCrypto.open(k.key, sealed);
    } on SecretBoxAuthenticationError {
      throw const WrongBackupPassword();
    } catch (_) {
      throw const BackupFormatException('File sao lưu mã hoá bị hỏng.');
    }
    try {
      final j = jsonDecode(utf8.decode(gzip.decode(plain)));
      if (j is! Map<String, dynamic>) throw const FormatException();
      return j;
    } catch (_) {
      throw const BackupFormatException('Giải mã được nhưng nội dung bên trong không đọc được.');
    }
  }
}

/// Nơi cất khoá đã sinh (kho khoá an toàn của máy).
class BackupKeyStore {
  BackupKeyStore({this.secure});
  final FlutterSecureStorage? secure;
  FlutterSecureStorage get _store => secure ?? const FlutterSecureStorage();

  Future<BackupKey?> read() async {
    try {
      final raw = await _store.read(key: _storeKey);
      return raw == null ? null : BackupKey.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> write(BackupKey k) => _store.write(key: _storeKey, value: jsonEncode(k.toJson()));
  Future<void> clear() => _store.delete(key: _storeKey);
}
