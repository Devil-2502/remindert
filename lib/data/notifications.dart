import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'countdown.dart';
import 'database.dart';
import 'deps.dart';
import 'models.dart' show Task, remindBeforeOptions, maxExtraReminders, reminderOffsetLabel;
import 'models.dart' as m show Priority;
import 'planner_models.dart';
import 'platform_bridge.dart' show pushWidgetsViaFile;

const actionDone = 'done';
const actionSnooze5 = 'snooze5';
const actionSnooze10 = 'snooze10';
const actionSnooze30 = 'snooze30';
const actionSnooze60 = 'snooze60';

/// 5.2: nút "Đã làm" trên thông báo thói quen.
const actionHabitDone = 'habit_done';

/// 5.4.1: "Để lần sau" trên nhắc theo ngữ cảnh: chỉ đóng thông báo. Lần cắm
/// sạc / nối Bluetooth sau (cách ít nhất 3 giờ) sẽ nhắc lại.
const actionContextLater = 'ctx_later';
const _categoryId = 'task_reminder';
const _alarmCategoryId = 'task_alarm';

/// Kênh báo thức: tách khỏi kênh nhắc thường, người dùng tắt riêng được.
const alarmChannelId = 'alarms_v1';
const _testNotificationId = 2147483000;
const _testLaterId = 2147483001;
const _testAlarmId = 2147483002;

/// Payload của thông báo thử (5.1): chạm vào mở màn "Kiểm tra lời nhắc".
const testPayload = 'check';
const testAlarmPayload = 'alarm:test';

/// Mã thông báo "lời nhắc định kỳ kế tiếp" của một việc lặp chưa xong.
int seriesNotificationId(int taskId) => 1000000000 + taskId;

/// Mã thông báo các mốc nhắc thêm của một việc (slot 0…2).
int extraNotificationId(int taskId, int slot) => 1200000000 + taskId * 4 + slot;

/// Mã thông báo nhắc thói quen: một lời nhắc lặp hằng tuần cho mỗi thứ (slot = thứ − 1).
int habitNotificationId(int habitId, int slot) => 1500000000 + habitId * 8 + slot;

/// Mã thông báo hết giờ tập trung (chỉ có một phiên tại một thời điểm).
const focusNotificationId = 1900000000;

/// 5.4: thông báo nhắc theo ngữ cảnh (cắm sạc, nối Bluetooth) của một việc.
int contextNotificationId(int taskId) => 1300000000 + taskId;

/// 5.1: thông báo đang chạy (không vuốt bỏ được) của phiên tập trung.
const focusOngoingNotificationId = 1900000001;

/// 5.1: thông báo "đang diễn ra" của một khung giờ (hiện từ lúc bắt đầu tới lúc kết thúc).
int ongoingBlockNotificationId(int taskId) => 1400000000 + taskId;

/// 5.1: các lần nhắc lại đến khi xác nhận (k = 1…[maxNagCount]).
int nagNotificationId(int taskId, int k) => 1800000000 + taskId * 8 + k;
const maxNagCount = 6;

/// 5.1: giờ yên tĩnh [from]–[to] (phút trong ngày, có thể qua nửa đêm, vd. 22:00–07:00).
/// Lời nhắc thường rơi vào khoảng này được dời tới lúc hết giờ yên tĩnh và gom
/// chung một nhóm; báo thức và việc ưu tiên cao vẫn báo đúng giờ.
class QuietHours {
  final bool on;
  final int from;
  final int to;
  const QuietHours({this.on = false, this.from = 22 * 60, this.to = 7 * 60});
  static const off = QuietHours();

  bool contains(DateTime t) {
    if (!on || from == to) return false;
    final m = t.hour * 60 + t.minute;
    return from < to ? (m >= from && m < to) : (m >= from || m < to);
  }

  /// Lúc hết giờ yên tĩnh ngay sau [t] (chỉ có nghĩa khi [contains]).
  DateTime endAfter(DateTime t) {
    var end = DateTime(t.year, t.month, t.day, to ~/ 60, to % 60);
    if (!end.isAfter(t)) end = DateTime(t.year, t.month, t.day + 1, to ~/ 60, to % 60);
    return end;
  }

  /// Giờ báo thực tế: dời tới cuối giờ yên tĩnh nếu cần.
  DateTime defer(DateTime t) => contains(t) ? endAfter(t) : t;
}

/// 5.1: các mốc nhắc lại sau lần nhắc [first], cách nhau [every] phút, tối đa
/// [count] lần; bỏ các mốc rơi vào giờ yên tĩnh.
List<DateTime> nagTimes(DateTime first, int every, int count, QuietHours quiet) => [
      if (every > 0)
        for (var k = 1; k <= count.clamp(0, maxNagCount); k++)
          if (first.add(Duration(minutes: every * k)) case final at when !quiet.contains(at)) at,
    ];

/// 5.2: Android chỉ cho mỗi app giữ khoảng 500 lời nhắc hẹn giờ. Vì vậy
/// chỉ đặt sẵn lời nhắc trong [scheduleHorizon]; lời nhắc xa hơn được đặt khi
/// tới gần (mở app, đổi ngày, hoặc lần nạp lại hằng ngày chạy ở nền).
const scheduleHorizon = Duration(days: 14);

/// 5.2: các lần "nhắc lại" chỉ đặt sẵn cho lời nhắc trong 3 ngày tới.
const nagHorizon = Duration(days: 3);

/// 5.2: số lời nhắc tối đa dành cho việc trong một lần đặt lại toàn bộ. Phần
/// còn lại (khoảng 200) để cho thói quen, đếm ngược, tập trung, gom cuối ngày.
const taskAlarmBudget = 300;

/// Mã thông báo gom việc cuối ngày.
const roundupNotificationId = 1700000000;

/// Lần nhắc gom việc tới: hôm nay lúc [minute] nếu chưa qua, không thì ngày mai.
/// Chỉ nhắc khi ngày đó còn việc chưa xong ([openOn] trả về số việc).
(DateTime, int)? nextRoundup(DateTime now, int minute, int Function(DateTime day) openOn) {
  var at = DateTime(now.year, now.month, now.day, minute ~/ 60, minute % 60);
  if (!at.isAfter(now)) at = DateTime(now.year, now.month, now.day + 1, minute ~/ 60, minute % 60);
  final n = openOn(at);
  return n > 0 ? (at, n) : null;
}

/// Lời nhắc thói quen: với mỗi thứ trong lịch, lần nhắc đầu tiên (sau đó hệ
/// điều hành tự lặp lại hằng tuần, không cần mở app). Nếu hôm nay đã đạt mục
/// tiêu hoặc đã qua giờ nhắc thì lần đầu của thứ hôm nay là tuần sau.
/// Trả về danh sách (thứ, lần nhắc đầu tiên), sắp theo thời gian.
///
/// 5.2: lời nhắc rơi vào [quiet] (giờ yên tĩnh) được dời tới lúc hết giờ yên tĩnh.
List<(int weekday, DateTime first)> habitWeeklyReminders(Habit habit, DateTime now,
    {required bool doneToday, QuietHours quiet = QuietHours.off}) {
  final minute = habit.reminderMinute;
  if (minute == null || habit.paused) return const [];
  final out = <(int, DateTime)>[];
  for (var i = 0; i < 7; i++) {
    final day = DateTime(now.year, now.month, now.day + i);
    if (!habit.scheduledOn(day)) continue;
    var at = DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
    at = quiet.defer(at);
    if (!at.isAfter(now) || (i == 0 && doneToday)) {
      at = DateTime(at.year, at.month, at.day + 7, at.hour, at.minute);
    }
    out.add((day.weekday, at));
  }
  out.sort((a, b) => a.$2.compareTo(b.$2));
  return out;
}

/// Các lần nhắc thói quen sắp tới trong [days] ngày (để hiển thị và kiểm thử).
List<DateTime> habitReminderTimes(Habit habit, DateTime now, {required bool doneToday, int days = 14}) {
  final out = <DateTime>[];
  for (final (_, first) in habitWeeklyReminders(habit, now, doneToday: doneToday)) {
    for (var at = first; at.difference(now).inDays < days; at = DateTime(at.year, at.month, at.day + 7, at.hour, at.minute)) {
      out.add(at);
    }
  }
  return out..sort();
}

/// Nơi cần mở khi người dùng chạm vào thông báo (hoặc widget).
sealed class OpenTarget {
  const OpenTarget();
  static OpenTarget? parse(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    if (payload == 'focus') return const OpenFocus();
    if (payload == 'today') return const OpenToday();
    if (payload == 'quickadd') return const OpenQuickAdd();
    // 5.2: lối tắt biểu tượng app và ô Cài đặt nhanh.
    if (payload == 'voice') return const OpenQuickAdd(voice: true);
    if (payload == 'newnote') return const OpenNewNote();
    if (payload == 'review' || payload == 'roundup') return const OpenReview();
    if (payload == testPayload) return const OpenCheck();
    if (payload == testAlarmPayload) return const OpenCheck(fromAlarm: true);
    if (payload.startsWith('alarm:')) {
      final id = int.tryParse(payload.substring(6));
      return id == null ? null : OpenAlarm(id);
    }
    if (payload.startsWith('countdown:') || payload == 'countdowns') return const OpenCountdowns();
    if (payload.startsWith('done:')) {
      final id = int.tryParse(payload.substring(5));
      return id == null ? null : OpenWidgetDone(id);
    }
    if (payload.startsWith('habit:')) {
      final id = int.tryParse(payload.substring(6));
      return id == null ? null : OpenHabit(id);
    }
    if (payload.startsWith('habitlog:')) {
      final id = int.tryParse(payload.substring(9));
      return id == null ? null : OpenHabit(id, log: true);
    }
    final id = taskIdFromPayload(payload);
    return id == null ? null : OpenTask(id);
  }
}

class OpenTask extends OpenTarget {
  final int id;
  const OpenTask(this.id);
}

/// Đánh dấu xong từ widget (mở app, xong ngay, có Hoàn tác).
class OpenWidgetDone extends OpenTarget {
  final int id;
  const OpenWidgetDone(this.id);
}

class OpenCountdowns extends OpenTarget {
  const OpenCountdowns();
}

/// Mở màn báo thức (Xong / Hoãn) của một việc.
class OpenAlarm extends OpenTarget {
  final int id;
  const OpenAlarm(this.id);
}

class OpenHabit extends OpenTarget {
  final int id;
  final bool log; // Ghi nhận ngay (từ widget).
  const OpenHabit(this.id, {this.log = false});
}

class OpenFocus extends OpenTarget {
  const OpenFocus();
}

/// 5.1: mở màn "Kiểm tra lời nhắc" (chạm vào thông báo thử).
class OpenCheck extends OpenTarget {
  final bool fromAlarm;
  const OpenCheck({this.fromAlarm = false});
}

class OpenToday extends OpenTarget {
  const OpenToday();
}

class OpenQuickAdd extends OpenTarget {
  /// 5.2: mở thẳng phần nói (lối tắt "Nói việc cần nhớ").
  final bool voice;
  const OpenQuickAdd({this.voice = false});
}

/// 5.2: lối tắt "Ghi chú mới".
class OpenNewNote extends OpenTarget {
  const OpenNewNote();
}

class OpenReview extends OpenTarget {
  const OpenReview();
}

/// Văn bản / đường dẫn được chia sẻ từ app khác.
class OpenShared extends OpenTarget {
  final String text;
  const OpenShared(this.text);
}

/// Link mời vào danh sách chia sẻ (`remindert://join/<mã>`).
class OpenJoin extends OpenTarget {
  final String token;
  const OpenJoin(this.token);
}

/// Dữ liệu đính kèm thông báo: mã việc.
String payloadFor(int taskId) => 'task:$taskId';
String alarmPayloadFor(int taskId) => 'alarm:$taskId';
int? taskIdFromPayload(String? payload) {
  if (payload == null) return null;
  if (payload.startsWith('alarm:')) return int.tryParse(payload.substring(6));
  return int.tryParse(payload.startsWith('task:') ? payload.substring(5) : payload);
}

/// Kết quả của việc đặt thông báo cho một việc.
enum ScheduleStatus {
  scheduled, // Đã đặt thông báo.
  shownNow, // Đã gửi thông báo ngay.
  noReminder, // Việc không có giờ nhắc hoặc đã xong: không cần đặt.
  reminderPassed, // Giờ nhắc đã qua: không đặt được.
  failed, // Hệ thống từ chối đặt thông báo.
  waiting, // Việc đang chờ việc khác: chưa đặt nhắc, sẽ đặt khi việc kia xong.
  alarmNeedsExact, // Việc báo thức nhưng chưa có quyền báo thức chính xác: chỉ nhắc như thông báo thường.
}

class ScheduleResult {
  final ScheduleStatus status;
  final DateTime? at;
  final String? error;
  const ScheduleResult(this.status, {this.at, this.error});
  bool get ok => status != ScheduleStatus.failed;
}

/// Trạng thái quyền thông báo trên máy (null = không xác định được).
class PermissionInfo {
  final bool? notifications;
  final bool? exactAlarms;
  const PermissionInfo({this.notifications, this.exactAlarms});
}

/// Lên lịch và huỷ thông báo nhắc việc.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _exactAllowed = false;

  /// Tắt hẳn kiểu báo thức (cài đặt). Khi tắt, việc báo thức nhắc như thường.
  bool alarmsEnabled = true;

  /// 5.1: giờ yên tĩnh (cài đặt quiet_*).
  QuietHours quiet = QuietHours.off;

  /// 5.1: nhắc lại đến khi xác nhận: cách [nagEvery] phút (0 = tắt), tối đa
  /// [nagCount] lần; [nagHighOnly] = chỉ việc ưu tiên cao.
  int nagEvery = 0;
  int nagCount = 3;
  bool nagHighOnly = false;

  /// 5.1: thông báo "đang diễn ra" cho khung giờ và phiên tập trung.
  bool ongoingEnabled = true;

  /// Gọi khi người dùng bấm Xong / Hoãn trên thông báo lúc app đang mở.
  void Function()? onChanged;

  /// Phát nơi cần mở khi người dùng chạm vào thông báo.
  final _taps = StreamController<OpenTarget>.broadcast();
  Stream<OpenTarget> get taps => _taps.stream;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  /// Khởi tạo. Trả về nơi cần mở nếu app được mở bằng cách chạm vào thông báo.
  Future<OpenTarget?> init() async {
    await initTimezone();
    try {
      await _plugin.initialize(
        settings: InitializationSettings(
          android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
            notificationCategories: [
              DarwinNotificationCategory(_categoryId, actions: [
                DarwinNotificationAction.plain(actionDone, 'Xong'),
                DarwinNotificationAction.plain(actionSnooze10, 'Hoãn 10 phút'),
                DarwinNotificationAction.plain(actionSnooze60, 'Hoãn 1 giờ'),
              ]),
              DarwinNotificationCategory(_alarmCategoryId, actions: [
                DarwinNotificationAction.plain(actionDone, 'Xong'),
                DarwinNotificationAction.plain(actionSnooze5, 'Hoãn 5 phút'),
                DarwinNotificationAction.plain(actionSnooze10, 'Hoãn 10 phút'),
              ]),
            ],
          ),
        ),
        onDidReceiveNotificationResponse: (r) async {
          if (r.actionId == null || r.actionId!.isEmpty) {
            // Chạm vào thông báo = đã thấy: dừng các lần nhắc lại.
            if (taskIdFromPayload(r.payload) case final id?) await cancelNags(id);
            final target = OpenTarget.parse(r.payload);
            if (target != null) _taps.add(target);
            return;
          }
          await handleResponse(r);
          onChanged?.call();
        },
        onDidReceiveBackgroundNotificationResponse: onBackgroundResponse,
      );
      _exactAllowed = (await permissions()).exactAlarms ?? false;
      final launch = await _plugin.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp ?? false) {
        final r = launch!.notificationResponse;
        if (r != null && (r.actionId == null || r.actionId!.isEmpty)) {
          if (taskIdFromPayload(r.payload) case final id?) await cancelNags(id);
          return OpenTarget.parse(r.payload);
        }
      }
    } catch (e) {
      debugPrint('Không khởi tạo được thông báo: $e');
    }
    return null;
  }

  /// 5.1: đọc cách nhắc (giờ yên tĩnh, nhắc lại, đang diễn ra, báo thức) từ
  /// [settings]. Dùng chung cho app và cho các lần chạy nền (nút trên thông
  /// báo khi app đang tắt), để hai nơi đặt nhắc giống hệt nhau.
  void applySettings(Map<String, String> s) {
    quiet = QuietHours(
      on: s['quiet_on'] == '1',
      from: int.tryParse(s['quiet_from'] ?? '') ?? 22 * 60,
      to: int.tryParse(s['quiet_to'] ?? '') ?? 7 * 60,
    );
    nagEvery = int.tryParse(s['nag_every'] ?? '') ?? 0;
    nagCount = (int.tryParse(s['nag_count'] ?? '') ?? 3).clamp(1, maxNagCount);
    nagHighOnly = s['nag_high'] == '1';
    ongoingEnabled = s['ongoing_on'] != '0';
    alarmsEnabled = s['alarms_on'] != '0';
  }

  /// Xin quyền gửi thông báo và nhắc chính xác.
  Future<PermissionInfo> requestPermissions() async {
    try {
      final android = _android;
      if (android != null) {
        await android.requestNotificationsPermission();
        if (!(await android.canScheduleExactNotifications() ?? false)) {
          await android.requestExactAlarmsPermission();
        }
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      await ios?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('Không xin được quyền thông báo: $e');
    }
    return permissions();
  }

  /// Đọc trạng thái quyền hiện tại (Android). Trên iOS trả về không xác định.
  Future<PermissionInfo> permissions() async {
    try {
      final android = _android;
      if (android == null) return const PermissionInfo();
      final info = PermissionInfo(
        notifications: await android.areNotificationsEnabled(),
        exactAlarms: await android.canScheduleExactNotifications(),
      );
      _exactAllowed = info.exactAlarms ?? false;
      return info;
    } catch (e) {
      return const PermissionInfo();
    }
  }

  NotificationDetails get _details => const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Nhắc việc',
          channelDescription: 'Thông báo nhắc việc đúng giờ',
          importance: Importance.max,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(actionDone, 'Xong'),
            AndroidNotificationAction(actionSnooze10, 'Hoãn 10 phút'),
            AndroidNotificationAction(actionSnooze60, 'Hoãn 1 giờ'),
          ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: _categoryId),
      );

  /// 5.4.1: nhắc theo ngữ cảnh: Xong / Để lần sau (không có Hoãn theo giờ,
  /// vì việc thường không có giờ).
  NotificationDetails get _contextDetails => const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Nhắc việc',
          channelDescription: 'Thông báo nhắc việc đúng giờ',
          importance: Importance.max,
          priority: Priority.high,
          actions: [
            AndroidNotificationAction(actionDone, 'Xong', cancelNotification: true),
            AndroidNotificationAction(actionContextLater, 'Để lần sau', cancelNotification: true),
          ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: _categoryId),
      );

  /// Báo thức: âm báo thức lặp lại, rung, hiện toàn màn hình khi khoá máy.
  /// Tự dừng sau 10 phút nếu không ai bấm.
  NotificationDetails get _alarmDetails => NotificationDetails(
        android: AndroidNotificationDetails(
          alarmChannelId,
          'Báo thức việc',
          channelDescription: 'Việc bạn chọn kiểu báo thức: kêu như đồng hồ báo thức, hiện trên màn hình khoá',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          sound: const UriAndroidNotificationSound('content://settings/system/alarm_alert'),
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 800, 500, 800, 500, 800]),
          additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: kêu lặp đến khi bấm.
          ongoing: true,
          autoCancel: false,
          timeoutAfter: 10 * 60 * 1000,
          actions: const [
            AndroidNotificationAction(actionDone, 'Xong', cancelNotification: true),
            AndroidNotificationAction(actionSnooze5, 'Hoãn 5 phút', cancelNotification: true),
            AndroidNotificationAction(actionSnooze10, 'Hoãn 10 phút', cancelNotification: true),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          categoryIdentifier: _alarmCategoryId,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      );

  /// 5.2: còn chỗ trong ngân sách lời nhắc của lần đặt lại toàn bộ không.
  /// Ngoài lần đặt lại toàn bộ thì không giới hạn.
  int? _budget;

  /// Số lời nhắc bị bỏ vì hết ngân sách trong lần đặt lại toàn bộ gần nhất.
  int lastSkippedByBudget = 0;

  bool _take() {
    final b = _budget;
    if (b == null) return true;
    if (b <= 0) {
      lastSkippedByBudget++;
      return false;
    }
    _budget = b - 1;
    return true;
  }

  Future<void> _zonedAlarm(int taskId, String title, String body, DateTime when) async {
    if (!_take()) return;
    await _plugin.zonedSchedule(
        id: taskId,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: _alarmDetails,
        androidScheduleMode: AndroidScheduleMode.alarmClock,
        payload: alarmPayloadFor(taskId),
      );
  }

  /// Nhắc thường. [urgent] (ưu tiên cao) bỏ qua giờ yên tĩnh; còn lại nếu
  /// rơi vào giờ yên tĩnh thì dời tới lúc hết và gom chung nhóm "quiet".
  Future<void> _zoned(int notifId, int taskId, String title, String body, DateTime when, {bool urgent = false}) async {
    if (!_take()) return;
    final deferred = !urgent && quiet.contains(when);
    final at = deferred ? quiet.endAfter(when) : when;
    await _plugin.zonedSchedule(
        id: notifId,
        title: title,
        body: deferred ? 'Trong giờ yên tĩnh · $body' : body,
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: deferred ? _quietDetails : _details,
        androidScheduleMode:
            _exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payloadFor(taskId),
      );
  }

  NotificationDetails get _quietDetails => const NotificationDetails(
        android: AndroidNotificationDetails(
          'reminders',
          'Nhắc việc',
          channelDescription: 'Thông báo nhắc việc đúng giờ',
          importance: Importance.max,
          priority: Priority.high,
          groupKey: 'remindert.quiet',
          actions: [
            AndroidNotificationAction(actionDone, 'Xong'),
            AndroidNotificationAction(actionSnooze10, 'Hoãn 10 phút'),
            AndroidNotificationAction(actionSnooze60, 'Hoãn 1 giờ'),
          ],
        ),
        iOS: DarwinNotificationDetails(categoryIdentifier: _categoryId, threadIdentifier: 'quiet'),
      );

  /// "Đang diễn ra": hiện lúc khung giờ bắt đầu, đếm ngược tới lúc kết thúc,
  /// không vuốt bỏ được, tự tắt khi hết giờ. Có nút Xong.
  NotificationDetails _ongoingDetails(DateTime endsAt, Duration length) => NotificationDetails(
        android: AndroidNotificationDetails(
          'ongoing_v1',
          'Đang diễn ra',
          channelDescription: 'Việc đang trong khung giờ và phiên tập trung đang chạy (im lặng)',
          importance: Importance.low,
          priority: Priority.low,
          ongoing: true,
          autoCancel: false,
          onlyAlertOnce: true,
          playSound: false,
          enableVibration: false,
          showWhen: true,
          when: endsAt.millisecondsSinceEpoch,
          usesChronometer: true,
          chronometerCountDown: true,
          timeoutAfter: length.inMilliseconds,
          category: AndroidNotificationCategory.progress,
          actions: const [AndroidNotificationAction(actionDone, 'Xong', cancelNotification: true)],
        ),
        iOS: const DarwinNotificationDetails(presentSound: false),
      );

  /// Đặt (hoặc đặt lại) thông báo cho [task]. Không bao giờ ném lỗi: kết quả
  /// cho biết đã đặt được hay chưa và vì sao.
  ///
  /// Với việc lặp chưa xong, đặt thêm "lời nhắc định kỳ kế tiếp" cho lần lặp
  /// sau theo lịch, để lời nhắc không bị mất nếu lần này chưa được xử lý.
  ///
  /// 5.2: chỉ đặt sẵn những mốc trong [scheduleHorizon]; mốc xa hơn vẫn trả về
  /// "đã đặt" vì sẽ được đặt khi tới gần. [fresh]: vừa huỷ hết ở lần đặt lại
  /// toàn bộ nên không cần huỷ từng việc (nhanh hơn nhiều khi có nhiều việc,
  /// và không xoá thông báo đang nằm trên khay).
  Future<ScheduleResult> schedule(Task task, {DateTime? now, bool fresh = false}) async {
    final id = task.id;
    if (id == null) return const ScheduleResult(ScheduleStatus.noReminder);
    final current = now ?? DateTime.now();
    final limit = current.add(scheduleHorizon);
    try {
      if (!fresh) await cancel(id);
      if (task.done || task.remindAt == null) return const ScheduleResult(ScheduleStatus.noReminder);
      if (!task.remindWhileWaiting && await AppDatabase.instance.isWaiting(id)) {
        return const ScheduleResult(ScheduleStatus.waiting);
      }
      await _scheduleSeriesNext(task, current);
      for (final (slot, at) in task.extraNotifyTimes(current)) {
        if (at.isAfter(limit)) continue;
        await _zoned(extraNotificationId(id, slot), id, task.title, _extraBody(task, task.extraReminders[slot]), at);
      }
      final when = task.notifyAt(current);
      if (when == null) return const ScheduleResult(ScheduleStatus.reminderPassed);
      if (when.isAfter(limit)) return ScheduleResult(ScheduleStatus.scheduled, at: when);
      final body = _body(task, snoozed: task.activeSnooze(current) != null);
      if (task.alarm && alarmsEnabled) {
        // Báo thức cần quyền chính xác (Android 12+). Không có thì vẫn nhắc
        // bằng thông báo thường nhưng báo rõ cho người dùng, không im lặng hạ cấp.
        final exact = _android == null || (await permissions()).exactAlarms != false;
        if (exact) {
          await _zonedAlarm(id, task.title, body, when);
          return ScheduleResult(ScheduleStatus.scheduled, at: when);
        }
        await _zoned(id, id, task.title, body, when, urgent: true);
        return ScheduleResult(ScheduleStatus.alarmNeedsExact, at: when);
      }
      final urgent = task.priority == m.Priority.high;
      await _zoned(id, id, task.title, body, when, urgent: urgent);
      if (!when.isAfter(current.add(nagHorizon))) {
        await _scheduleNags(task, urgent ? when : quiet.defer(when), urgent: urgent);
      }
      await _scheduleOngoing(task, current);
      return ScheduleResult(ScheduleStatus.scheduled, at: when);
    } catch (e) {
      debugPrint('Không đặt được thông báo cho việc $id: $e');
      return ScheduleResult(ScheduleStatus.failed, error: '$e');
    }
  }

  /// Nhắc lại đến khi xác nhận (bấm Xong / Hoãn hoặc chạm vào thông báo).
  Future<void> _scheduleNags(Task task, DateTime first, {required bool urgent}) async {
    if (nagEvery <= 0 || (nagHighOnly && !urgent)) return;
    var k = 0;
    // Việc khẩn (ưu tiên cao) được nhắc lại cả trong giờ yên tĩnh, như lần báo đầu.
    for (final at in nagTimes(first, nagEvery, nagCount, urgent ? QuietHours.off : quiet)) {
      k++;
      if (!_take()) return;
      await _plugin.zonedSchedule(
        id: nagNotificationId(task.id!, k),
        title: task.title,
        body: 'Nhắc lại lần $k · chạm để xem, hoặc bấm Xong / Hoãn',
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: _details,
        androidScheduleMode:
            _exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payloadFor(task.id!),
      );
    }
  }

  /// Dừng các lần nhắc lại của việc [id] (đã xác nhận).
  Future<void> cancelNags(int id) async {
    for (var k = 1; k <= maxNagCount; k++) {
      try {
        await _plugin.cancel(id: nagNotificationId(id, k));
      } catch (_) {}
    }
  }

  /// Khung giờ (việc có thời lượng ≥ 15 phút): thông báo "đang diễn ra".
  Future<void> _scheduleOngoing(Task task, DateTime now) async {
    final start = task.startAt;
    if (!ongoingEnabled || start == null || task.done || task.durationMin < 15) return;
    final end = task.dueAt!;
    if (!end.isAfter(now)) return;
    if (start.isAfter(now.add(scheduleHorizon))) return;
    final from = start.isAfter(now) ? start : null;
    final details = _ongoingDetails(end, end.difference(from ?? now));
    final body = 'Đến ${_hhmm(end)}${task.description.isEmpty ? '' : ' · ${task.description}'}';
    if (from == null) {
      await _plugin.show(id: ongoingBlockNotificationId(task.id!), title: 'Đang diễn ra: ${task.title}', body: body,
          notificationDetails: details, payload: payloadFor(task.id!));
    } else {
      if (!_take()) return;
      await _plugin.zonedSchedule(
        id: ongoingBlockNotificationId(task.id!),
        title: 'Đang diễn ra: ${task.title}',
        body: body,
        scheduledDate: tz.TZDateTime.from(from, tz.local),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payloadFor(task.id!),
      );
    }
  }

  /// Phiên tập trung đang chạy / tạm dừng: thông báo không vuốt bỏ được.
  Future<void> showFocusOngoing({required DateTime? endsAt, required bool isBreak, String? taskTitle, int remainingSec = 0}) async {
    if (!ongoingEnabled) return cancelFocusOngoing();
    try {
      final what = isBreak ? 'Đang nghỉ' : 'Đang tập trung';
      final running = endsAt != null;
      await _plugin.show(
        id: focusOngoingNotificationId,
        title: taskTitle == null || taskTitle.isEmpty ? what : '$what: $taskTitle',
        body: running
            ? 'Hết lúc ${_hhmm(endsAt)}'
            : 'Đang tạm dừng · còn ${remainingSec ~/ 60}:${(remainingSec % 60).toString().padLeft(2, '0')}',
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'ongoing_v1',
            'Đang diễn ra',
            channelDescription: 'Việc đang trong khung giờ và phiên tập trung đang chạy (im lặng)',
            importance: Importance.low,
            priority: Priority.low,
            ongoing: true,
            autoCancel: false,
            onlyAlertOnce: true,
            playSound: false,
            enableVibration: false,
            showWhen: running,
            when: endsAt?.millisecondsSinceEpoch,
            usesChronometer: running,
            chronometerCountDown: running,
            category: AndroidNotificationCategory.stopwatch,
          ),
          iOS: const DarwinNotificationDetails(presentSound: false),
        ),
        payload: 'focus',
      );
    } catch (e) {
      debugPrint('Không hiện được thông báo tập trung: $e');
    }
  }

  Future<void> cancelFocusOngoing() async {
    try {
      await _plugin.cancel(id: focusOngoingNotificationId);
    } catch (_) {}
  }

  Future<void> _scheduleSeriesNext(Task task, DateTime now) async {
    final next = task.followingSlot();
    if (next == null) return;
    final at = next.at.subtract(Duration(minutes: task.remindBefore));
    if (!at.isAfter(now) || at.isAfter(now.add(scheduleHorizon))) return;
    await _zoned(seriesNotificationId(task.id!), task.id!, task.title, 'Đến lần lặp kế tiếp', at);
  }

  /// Gửi thông báo nhắc [task] ngay; huỷ lịch nhắc cũ của việc này trước để
  /// không bị nhắc thêm ngoài ý muốn.
  Future<ScheduleResult> showNow(Task task) async {
    final id = task.id;
    if (id == null) return const ScheduleResult(ScheduleStatus.noReminder);
    try {
      await cancel(id);
      await _plugin.show(
        id: id,
        title: task.title,
        body: task.description.isEmpty ? 'Nhắc việc' : task.description,
        notificationDetails: _details,
        payload: payloadFor(id),
      );
      await _scheduleSeriesNext(task, DateTime.now());
      return ScheduleResult(ScheduleStatus.shownNow, at: DateTime.now());
    } catch (e) {
      return ScheduleResult(ScheduleStatus.failed, error: '$e');
    }
  }

  /// 5.4: nhắc [task] vì vừa vào ngữ cảnh [why] ("Bạn vừa cắm sạc").
  /// Không đụng tới lời nhắc theo giờ của việc.
  Future<bool> showContext(Task task, String why) async {
    final id = task.id;
    if (id == null) return false;
    try {
      await _plugin.show(
        id: contextNotificationId(id),
        title: task.title,
        body: task.description.isEmpty ? why : '$why · ${task.description}',
        notificationDetails: _contextDetails,
        payload: payloadFor(id),
      );
      return true;
    } catch (e) {
      debugPrint('Không hiện được nhắc theo ngữ cảnh: $e');
      return false;
    }
  }

  /// Gửi một thông báo thử để kiểm tra quyền và âm thanh.
  Future<ScheduleResult> sendTest() async {
    try {
      await _plugin.show(
        id: _testNotificationId,
        title: 'Thông báo thử của ReminderT',
        body: 'Nếu bạn thấy thông báo này thì app gửi được thông báo.',
        notificationDetails: _details,
        payload: testPayload,
      );
      return ScheduleResult(ScheduleStatus.shownNow, at: DateTime.now());
    } catch (e) {
      return ScheduleResult(ScheduleStatus.failed, error: '$e');
    }
  }

  /// 5.1: thông báo thử sau [after] (mặc định 1 phút) để kiểm tra lời nhắc
  /// khi app đã đóng / màn hình đã khoá. Chạm vào sẽ mở "Kiểm tra lời nhắc".
  /// [alarm]: thử kiểu báo thức (kêu liên tục, hiện trên màn hình khoá).
  Future<ScheduleResult> sendTestLater({Duration after = const Duration(minutes: 1), bool alarm = false}) async {
    final when = DateTime.now().add(after);
    try {
      await _plugin.zonedSchedule(
        id: alarm ? _testAlarmId : _testLaterId,
        title: alarm ? 'Báo thức thử của ReminderT' : 'Lời nhắc thử của ReminderT',
        body: alarm
            ? 'Báo thức kêu được cả khi khoá màn hình. Bấm Xong để tắt.'
            : 'Lời nhắc đến đúng giờ. Chạm để mở màn Kiểm tra lời nhắc.',
        scheduledDate: tz.TZDateTime.from(when, tz.local),
        notificationDetails: alarm ? _alarmDetails : _details,
        androidScheduleMode: alarm
            ? AndroidScheduleMode.alarmClock
            : (_exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle),
        payload: alarm ? testAlarmPayload : testPayload,
      );
      return ScheduleResult(ScheduleStatus.scheduled, at: when);
    } catch (e) {
      return ScheduleResult(ScheduleStatus.failed, error: '$e');
    }
  }

  /// Số lời nhắc đang chờ trong hệ thống (null nếu không đọc được).
  Future<int?> pendingCount() async {
    try {
      return (await _plugin.pendingNotificationRequests()).length;
    } catch (_) {
      return null;
    }
  }

  String _extraBody(Task task, int minutes) {
    final label = reminderOffsetLabel(minutes);
    final what = task.isBlock ? 'bắt đầu' : 'đến hạn';
    return minutes == 0 ? 'Đến giờ $what rồi' : 'Còn $label nữa là $what';
  }

  String _body(Task task, {required bool snoozed}) {
    if (task.description.isNotEmpty) return task.description;
    if (snoozed) return 'Nhắc lại sau khi hoãn';
    if (task.remindBefore == 0) return 'Đến hạn rồi';
    final label =
        remindBeforeOptions[task.remindBefore]?.replaceFirst('Trước ', '') ?? '${task.remindBefore} phút';
    return 'Còn $label nữa là đến hạn';
  }

  /// Đặt lại lời nhắc của một thói quen: mỗi thứ trong lịch một lời nhắc lặp
  /// hằng tuần do hệ điều hành giữ, nên vẫn nhắc khi không mở app nhiều ngày.
  /// Trả về số lời nhắc đã đặt, hoặc null nếu lỗi.
  Future<int?> scheduleHabit(Habit habit, DateTime now, {required bool doneToday}) async {
    final id = habit.id;
    if (id == null) return 0;
    try {
      await cancelHabit(id);
      final items = habitWeeklyReminders(habit, now, doneToday: doneToday, quiet: quiet);
      for (final (weekday, first) in items) {
        await _plugin.zonedSchedule(
          id: habitNotificationId(id, weekday - 1),
          title: habit.name,
          body: habit.kind == HabitKind.minutes
              ? 'Hôm nay dành ${habit.target} phút cho thói quen này nhé'
              : 'Đến giờ duy trì thói quen của bạn',
          scheduledDate: tz.TZDateTime.from(first, tz.local),
          notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails('habits', 'Nhắc thói quen',
                channelDescription: 'Mỗi thói quen nhắc tối đa một lần mỗi ngày',
                importance: Importance.defaultImportance,
                actions: [
                  AndroidNotificationAction(actionHabitDone,
                      habit.kind == HabitKind.minutes ? 'Đã làm ${habit.target} phút' : 'Đã làm',
                      cancelNotification: true),
                ]),
          ),
          // 5.2: đúng giờ khi có quyền nhắc chính xác (trước đây có thể trễ
          // vài chục phút lúc máy ngủ).
          androidScheduleMode:
              _exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
          payload: 'habit:$id',
        );
      }
      return items.length;
    } catch (e) {
      debugPrint('Không đặt được nhắc thói quen $id: $e');
      return null;
    }
  }

  Future<void> cancelHabit(int habitId) async {
    for (var i = 0; i < 8; i++) {
      try {
        await _plugin.cancel(id: habitNotificationId(habitId, i));
      } catch (_) {}
    }
  }

  /// Báo khi hết một phiên tập trung / nghỉ. Trả về false nếu không đặt được.
  Future<bool> scheduleFocusEnd(DateTime at, {required bool isBreak, required bool sound}) async {
    try {
      await cancelFocus();
      await _plugin.zonedSchedule(
        id: focusNotificationId,
        title: isBreak ? 'Hết giờ nghỉ' : 'Hết phiên tập trung',
        body: isBreak ? 'Sẵn sàng cho phiên tiếp theo chưa?' : 'Nghỉ một chút rồi quay lại nhé.',
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: NotificationDetails(
          android: sound
              ? const AndroidNotificationDetails('focus', 'Hẹn giờ tập trung',
                  channelDescription: 'Báo khi hết phiên tập trung hoặc giờ nghỉ',
                  importance: Importance.high, priority: Priority.high)
              : const AndroidNotificationDetails('focus_silent', 'Hẹn giờ tập trung (im lặng)',
                  channelDescription: 'Báo im lặng khi hết phiên tập trung hoặc giờ nghỉ',
                  importance: Importance.low, playSound: false, enableVibration: false),
          iOS: DarwinNotificationDetails(presentSound: sound),
        ),
        androidScheduleMode:
            _exactAllowed ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'focus',
      );
      return true;
    } catch (e) {
      debugPrint('Không đặt được báo hết giờ tập trung: $e');
      return false;
    }
  }

  Future<void> cancelFocus() async {
    try {
      await _plugin.cancel(id: focusNotificationId);
    } catch (_) {}
  }

  /// Nhắc trước sự kiện đếm ngược (8:00 sáng, trước 1 hoặc 7 ngày).
  Future<bool> scheduleCountdown(Countdown c, DateTime now) async {
    final id = c.id;
    if (id == null) return true;
    try {
      await cancelCountdown(id);
      for (final (slot, days, at) in c.reminderTimes(now)) {
        await _plugin.zonedSchedule(
          id: countdownNotificationId(id, slot),
          title: c.name,
          body: days == 1 ? 'Ngày mai là ${c.name}' : 'Còn $days ngày nữa là ${c.name}',
          scheduledDate: tz.TZDateTime.from(at, tz.local),
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('countdowns', 'Đếm ngược',
                channelDescription: 'Nhắc trước sinh nhật, ngày giỗ và sự kiện bạn đếm ngược',
                importance: Importance.defaultImportance),
          ),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          payload: 'countdown:$id',
        );
      }
      return true;
    } catch (e) {
      debugPrint('Không đặt được nhắc đếm ngược $id: $e');
      return false;
    }
  }

  Future<void> cancelCountdown(int id) async {
    for (var i = 0; i < 2; i++) {
      try {
        await _plugin.cancel(id: countdownNotificationId(id, i));
      } catch (_) {}
    }
  }

  /// Nhắc nhẹ cuối ngày xem lại việc chưa xong. [at] = null thì huỷ.
  Future<bool> scheduleRoundup(DateTime? at, {int count = 0}) async {
    try {
      await _plugin.cancel(id: roundupNotificationId);
      if (at == null) return true;
      await _plugin.zonedSchedule(
        id: roundupNotificationId,
        title: 'Xem lại việc hôm nay',
        body: count > 0
            ? 'Còn $count việc chưa xong. Dời sang mai hay giữ nguyên, tuỳ bạn nhé.'
            : 'Xem nhanh việc chưa xong và dời sang ngày khác nếu cần.',
        scheduledDate: tz.TZDateTime.from(at, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('roundup', 'Gom việc cuối ngày',
              channelDescription: 'Một lời nhắc nhẹ mỗi tối khi còn việc chưa xong',
              importance: Importance.defaultImportance),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: 'roundup',
      );
      return true;
    } catch (e) {
      debugPrint('Không đặt được nhắc cuối ngày: $e');
      return false;
    }
  }

  /// Huỷ mọi thông báo đã đặt cho việc [id].
  Future<void> cancel(int id) async {
    try {
      await _plugin.cancel(id: id);
      await _plugin.cancel(id: seriesNotificationId(id));
      for (var i = 0; i < maxExtraReminders; i++) {
        await _plugin.cancel(id: extraNotificationId(id, i));
      }
      await _plugin.cancel(id: ongoingBlockNotificationId(id));
      await _plugin.cancel(id: contextNotificationId(id));
      await cancelNags(id);
    } catch (e) {
      debugPrint('Không huỷ được thông báo $id: $e');
    }
  }

  /// Huỷ các lời nhắc đã hẹn rồi đặt lại cho mọi việc còn mở.
  /// Trả về số việc không đặt được thông báo do lỗi hệ thống.
  ///
  /// 5.2:
  ///  - chỉ huỷ lời nhắc đang chờ, không xoá thông báo đang nằm trên khay;
  ///  - bỏ qua việc đã xong (trước đây mỗi việc đã xong tốn khoảng 12 lệnh huỷ,
  ///    nên lịch sử dài làm lần đặt lại ở nền hết giờ giữa chừng);
  ///  - đặt việc gần nhất trước, trong giới hạn [taskAlarmBudget] lời nhắc.
  Future<int> rescheduleAll(List<Task> tasks, {DateTime? now}) async {
    final current = now ?? DateTime.now();
    await _cancelScheduled();
    final open = rescheduleOrder(tasks, current);
    var failed = 0;
    _budget = taskAlarmBudget;
    lastSkippedByBudget = 0;
    try {
      for (final t in open) {
        if ((await schedule(t, now: current, fresh: true)).status == ScheduleStatus.failed) failed++;
      }
    } finally {
      _budget = null;
    }
    return failed;
  }

  /// Huỷ mọi lời nhắc đang hẹn giờ, giữ nguyên thông báo đang hiện trên khay.
  /// Không đọc được danh sách thì huỷ hết như trước.
  Future<void> _cancelScheduled() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      var shown = const <int>{};
      try {
        shown = {for (final a in await _plugin.getActiveNotifications()) if (a.id != null) a.id!};
      } catch (_) {}
      for (final p in pending) {
        // Đang hiện trên khay (lời nhắc lặp đã báo): giữ lại; lần đặt mới cùng
        // mã sẽ thay lịch hẹn của nó.
        if (shown.contains(p.id)) continue;
        await _plugin.cancel(id: p.id);
      }
    } catch (e) {
      debugPrint('Không đọc được lời nhắc đang hẹn, huỷ hết: $e');
      try {
        await _plugin.cancelAll();
      } catch (_) {}
    }
  }
}

/// 5.2: các việc cần đặt nhắc khi đặt lại toàn bộ, gần nhất trước. Bỏ việc đã
/// xong, đã xoá và không có giờ nhắc.
List<Task> rescheduleOrder(List<Task> tasks, DateTime now) {
  final far = DateTime(9999);
  DateTime key(Task t) => t.notifyAt(now) ?? t.followingSlot()?.at ?? far;
  final open = [
    for (final t in tasks)
      if (t.deletedAt == null && !t.done && t.remindAt != null) (t, key(t)),
  ]..sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final (t, _) in open) t];
}

/// Mã múi giờ hiện tại của máy (vd. Asia/Ho_Chi_Minh). Null nếu không đọc được.
Future<String?> probeTimezone() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    return null;
  }
}

Future<void> initTimezone() async {
  tzdata.initializeTimeZones();
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(info.identifier));
  } catch (e) {
    debugPrint('Không đọc được múi giờ, dùng Asia/Ho_Chi_Minh: $e');
    tz.setLocalLocation(tz.getLocation('Asia/Ho_Chi_Minh'));
  }
}

/// Đánh dấu xong (hoặc bỏ qua) rồi đặt thông báo cho lần lặp kế tiếp.
Future<CompletionOutcome> completeAndSchedule(int id, {DateTime? now, bool skip = false}) async {
  final result = await AppDatabase.instance.completeTask(id, now ?? DateTime.now(), skip: skip);
  final service = NotificationService.instance;
  if (result.task != null && !result.alreadyDone) await service.cancel(id);
  final created = result.created;
  final schedule = created == null ? null : await service.schedule(created);
  if (!result.alreadyDone) await rescheduleDependents(id);
  return CompletionOutcome(result, schedule);
}

/// Kết quả hoàn thành: đã tạo lần kế tiếp chưa, và đã đặt nhắc cho nó chưa.
class CompletionOutcome {
  final CompletionResult result;
  final ScheduleResult? nextSchedule;
  const CompletionOutcome(this.result, this.nextSchedule);
  Task? get created => result.created;
}

/// Đặt lại nhắc cho các việc đang chờ [id] (khi [id] xong, mở lại hoặc bị xoá).
Future<void> rescheduleDependents(int id) async {
  try {
    final db = AppDatabase.instance;
    for (final d in await db.dependentsOf(id)) {
      final t = await db.getTask(d);
      if (t != null && t.deletedAt == null) await NotificationService.instance.schedule(t);
    }
  } catch (e) {
    debugPrint('Không đặt lại nhắc cho việc đang chờ: $e');
  }
}

/// Hoãn thông báo của việc [id] tới [until] và lưu lại thời điểm hoãn.
Future<(Task?, ScheduleResult?)> snoozeAndSchedule(int id, DateTime until) async {
  final task = await AppDatabase.instance.snoozeTask(id, until);
  if (task == null) return (null, null);
  return (task, await NotificationService.instance.schedule(task));
}

/// 5.2: mã thói quen trong payload `habit:<id>`.
int? habitIdFromPayload(String? payload) =>
    payload != null && payload.startsWith('habit:') ? int.tryParse(payload.substring(6)) : null;

/// 5.2: nút "Đã làm" trên thông báo thói quen: ghi như bấm nhanh trong app
/// (thói quen đếm +1, thói quen phút cộng đủ số phút mục tiêu), rồi đặt lại
/// nhắc (hôm nay đã đạt thì lần nhắc kế tiếp là tuần sau).
Future<bool> logHabitFromNotification(int habitId, {DateTime? now}) async {
  try {
    final db = AppDatabase.instance;
    final at = now ?? DateTime.now();
    final habit = (await db.getHabits()).where((h) => h.id == habitId).firstOrNull;
    if (habit == null) return false;
    final day = dayKey(at);
    final logs = await db.getHabitLogs(since: DateTime(at.year, at.month, at.day));
    final cur = logs[habitId]?[day] ?? 0;
    final add = habit.kind == HabitKind.count ? 1 : habit.target;
    await db.setHabitValue(habitId, day, cur + add, now: at);
    final svc = NotificationService.instance;
    await svc.cancelHabit(habitId);
    await svc.scheduleHabit(habit, at, doneToday: cur + add >= habit.target);
    return true;
  } catch (e) {
    debugPrint('Không ghi được thói quen từ thông báo: $e');
    return false;
  }
}

/// Xử lý nút Xong / Hoãn trên thông báo.
Future<void> handleResponse(NotificationResponse r) async {
  if (r.actionId == actionHabitDone) {
    final hid = habitIdFromPayload(r.payload);
    if (hid != null) await logHabitFromNotification(hid);
    return;
  }
  final id = taskIdFromPayload(r.payload);
  if (id == null) return;
  try {
    switch (r.actionId) {
      case actionDone:
        await completeAndSchedule(id);
      case actionSnooze5:
        await snoozeAndSchedule(id, DateTime.now().add(const Duration(minutes: 5)));
      case actionSnooze10:
        await snoozeAndSchedule(id, DateTime.now().add(const Duration(minutes: 10)));
      case actionSnooze30:
        await snoozeAndSchedule(id, DateTime.now().add(const Duration(minutes: 30)));
      case actionSnooze60:
        await snoozeAndSchedule(id, DateTime.now().add(const Duration(hours: 1)));
      case actionContextLater:
        break; // Chỉ đóng thông báo.
    }
  } catch (e) {
    debugPrint('Không xử lý được nút trên thông báo: $e');
  }
}

/// Chạy khi bấm nút trên thông báo lúc app đang tắt.
@pragma('vm:entry-point')
Future<void> onBackgroundResponse(NotificationResponse r) async {
  await initTimezone();
  // 5.1: lần chạy nền không có AppState. Nạp cách nhắc và quyền nhắc chính
  // xác trước, nếu không "Hoãn 10 phút" lúc app tắt sẽ thành nhắc lệch giờ,
  // bỏ qua giờ yên tĩnh và không nhắc lại.
  final svc = NotificationService.instance;
  try {
    svc.applySettings(await AppDatabase.instance.getAllSettings());
    await svc.permissions();
  } catch (e) {
    debugPrint('Không đọc được cài đặt nhắc ở nền: $e');
  }
  await handleResponse(r);
  // 5.2: widget phải thấy ngay việc vừa xong / vừa hoãn.
  await pushWidgetsViaFile();
}

String _hhmm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
