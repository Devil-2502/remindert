import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import '../data/database.dart';
import 'ai.dart';
import 'auth.dart';
import 'config.dart';
import 'http.dart';
import 'remote.dart';
import 'sharing.dart';
import 'sync.dart';

/// Câu báo lỗi dễ hiểu cho người dùng.
String onlineErrorText(Object e) {
  if (e is OfflineException) return 'Không có mạng. Thay đổi vẫn nằm trên máy và sẽ gửi khi có mạng.';
  if (e is OnlineError) {
    final m = e.message.toLowerCase();
    if (e.unauthorized || m.contains('jwt')) return 'Phiên đăng nhập đã hết, hãy đăng nhập lại.';
    if (m.contains('invalid login') || m.contains('invalid_credentials')) return 'Sai email hoặc mật khẩu.';
    if (m.contains('email not confirmed')) return 'Email chưa được xác nhận. Hãy mở thư xác nhận rồi thử lại.';
    if (m.contains('already registered')) return 'Email này đã có tài khoản. Hãy đăng nhập.';
    if (m.contains('password')) return 'Mật khẩu cần ít nhất 6 ký tự.';
    if (m.contains('invite')) return 'Mã mời không đúng hoặc đã hết hạn (7 ngày).';
    if (e.status == 429) return 'Máy chủ đang bận, thử lại sau ít phút.';
    return 'Máy chủ báo lỗi (${e.status}). Thử lại sau.';
  }
  return 'Có lỗi: $e';
}

/// Điều phối phần trực tuyến. Chỉ được tạo khi đã cấu hình máy chủ.
class OnlineService extends ChangeNotifier {
  OnlineService(
    this.config, {
    JsonHttp? http,
    SessionStore? store,
    RemoteStore? remote,
    Future<Database> Function()? openDb,
  }) : _openDb = openDb ?? (() => AppDatabase.instance.db) {
    auth = OnlineAuth(config, http: http, store: store);
    this.remote = remote ?? SupabaseRemote(config, auth);
    sharing = SharingApi(config, auth);
    ai = AiBreakdown(config, auth);
  }

  final OnlineConfig config;
  final Future<Database> Function() _openDb;
  late final OnlineAuth auth;
  late final RemoteStore remote;
  late final SharingApi sharing;
  late final AiBreakdown ai;

  /// Gọi khi đồng bộ đã đổi dữ liệu trên máy (để giao diện đọc lại).
  Future<void> Function()? onDataChanged;

  bool syncOn = false;
  bool aiConsent = false;
  String displayName = '';
  bool syncing = false;
  DateTime? lastSyncAt;
  String? lastError;
  SyncReport? lastReport;
  int conflictCount = 0;
  Timer? _debounce;

  bool get signedIn => auth.signedIn;
  String get email => auth.session?.email ?? '';
  bool get aiAvailable => config.hasAi && signedIn;

  Future<String?> _get(Database db, String k) async {
    final r = await db.query('settings', where: 'key = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['value'] as String?;
  }

  Future<void> _set(String k, String v) async {
    try {
      await (await _openDb()).insert('settings', {'key': k, 'value': v}, conflictAlgorithm: ConflictAlgorithm.replace);
    } catch (e) {
      debugPrint('Không lưu được cài đặt $k: $e');
    }
  }

  Future<void> init() async {
    final db = await _openDb();
    await ensureSyncTables(db);
    try {
      await auth.restore();
    } catch (_) {}
    syncOn = await _get(db, 'sync_on') == '1';
    aiConsent = await _get(db, 'ai_consent') == '1';
    displayName = await _get(db, 'online_name') ?? '';
    lastSyncAt = DateTime.tryParse(await _get(db, 'sync_at') ?? '');
    conflictCount = (await db.query('sync_conflicts')).length;
    notifyListeners();
    if (signedIn && syncOn) unawaited(syncNow());
  }

  Future<void> signIn(String email, String password) async {
    await auth.signIn(email, password);
    if (displayName.isEmpty) await setDisplayName(email.split('@').first);
    notifyListeners();
  }

  /// 5.4: đăng nhập bằng tài khoản Google đã chọn trên máy.
  Future<void> signInWithGoogle(String idToken, {required String email, String? name}) async {
    await auth.signInWithIdToken('google', idToken);
    if (displayName.isEmpty) await setDisplayName((name?.trim().isNotEmpty ?? false) ? name!.trim() : email.split('@').first);
    notifyListeners();
  }

  Future<bool> signUp(String email, String password) async {
    final ok = await auth.signUp(email, password);
    if (ok && displayName.isEmpty) await setDisplayName(email.split('@').first);
    notifyListeners();
    return ok;
  }

  /// Đăng xuất: dữ liệu trên máy giữ nguyên, chỉ quên trạng thái đồng bộ.
  Future<void> signOut() async {
    _debounce?.cancel();
    await auth.signOut();
    syncOn = false;
    await _set('sync_on', '0');
    await resetSyncState(await _openDb());
    conflictCount = 0;
    lastError = null;
    notifyListeners();
    await onDataChanged?.call();
  }

  Future<void> setDisplayName(String v) async {
    displayName = v.trim();
    await _set('online_name', displayName);
    notifyListeners();
  }

  Future<void> setAiConsent(bool v) async {
    aiConsent = v;
    await _set('ai_consent', v ? '1' : '0');
    notifyListeners();
  }

  Future<void> setSyncOn(bool v) async {
    syncOn = v;
    await _set('sync_on', v ? '1' : '0');
    notifyListeners();
    if (v) await syncNow();
  }

  /// Gọi sau mỗi thay đổi trên máy: gom lại, đồng bộ sau 15 giây.
  void scheduleSync() {
    if (!signedIn || !syncOn) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 15), () => unawaited(syncNow()));
  }

  Future<SyncReport?> syncNow() async {
    if (!signedIn || !syncOn || syncing) return null;
    syncing = true;
    lastError = null;
    notifyListeners();
    final db = await _openDb();
    try {
      try {
        final before = {for (final r in await db.query('shared_lists')) r['list_uid'] as String: r['role'] as String};
        final now = await sharing.myShares();
        await saveShares(db, now);
        // Bị gỡ khỏi danh sách hoặc chủ ngừng chia sẻ: giữ bản sao riêng trên máy.
        for (final e in before.entries) {
          if (e.value != 'owner' && !now.any((s) => s.listUid == e.key)) await detachList(db, e.key);
        }
      } on OnlineError catch (e) {
        if (e.unauthorized) rethrow; // Lược đồ chia sẻ chưa cài thì vẫn đồng bộ được.
      }
      final rep = await SyncEngine(db, remote).sync();
      lastReport = rep;
      lastSyncAt = DateTime.now();
      await _set('sync_at', lastSyncAt!.toIso8601String());
      conflictCount = rep.conflicts;
      if (rep.pulled > 0 || rep.conflicts > 0) await onDataChanged?.call();
      return rep;
    } catch (e) {
      lastError = onlineErrorText(e);
      return null;
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  Future<List<SyncConflict>> conflicts() async => SyncEngine(await _openDb(), remote).conflicts();

  Future<void> resolve(SyncConflict c, ConflictChoice choice) async {
    final e = SyncEngine(await _openDb(), remote);
    await e.resolve(c, choice);
    conflictCount = (await e.conflicts()).length;
    notifyListeners();
    await onDataChanged?.call();
    scheduleSync();
  }

  // ---- Danh sách chia sẻ ----

  String get _name => displayName.isEmpty ? email.split('@').first : displayName;

  /// Bật chia sẻ cho danh sách và tạo link mời.
  Future<String> invite(String listUid, ShareRole role) async {
    await syncNow(); // Danh sách phải có trên máy chủ trước.
    await sharing.share(listUid, _name);
    final link = await sharing.invite(listUid, role);
    await saveShares(await _openDb(), await sharing.myShares());
    await onDataChanged?.call();
    return link;
  }

  /// Tham gia bằng link/mã mời. Trả về quyền được cấp.
  Future<ShareRole> join(String text) async {
    final token = parseInvite(text);
    if (token == null) throw const OnlineError(400, 'invite invalid');
    final (listUid, role) = await sharing.join(token, _name);
    final db = await _openDb();
    await saveShares(db, await sharing.myShares());
    await SyncEngine(db, remote).pullScope(listUid);
    await onDataChanged?.call();
    return role;
  }

  Future<List<ListMember>> members(String listUid) => sharing.members(listUid);

  Future<void> setRole(String listUid, String userId, ShareRole role) => sharing.setRole(listUid, userId, role);

  Future<void> removeMember(String listUid, String userId) => sharing.remove(listUid, userId);

  /// Rời danh sách (chủ: ngừng chia sẻ). Bản trên máy giữ lại thành danh sách riêng
  /// với người được mời; dữ liệu của người khác trên máy chủ không bị đụng tới.
  Future<void> leave(String listUid, {required bool owner}) async {
    await sharing.leave(listUid);
    final db = await _openDb();
    if (owner) {
      await db.delete('shared_lists', where: 'list_uid = ?', whereArgs: [listUid]);
    } else {
      await detachList(db, listUid);
    }
    await onDataChanged?.call();
    scheduleSync();
  }

  Future<void> deleteCloudData() async {
    await sharing.deleteMyCloudData();
    await resetSyncState(await _openDb());
    syncOn = false;
    await _set('sync_on', '0');
    notifyListeners();
    await onDataChanged?.call();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
