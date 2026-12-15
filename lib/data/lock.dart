/// Khoá app và ghi chú bí mật.
///
/// * Mã PIN 4–6 số. Từ PIN sinh khoá phụ (PBKDF2-HMAC-SHA256, muối ngẫu nhiên)
///   để bọc một khoá dữ liệu ngẫu nhiên 256 bit (AES-GCM). Chỉ khoá đã bọc
///   được lưu trên máy; PIN không được lưu.
/// * Ghi chú bí mật được mã hoá bằng khoá dữ liệu (AES-GCM 256). Sao lưu giữ
///   nguyên dạng mã hoá cùng khoá đã bọc, nên khôi phục cần đúng PIN cũ.
/// * Vân tay / khuôn mặt: sau khi nhập đúng PIN, khoá dữ liệu được cất trong
///   kho khoá an toàn của hệ điều hành (Android Keystore) và chỉ lấy ra sau
///   khi xác thực sinh trắc học thành công.
/// * Quên PIN: không có cửa hậu. Cách duy nhất là xoá khoá và mọi ghi chú bí
///   mật (người dùng được giải thích rõ trước khi làm).
library;

import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'database.dart';
import 'platform_bridge.dart';

/// Thời gian chờ trước khi khoá lại (giây). 0 = khoá ngay khi rời app.
const lockTimeouts = [0, 30, 60, 300, 900];
String lockTimeoutLabel(int s) => switch (s) {
      0 => 'Ngay khi rời app',
      30 => 'Sau 30 giây',
      60 => 'Sau 1 phút',
      300 => 'Sau 5 phút',
      _ => 'Sau 15 phút',
    };

bool isValidPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

/// Phần mã hoá thuần (dễ kiểm thử, không phụ thuộc nền tảng).
abstract final class VaultCrypto {
  static final _aes = AesGcm.with256bits();
  static final _rnd = Random.secure();

  static List<int> randomBytes(int n) => List<int>.generate(n, (_) => _rnd.nextInt(256));

  static Future<List<int>> deriveKek(String pin, List<int> salt, int iterations) async {
    final kdf = Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: iterations, bits: 256);
    final k = await kdf.deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
    return k.extractBytes();
  }

  static Future<String> seal(List<int> key, List<int> plain) async {
    final box = await _aes.encrypt(plain, secretKey: SecretKey(key), nonce: _aes.newNonce());
    return base64Encode(box.concatenation());
  }

  /// Mở hộp; ném [SecretBoxAuthenticationError] nếu sai khoá hoặc dữ liệu bị sửa.
  static Future<List<int>> open(List<int> key, String sealed) async {
    final box = SecretBox.fromConcatenation(base64Decode(sealed), nonceLength: 12, macLength: 16);
    return _aes.decrypt(box, secretKey: SecretKey(key));
  }

  static Future<String> encryptText(List<int> dek, String text) => seal(dek, utf8.encode(text));
  static Future<String> decryptText(List<int> dek, String sealed) async => utf8.decode(await open(dek, sealed));
}

/// Thông tin khoá lưu trên máy (và trong file sao lưu).
class VaultRecord {
  final String salt; // base64
  final int iterations;
  final String wrapped; // khoá dữ liệu đã bọc bằng khoá từ PIN
  final String check; // Một dòng mẫu mã hoá bằng khoá dữ liệu (kiểm tra khoá từ vân tay).
  const VaultRecord(this.salt, this.iterations, this.wrapped, this.check);

  Map<String, Object> toJson() => {'salt': salt, 'iter': iterations, 'wrapped': wrapped, 'check': check};
  static VaultRecord? fromJson(Object? j) {
    if (j is! Map) return null;
    final s = j['salt'], i = j['iter'], w = j['wrapped'], c = j['check'];
    if (s is! String || i is! int || w is! String || c is! String || i < 1000) return null;
    return VaultRecord(s, i, w, c);
  }
}

/// Điều khiển khoá app. Trạng thái nằm trong bảng settings (theo máy).
class LockController extends ChangeNotifier {
  LockController({AppDatabase? db, this.iterations = 120000, FlutterSecureStorage? secure, LocalAuthentication? auth})
      // ignore: prefer_initializing_formals
      : _db = db ?? AppDatabase.instance, _secure = secure, _auth = auth;

  final AppDatabase _db;
  final int iterations;
  final FlutterSecureStorage? _secure;
  final LocalAuthentication? _auth;
  FlutterSecureStorage get _store => _secure ?? const FlutterSecureStorage();
  LocalAuthentication get _la => _auth ?? LocalAuthentication();

  static const _bioKey = 'remindert_dek';

  VaultRecord? record;
  bool appLock = false; // Khoá cả app khi mở (khác với chỉ có ghi chú bí mật).
  bool biometric = false;
  int timeoutSec = 60;
  int fails = 0;
  DateTime? lockedUntil; // Sau nhiều lần nhập sai.
  bool biometricAvailable = false;

  List<int>? _dek; // Chỉ nằm trong bộ nhớ khi đã mở khoá.
  DateTime? _leftAt;
  bool _locked = true;

  bool get hasPin => record != null;
  bool get unlocked => _dek != null;
  /// Cần hiện màn khoá che toàn app.
  bool get showLockScreen => appLock && hasPin && _locked;

  DateTime Function() clock = DateTime.now;

  Future<void> load() async {
    final s = await _db.getAllSettings();
    record = VaultRecord.fromJson(s['vault'] == null ? null : jsonDecode(s['vault']!));
    appLock = s['lock_app'] == '1' && record != null;
    biometric = s['lock_bio'] == '1';
    timeoutSec = int.tryParse(s['lock_timeout'] ?? '') ?? 60;
    fails = int.tryParse(s['lock_fails'] ?? '') ?? 0;
    final until = int.tryParse(s['lock_until'] ?? '');
    lockedUntil = until == null ? null : DateTime.fromMillisecondsSinceEpoch(until);
    try {
      // Chỉ bật sinh trắc học trên Android 9+ (BiometricPrompt ổn định).
      final sdk = await PlatformBridge.instance.sdkInt();
      biometricAvailable = sdk >= 28 && await _la.isDeviceSupported() && await _la.canCheckBiometrics;
    } catch (_) {
      biometricAvailable = false;
    }
    notifyListeners();
  }

  /// Còn bao lâu nữa mới được thử lại (sau nhiều lần sai).
  Duration? get waitLeft {
    final u = lockedUntil;
    if (u == null) return null;
    final d = u.difference(clock());
    return d.isNegative ? null : d;
  }

  /// Đặt PIN lần đầu (hoặc đổi PIN khi đã mở khoá). Khoá dữ liệu giữ nguyên
  /// khi đổi PIN, nên ghi chú bí mật không phải mã hoá lại.
  Future<void> setPin(String pin) async {
    if (!isValidPin(pin)) throw ArgumentError('PIN cần 4–6 chữ số');
    if (hasPin && !unlocked) throw StateError('Cần mở khoá trước khi đổi PIN');
    final dek = _dek ?? VaultCrypto.randomBytes(32);
    final salt = VaultCrypto.randomBytes(16);
    final kek = await VaultCrypto.deriveKek(pin, salt, iterations);
    final rec = VaultRecord(base64Encode(salt), iterations, await VaultCrypto.seal(kek, dek),
        await VaultCrypto.encryptText(dek, 'remindert'));
    await _db.setSetting('vault', jsonEncode(rec.toJson()));
    record = rec;
    _dek = dek;
    _locked = false;
    if (biometric) await _storeBio();
    notifyListeners();
  }

  /// Mở bằng PIN. Sai nhiều lần thì phải chờ (tăng dần), dữ liệu không lộ.
  Future<bool> unlockWithPin(String pin) async {
    final rec = record;
    if (rec == null) return false;
    if (waitLeft != null) return false;
    try {
      final kek = await VaultCrypto.deriveKek(pin, base64Decode(rec.salt), rec.iterations);
      _dek = await VaultCrypto.open(kek, rec.wrapped);
      _locked = false;
      fails = 0;
      lockedUntil = null;
      await _db.setSetting('lock_fails', '0');
      await _db.deleteSetting('lock_until');
      if (biometric) await _storeBio();
      notifyListeners();
      return true;
    } on SecretBoxAuthenticationError {
      fails++;
      await _db.setSetting('lock_fails', '$fails');
      if (fails >= 5) {
        // 5 lần sai: chờ 30 giây, mỗi lần sai thêm gấp đôi (tối đa 30 phút).
        final wait = Duration(seconds: (30 * pow(2, fails - 5)).clamp(30, 1800).toInt());
        lockedUntil = clock().add(wait);
        await _db.setSetting('lock_until', '${lockedUntil!.millisecondsSinceEpoch}');
      }
      notifyListeners();
      return false;
    }
  }

  /// Mở bằng vân tay / khuôn mặt (nếu đã bật).
  Future<bool> unlockWithBiometric() async {
    if (!biometric || !biometricAvailable || !hasPin) return false;
    try {
      final ok = await _la.authenticate(
        localizedReason: 'Mở khoá ReminderT',
        biometricOnly: true,
      );
      if (!ok) return false;
      final b64 = await _store.read(key: _bioKey);
      if (b64 == null) return false;
      final dek = base64Decode(b64);
      // Khoá cất trong kho phải khớp khoá hiện tại (ví dụ sau khi khôi phục sao lưu).
      if (await VaultCrypto.decryptText(dek, record!.check) != 'remindert') return false;
      _dek = dek;
      _locked = false;
      notifyListeners();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _storeBio() async {
    final d = _dek;
    if (d == null) return;
    try {
      await _store.write(key: _bioKey, value: base64Encode(d));
    } catch (_) {}
  }

  Future<void> setBiometric(bool v) async {
    biometric = v;
    await _db.setSetting('lock_bio', v ? '1' : '0');
    if (v) {
      await _storeBio();
    } else {
      try {
        await _store.delete(key: _bioKey);
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> setAppLock(bool v) async {
    if (v && !hasPin) throw StateError('Cần đặt PIN trước');
    appLock = v;
    await _db.setSetting('lock_app', v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setTimeout(int sec) async {
    timeoutSec = sec;
    await _db.setSetting('lock_timeout', '$sec');
    notifyListeners();
  }

  /// Khoá ngay (xoá khoá dữ liệu khỏi bộ nhớ).
  void lockNow() {
    _dek = null;
    _locked = true;
    notifyListeners();
  }

  void onPaused() => _leftAt = clock();

  void onResumed() {
    final left = _leftAt;
    _leftAt = null;
    if (left == null || !hasPin) return;
    if (clock().difference(left).inSeconds >= timeoutSec) lockNow();
  }

  Future<String> encrypt(String text) async {
    final d = _dek;
    if (d == null) throw StateError('Đang khoá');
    return VaultCrypto.encryptText(d, text);
  }

  Future<String> decrypt(String sealed) async {
    final d = _dek;
    if (d == null) throw StateError('Đang khoá');
    return VaultCrypto.decryptText(d, sealed);
  }

  /// Quên PIN: xoá khoá, tắt khoá app và XOÁ mọi ghi chú bí mật (không thể
  /// đọc lại nếu không có PIN). Trả về số ghi chú đã xoá.
  Future<int> resetForgotPin() async {
    final d = await _db.db;
    final n = await d.delete('notes', where: 'secret = 1');
    for (final k in ['vault', 'lock_app', 'lock_bio', 'lock_fails', 'lock_until']) {
      await _db.deleteSetting(k);
    }
    try {
      await _store.delete(key: _bioKey);
    } catch (_) {}
    record = null;
    appLock = false;
    biometric = false;
    fails = 0;
    lockedUntil = null;
    _dek = null;
    _locked = true;
    notifyListeners();
    return n;
  }

  /// Sau khi khôi phục file có khoá riêng: dùng khoá trong file (cần PIN cũ).
  Future<void> adoptRecord(VaultRecord rec) async {
    await _db.setSetting('vault', jsonEncode(rec.toJson()));
    record = rec;
    lockNow();
  }
}
