import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import '../app_state.dart';
import 'models.dart';
import 'notifications.dart';
import 'planner_models.dart';
import '../ui/widget_colors.dart';

/// Kênh nói chuyện với phần Android: widget màn hình chính và menu Chia sẻ.
/// Trên nền tảng chưa hỗ trợ (iOS, máy tính, kiểm thử) mọi lời gọi đều
/// lặng lẽ bỏ qua.
class PlatformBridge {
  PlatformBridge._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') {
        final t = parseLaunch(call.arguments as String?);
        if (t != null) _targets.add(t);
      }
      return null;
    });
  }
  static final PlatformBridge instance = PlatformBridge._();

  static const _channel = MethodChannel('remindert/platform');
  final _targets = StreamController<OpenTarget>.broadcast();
  Stream<OpenTarget> get targets => _targets.stream;

  /// Nơi cần mở khi app được mở từ widget hoặc menu Chia sẻ.
  Future<OpenTarget?> initialTarget() async {
    try {
      return parseLaunch(await _channel.invokeMethod<String>('initialTarget'));
    } catch (_) {
      return null; // Nền tảng chưa hỗ trợ.
    }
  }

  Future<T?> _call<T>(String method, [Object? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    }
  }

  /// 5.1: chọn thư mục để chép bản sao lưu tự động (null nếu huỷ / không hỗ trợ).
  Future<String?> pickBackupFolder() => _call<String>('pickBackupFolder');

  /// Tên thư mục đã chọn; null nếu app đã mất quyền vào thư mục đó.
  Future<String?> backupFolderLabel(String uri) => _call<String>('backupFolderLabel', {'uri': uri});

  /// Chép một bản sao lưu ra thư mục đã chọn, giữ [keep] bản mới nhất. Ném lỗi nếu không ghi được.
  Future<void> writeBackupToFolder(String uri, String name, List<int> bytes, {int keep = 4}) async {
    final r = await _call<String>('writeBackupToFolder', {'uri': uri, 'name': name, 'bytes': Uint8List.fromList(bytes), 'keep': keep});
    if (r == null) throw UnsupportedError('Máy này chưa hỗ trợ chép ra thư mục');
  }

  /// 5.1: mở bảng Chia sẻ của hệ thống với một ảnh PNG. Trả về false nếu
  /// nền tảng không hỗ trợ (ví dụ khi kiểm thử).
  Future<bool> shareImage(List<int> png, {String name = 'share.png', String? text}) async {
    final ok = await _call<bool>('shareImage', {'bytes': Uint8List.fromList(png), 'name': name, 'text': text});
    return ok ?? false;
  }

  /// 5.4: mở tệp bằng app phù hợp trên máy. false nếu không có app nào mở được.
  Future<bool> viewFile(String path, {required String name, String? mime}) async =>
      await _call<bool>('viewFile', {'path': path, 'name': name, 'mime': mime}) ?? false;

  /// 5.4: gửi tệp (PDF, .ics, đính kèm) qua bảng Chia sẻ.
  Future<bool> shareFile(String path, {required String name, String? mime, String? text}) async =>
      await _call<bool>('shareFile', {'path': path, 'name': name, 'mime': mime, 'text': text}) ?? false;

  /// 5.4: quyền theo tên ngắn: 'mic' (ghi âm), 'bluetooth' (nhắc khi nối Bluetooth).
  Future<bool> hasPermission(String name) async => await _call<bool>('hasPermission', {'name': name}) ?? false;
  Future<bool> requestPermission(String name) async => await _call<bool>('requestPermission', {'name': name}) ?? false;

  /// 5.4: ghi âm vào [path] (.m4a). false nếu không mở được micro.
  Future<bool> audioStart(String path) async => await _call<bool>('audioStart', {'path': path}) ?? false;
  Future<int> audioElapsed() async => await _call<int>('audioElapsed') ?? 0;

  /// Dừng ghi; trả về thời lượng (ms) hoặc null nếu bản ghi hỏng / quá ngắn.
  Future<int?> audioStop() => _call<int>('audioStop');
  Future<void> audioCancel() => _call<bool>('audioCancel');
  Future<bool> playStart(String path) async => await _call<bool>('playStart', {'path': path}) ?? false;
  Future<void> playStop() => _call<bool>('playStop');

  /// (đang phát, vị trí ms, độ dài ms, đường dẫn đang phát).
  Future<({bool playing, int pos, int dur, String? path})> playState() async {
    final m = await _call<Map<Object?, Object?>>('playState');
    return (
      playing: m?['playing'] == true,
      pos: (m?['pos'] as num?)?.toInt() ?? 0,
      dur: (m?['dur'] as num?)?.toInt() ?? 0,
      path: m?['path'] as String?,
    );
  }

  /// 5.4: báo phần Android cần theo dõi gì cho nhắc theo ngữ cảnh.
  Future<void> contextWatch({required bool charge, required List<String> bluetooth}) =>
      _call<bool>('contextWatch', {'charge': charge, 'bluetooth': bluetooth});

  /// 5.4: thiết bị Bluetooth đã ghép đôi (null nếu chưa có quyền / không hỗ trợ).
  Future<List<({String address, String name})>?> bluetoothDevices() async {
    final rows = await _call<List<Object?>>('bluetoothDevices');
    if (rows == null) return null;
    return [
      for (final r in rows)
        if (r is Map && r['address'] is String) (address: r['address'] as String, name: '${r['name'] ?? ''}'),
    ];
  }

  /// Phiên bản Android (0 nếu không phải Android / kiểm thử).
  Future<int> sdkInt() async {
    try {
      return await _call<int>('sdkInt') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Nhận dạng giọng nói tiếng Việt bằng dịch vụ của điện thoại (ưu tiên trên
  /// máy). Trả về văn bản, null nếu người dùng huỷ / không nghe rõ.
  /// Ném [SpeechUnavailable] khi máy không có dịch vụ nhận dạng.
  Future<String?> recognizeSpeech({String prompt = 'Nói việc cần nhớ'}) async {
    try {
      final r = await _channel.invokeMethod<String>('recognizeSpeech', {'prompt': prompt});
      return r;
    } on MissingPluginException {
      throw const SpeechUnavailable();
    } on PlatformException catch (e) {
      if (e.code == 'busy') return null;
      throw const SpeechUnavailable();
    }
  }

  /// Quyền đặt báo thức chính xác (Android 12+). Null = không rõ (không phải Android).
  Future<bool?> canScheduleExact() async {
    try {
      return await _call<bool>('canScheduleExact');
    } catch (_) {
      return null;
    }
  }

  Future<void> openExactAlarmSettings() async => _call('openExactAlarmSettings');

  /// Quyền thông báo toàn màn hình (Android 14+).
  Future<bool?> canFullScreen() async {
    try {
      return await _call<bool>('canFullScreen');
    } catch (_) {
      return null;
    }
  }

  Future<void> openFullScreenSettings() async => _call('openFullScreenSettings');
  Future<void> openNotificationChannel(String id) async => _call('openNotificationChannel', {'id': id});

  /// Chỉ dùng trong kiểm thử / chụp ảnh màn hình: giả lập kết quả kiểm tra máy.
  DeviceDiagnostics? debugDiagnostics;

  /// 5.1: trạng thái các quyền / cài đặt ảnh hưởng tới lời nhắc.
  /// Null khi không phải Android (kiểm thử, máy tính).
  Future<DeviceDiagnostics?> diagnostics() async {
    if (debugDiagnostics != null) return debugDiagnostics;
    try {
      final m = await _call<Map<Object?, Object?>>('diagnostics');
      return m == null ? null : DeviceDiagnostics.fromMap(m);
    } catch (_) {
      return null;
    }
  }

  /// 5.1: màu nhấn hệ thống (Material You, Android 12+): (sáng, tối).
  Future<(Color, Color)?> systemColors() async {
    try {
      final m = await _call<Map<Object?, Object?>>('systemColors');
      if (m == null) return null;
      final l = (m['light'] as num?)?.toInt();
      final d = (m['dark'] as num?)?.toInt();
      if (l == null || d == null) return null;
      return (Color(l), Color(d));
    } catch (_) {
      return null;
    }
  }

  /// 5.2: đã được phép đọc lịch của máy chưa. Null = không phải Android.
  Future<bool?> calendarPermission() async {
    try {
      return await _call<bool>('calendarPermission');
    } catch (_) {
      return null;
    }
  }

  /// 5.2: hỏi quyền đọc lịch (hộp hỏi của hệ thống). True nếu được phép.
  Future<bool> requestCalendarPermission() async {
    try {
      return await _call<bool>('requestCalendarPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 5.4: đã có quyền đọc + ghi lịch chưa.
  Future<bool> calendarWritePermission() async {
    try {
      return await _call<bool>('calendarWritePermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 5.4: hỏi quyền đọc + ghi lịch.
  Future<bool> requestCalendarWrite() async {
    try {
      return await _call<bool>('requestCalendarWrite') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// 5.4: các lịch ghi được trên máy (lịch Google trước). Null nếu chưa có quyền.
  Future<List<WritableCalendar>?> calendarList() async {
    try {
      final r = await _call<List<Object?>>('calendarList');
      return r?.whereType<Map<Object?, Object?>>().map(WritableCalendar.fromMap).toList();
    } on PlatformException {
      return null;
    }
  }

  /// 5.4: ghi một lượt thay đổi vào lịch [calendarId]. Trả về mã việc → mã sự kiện.
  Future<Map<String, int>?> calendarApply(int calendarId, List<Map<String, Object?>> upserts, List<int> deletes) async {
    final r = await _call<Map<Object?, Object?>>(
        'calendarApply', {'calendarId': calendarId, 'upserts': upserts, 'deletes': deletes});
    if (r == null) return null;
    return {for (final e in r.entries) '${e.key}': (e.value as num).toInt()};
  }

  /// 5.2: sự kiện trong lịch của máy trong khoảng [from, to). Null nếu chưa
  /// có quyền hoặc không phải Android.
  Future<List<Map<Object?, Object?>>?> calendarEvents(DateTime from, DateTime to) async {
    try {
      final r = await _call<List<Object?>>(
          'calendarEvents', {'from': from.millisecondsSinceEpoch, 'to': to.millisecondsSinceEpoch});
      return r?.whereType<Map<Object?, Object?>>().toList();
    } on PlatformException {
      return null;
    }
  }

  Future<void> openAppNotificationSettings() async => _call('openAppNotificationSettings');
  Future<void> openBatterySettings() async => _call('openBatterySettings');
  Future<void> openAppDetails() async => _call('openAppDetails');

  /// Mở trang Tự khởi chạy / pin của hãng. False = máy không có trang đó
  /// (đã mở trang thông tin app thay thế).
  Future<bool> openAutostart() async {
    try {
      return await _call<bool>('openAutostart') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Bật / tắt âm thanh nền tập trung offline (rain / bamboo / brown / cafe / off).
  Future<void> setFocusSound(String kind) async {
    await _call<bool>('focusSound', {'kind': kind});
  }

  /// Hiện đồng hồ đếm ngược trực tiếp trên thanh trạng thái & màn hình khoá.
  Future<void> showFocusLiveTimer(DateTime endAt, {String title = '', bool isBreak = false}) async {
    await _call<bool>('focusLiveShow', {
      'endAt': endAt.millisecondsSinceEpoch,
      'title': title,
      'isBreak': isBreak,
    });
  }

  /// Tắt thông báo đồng hồ đếm ngược trực tiếp.
  Future<void> clearFocusLiveTimer() async {
    await _call<bool>('focusLiveClear');
  }

  /// Giữ màn hình luôn sáng khi mở chế độ Bàn học StandBy.
  Future<void> setKeepScreenOn(bool on) async {
    await _call<bool>('keepScreenOn', {'on': on});
  }

  /// Quét chữ tiếng Việt từ ảnh chụp màn hình / ảnh chọn sẵn (100% offline bằng ML Kit trên Android).
  Future<String?> recognizeImageText(String path) async {
    return _call<String>('recognizeImageText', {'path': path});
  }

  String? _lastPushed;

  /// Gửi dữ liệu mới nhất cho widget (chỉ khi có thay đổi).
  Future<void> pushWidgetData(AppState state) async {
    final data = widgetPayload(state);
    final key = data.toString();
    if (key == _lastPushed) return;
    try {
      await _channel.invokeMethod('updateWidgets', data);
      _lastPushed = key;
    } catch (_) {}
  }
}

class SpeechUnavailable implements Exception {
  const SpeechUnavailable();
}

/// `share:…` (văn bản chia sẻ) hoặc mã nơi cần mở (xem [OpenTarget.parse]).
OpenTarget? parseLaunch(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  if (raw.startsWith('share:')) {
    final text = raw.substring(6).trim();
    return text.isEmpty ? null : OpenShared(text);
  }
  if (raw.startsWith('join:')) {
    final token = raw.substring(5).trim();
    return token.isEmpty ? null : OpenJoin(token);
  }
  return OpenTarget.parse(raw);
}

/// 5.2: tên tệp dữ liệu widget ghi từ nền (khớp WidgetFileWatcher.FILE bên Android).
const widgetPushFile = 'widget_push.json';

/// 5.2: cập nhật widget sau khi bấm nút trên thông báo lúc app đang tắt.
/// Tiến trình nền đó không gọi được kênh riêng của app, nên ghi dữ liệu ra
/// tệp cạnh cơ sở dữ liệu (ghi tệp tạm rồi đổi tên, để phía Android không
/// bao giờ đọc phải tệp ghi dở). Phía Android thấy tệp thì vẽ lại widget.
Future<void> pushWidgetsViaFile({String? dir}) async {
  try {
    final state = AppState();
    await state.load();
    final folder = dir ?? await getDatabasesPath();
    final tmp = File(p.join(folder, '$widgetPushFile.tmp'));
    await tmp.writeAsString(jsonEncode(widgetPayload(state)), flush: true);
    await tmp.rename(p.join(folder, widgetPushFile));
  } catch (e) {
    debugPrint('Không cập nhật được widget từ nền: $e');
  }
}

/// Dữ liệu cho widget. Khi bật "Ẩn nội dung trên widget" chỉ gửi số lượng,
/// không gửi tên việc / thói quen.
Map<String, Object?> widgetPayload(AppState s) {
  final now = s.now;
  final todayTasks = [...s.overdue, ...s.today];
  final doneToday = s.tasks.where((t) => t.done && !t.skipped && t.completedAt != null && isSameDay(t.completedAt!, now)).length;
  final private = s.widgetPrivate;
  String time(Task t) {
    final d = t.startAt ?? t.dueAt;
    if (d == null) return '';
    if (!isSameDay(d, now)) return 'Quá hạn';
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  final f = s.focus;
  String two(int n) => n.toString().padLeft(2, '0');
  List<Map<String, Object?>> countdowns(DateTime at) {
    final list = s.countdowns.where((c) => c.daysLeft(at) >= 0).toList()
      ..sort((a, b) => a.daysLeft(at).compareTo(b.daysLeft(at)));
    return [
      for (final c in list.take(2))
        {
          'name': private ? '' : c.name,
          'days': c.daysLeft(at),
          'date': '${two(c.nextDate(at).day)}/${two(c.nextDate(at).month)}${c.lunar ? ' (âm ${c.day}/${c.month})' : ''}',
        },
    ];
  }

  // Bản cho ngày mai: widget tự dùng khi qua nửa đêm mà app chưa mở lại.
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final tomorrowTasks = [
    ...todayTasks, // Chưa xong hôm nay thì sang mai thành quá hạn.
    ...s.tasks.where((t) => !t.done && t.deletedAt == null && t.dueAt != null && isSameDay(t.startAt ?? t.dueAt!, tomorrow)),
  ];
  String timeOn(Task t, DateTime day) {
    final d = t.startAt ?? t.dueAt;
    if (d == null || !isSameDay(d, day)) return 'Quá hạn';
    return '${two(d.hour)}:${two(d.minute)}';
  }

  return {
    'countdowns': countdowns(now),
    'next': {
      'day': dayKey(tomorrow),
      'private': private,
      'open_count': tomorrowTasks.length,
      'done_count': 0,
      'tasks': [
        for (final t in tomorrowTasks.take(4)) {'title': private ? '' : t.title, 'time': timeOn(t, tomorrow), 'id': t.id},
      ],
      'habits': const <Object>[],
      'countdowns': countdowns(tomorrow),
    },
    'day': dayKey(now),
    'updated_at': now.millisecondsSinceEpoch,
    'private': private,
    'open_count': todayTasks.length,
    'done_count': doneToday,
    'tasks': [
      for (final t in todayTasks.take(4)) {'title': private ? '' : t.title, 'time': time(t), 'id': t.id},
    ],
    'habits': [
      if (s.showHabits)
        for (final h in s.habitsToday.take(3))
          {'id': h.id, 'name': private ? '' : h.name, 'done': s.statsOf(h).doneToday},
    ],
    'focus_running': f != null && f.running,
    'focus_paused': f != null && !f.running,
    'focus_ends_at': f?.endsAt()?.millisecondsSinceEpoch,
    'focus_break': f?.isBreak ?? false,
    // 5.5: màu của app cho widget (Android 12+), khi người dùng bật.
    if (s.widgetAppColors) 'theme': widgetTheme(s.palette),
  };
}

/// Kết quả kiểm tra máy (5.1). Mỗi trường: true = ổn, false = cần sửa.
class DeviceDiagnostics {
  final int sdk;
  final String manufacturer;
  final String model;
  final bool notifications;

  /// Mức quan trọng của từng kênh thông báo (0 = đã tắt kênh).
  final Map<String, int> channels;
  final bool exact;
  final bool fullScreen;
  final bool ignoringBattery;
  final bool backgroundRestricted;

  const DeviceDiagnostics({
    this.sdk = 0,
    this.manufacturer = '',
    this.model = '',
    this.notifications = true,
    this.channels = const {},
    this.exact = true,
    this.fullScreen = true,
    this.ignoringBattery = false,
    this.backgroundRestricted = false,
  });

  factory DeviceDiagnostics.fromMap(Map<Object?, Object?> m) => DeviceDiagnostics(
        sdk: (m['sdk'] as num?)?.toInt() ?? 0,
        manufacturer: '${m['manufacturer'] ?? ''}',
        model: '${m['model'] ?? ''}',
        notifications: m['notifications'] != false,
        channels: {
          for (final e in ((m['channels'] as Map?) ?? const {}).entries)
            '${e.key}': (e.value as num?)?.toInt() ?? 3,
        },
        exact: m['exact'] != false,
        fullScreen: m['fullScreen'] != false,
        ignoringBattery: m['ignoringBattery'] == true,
        backgroundRestricted: m['backgroundRestricted'] == true,
      );

  /// Kênh [id] đã bị người dùng tắt trong cài đặt hệ thống.
  bool channelOff(String id) => channels[id] == 0;

  /// Hãng máy, đã chuẩn hoá để chọn hướng dẫn pin.
  BatteryBrand get brand => batteryBrandOf(manufacturer);
}

enum BatteryBrand { xiaomi, oppo, samsung, vivo, realme, other }

BatteryBrand batteryBrandOf(String manufacturer) {
  final m = manufacturer.toLowerCase();
  if (m.contains('xiaomi') || m.contains('redmi') || m.contains('poco')) return BatteryBrand.xiaomi;
  if (m.contains('realme')) return BatteryBrand.realme;
  if (m.contains('oppo') || m.contains('oneplus')) return BatteryBrand.oppo;
  if (m.contains('samsung')) return BatteryBrand.samsung;
  if (m.contains('vivo') || m.contains('iqoo')) return BatteryBrand.vivo;
  return BatteryBrand.other;
}


/// 5.4: một lịch trên máy có thể ghi việc vào.
class WritableCalendar {
  const WritableCalendar({required this.id, required this.name, this.account = '', this.google = false, this.color});
  final int id;
  final String name;
  final String account;
  final bool google;
  final int? color;

  factory WritableCalendar.fromMap(Map<Object?, Object?> m) => WritableCalendar(
        id: (m['id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        account: '${m['account'] ?? ''}',
        google: m['google'] == true,
        color: (m['color'] as num?)?.toInt(),
      );
}
