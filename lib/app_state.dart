import 'online/online_service.dart';
import 'online/sharing.dart';
import 'online/sync.dart' show resetSyncState;

import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import 'data/backup_format.dart';
import 'data/backup_crypto.dart';
import 'data/crash_log.dart';
import 'data/companion_db.dart';
import 'data/companion_models.dart';
import 'data/database.dart';
import 'data/lock.dart';
import 'data/models.dart';
import 'data/notifications.dart';
import 'data/planner_extra.dart';
import 'data/planner_models.dart';
import 'data/auto_backup.dart';
import 'data/countdown.dart';
import 'data/deps.dart';
import 'data/v8_db.dart';
import 'data/vi_text.dart';
import 'version.dart';
import 'data/season.dart';
import 'data/sample_data.dart';
import 'ui/palette.dart';
import 'ui/custom_theme.dart';
import 'ui/fonts.dart';
import 'ui/feature_tips.dart';
import 'google/drive_backup.dart';
import 'data/calendar_export.dart';
import 'google/google_auth.dart';
import 'online/http.dart' show OfflineException;
import 'data/platform_bridge.dart';
import 'data/attachments.dart';
import 'data/context_triggers.dart';
import 'data/device_calendar.dart';

/// Các khu vực trên màn Hôm nay (theo thứ tự mặc định).
const defaultTodaySections = ['next', 'top', 'progress', 'tasks', 'countdown', 'habits', 'notes', 'companion'];
const todaySectionNames = {
  'next': 'Tiếp theo',
  'top': 'Ba việc quan trọng',
  'progress': 'Tiến độ',
  'tasks': 'Danh sách việc',
  'habits': 'Thói quen',
  'notes': 'Ghi chú đã ghim',
  'countdown': 'Đếm ngược',
  'companion': 'Góc đồng hành (thu gọn)',
};

/// Đọc thứ tự khu vực đã lưu; thiếu khu vực nào thì thêm vào cuối, lạ thì bỏ.
List<String> parseSections(String? raw) {
  final out = <String>[];
  for (final k in (raw ?? '').split(',')) {
    if (defaultTodaySections.contains(k) && !out.contains(k)) out.add(k);
  }
  for (final k in defaultTodaySections) {
    if (!out.contains(k)) out.add(k);
  }
  return out;
}

/// Kết quả một thao tác trên nhiều việc.
class BulkResult {
  final int changed; // Số việc đã đổi.
  final int failed; // Số việc không lưu được.
  final int reminderFailed; // Số việc đã lưu nhưng không đặt được lời nhắc.
  const BulkResult(this.changed, {this.failed = 0, this.reminderFailed = 0});
}

/// Kết quả khôi phục: tách riêng lỗi dữ liệu với lỗi đặt lại thông báo.
class RestoreOutcome {
  final String safetyBackupPath;
  final int tasks;
  final int notes;
  final int habits;
  final int reminderFailed;
  const RestoreOutcome({
    required this.safetyBackupPath,
    required this.tasks,
    required this.notes,
    this.habits = 0,
    required this.reminderFailed,
  });
}

/// Chưa lưu được phiên tập trung trước nên chưa bắt đầu phiên mới.
class FocusSaveException implements Exception {
  final String message;
  const FocusSaveException(this.message);
  @override
  String toString() => message;
}

/// Không tạo được bản dự phòng nên chưa khôi phục.
class SafetyBackupException implements Exception {
  final Object cause;
  const SafetyBackupException(this.cause);
}

/// Báo cáo lần đặt lại toàn bộ lời nhắc gần nhất.
class ScheduleReport {
  final DateTime at;
  final int total;
  final int failed;
  const ScheduleReport(this.at, this.total, this.failed);
}

/// Một lần đặt lại lời nhắc (5.1), hiện trong màn "Kiểm tra lời nhắc".
class RescheduleLogEntry {
  final DateTime at;
  final String reason;
  final int total;
  final int failed;
  const RescheduleLogEntry(this.at, this.reason, this.total, this.failed);

  String get reasonText => switch (reason) {
        'boot' => 'Sau khi khởi động lại máy',
        'update' => 'Sau khi cập nhật app',
        'time' => 'Sau khi đổi giờ trên máy',
        'timezone' => 'Sau khi đổi múi giờ',
        'exact' => 'Khi quyền báo thức chính xác thay đổi',
        'permission' => 'Khi quyền thông báo được bật lại',
        'restore' => 'Sau khi khôi phục dữ liệu',
        'settings' => 'Sau khi đổi cài đặt nhắc',
        'daily' => 'Nạp lời nhắc cho những ngày tới (hằng ngày)',
        _ => 'Bạn bấm đặt lại',
      };

  Map<String, Object> toJson() => {'at': at.toIso8601String(), 'why': reason, 'n': total, 'f': failed};

  static List<RescheduleLogEntry> parseList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      return [
        for (final e in (jsonDecode(raw) as List).whereType<Map>())
          if (DateTime.tryParse('${e['at']}') case final at?)
            RescheduleLogEntry(at, '${e['why'] ?? ''}', (e['n'] as num?)?.toInt() ?? 0, (e['f'] as num?)?.toInt() ?? 0),
      ];
    } catch (_) {
      return [];
    }
  }

  static String encodeList(List<RescheduleLogEntry> list) => jsonEncode([for (final e in list) e.toJson()]);
}

/// Trạng thái chung của app: việc, việc con, nhãn, ghi chú và cài đặt.
class AppState extends ChangeNotifier {
  final _db = AppDatabase.instance;
  final _notif = NotificationService.instance;

  /// Phần trực tuyến (GĐ7). Null khi chưa cấu hình máy chủ: mọi mục trực
  /// tuyến bị ẩn và app chạy hoàn toàn ngoại tuyến.
  OnlineService? online;

  /// Danh sách đang chia sẻ (theo id danh sách) và người đã làm xong việc
  /// trong danh sách chia sẻ (theo id việc). Rỗng khi không dùng trực tuyến.
  Map<int, SharedInfo> sharedLists = {};
  Map<int, String> sharedDoneBy = {};

  @override
  void notifyListeners() {
    super.notifyListeners();
    online?.scheduleSync();
  }

  List<Task> _tasks = [];
  Map<int, Task>? _byId;
  List<Task> get tasks => _tasks;

  /// Gán danh sách việc mới; bảng tra theo mã được dựng lại khi cần.
  set tasks(List<Task> v) {
    _tasks = v;
    _byId = null;
  }
  List<Note> notes = [];

  /// Ảnh của từng ghi chú (theo mã ghi chú).
  Map<int, List<NoteImage>> noteImages = {};
  String imagesDir = '';

  /// 5.4: tệp đính kèm theo mã việc, và thư mục chứa chúng.
  Map<int, List<TaskAttachment>> attachments = {};
  String attachmentsDir = '';
  List<PlanTemplate> planTemplates = [];
  List<TagInfo> tagInfos = [];
  Map<int, List<Subtask>> subtasks = {};
  List<Task> trash = [];
  List<TaskTemplate> userTemplates = [];
  List<Habit> habits = [];
  Map<int, Map<int, int>> habitLogs = {};
  List<FocusSession> focusSessions = [];
  FocusTimer? focus;
  List<TaskList> lists = [];
  Map<String, NotebookMeta> notebookMeta = {};
  List<DayReview> reviews = [];
  List<GardenPlant> garden = [];
  bool loading = true;

  /// Lỗi lưu phiên tập trung gần nhất (null = không lỗi). Trạng thái phiên vẫn
  /// được giữ để thử lại; mở lại app cũng tự thử lại.
  String? focusError;

  /// Lỗi đọc dữ liệu gần nhất (đã có dữ liệu cũ thì vẫn giữ để hiển thị).
  String? loadError;

  // Cài đặt (lưu trong bảng settings, không sao lưu).
  ThemeMode themeMode = ThemeMode.system;
  bool notesAsGrid = true;
  DateTime? lastBackupAt;
  bool permissionAsked = false;

  // Cá nhân hoá.
  int themeSeed = brandSeed;
  bool compact = false;
  bool showHabits = true;
  bool showFocus = true;

  /// 5.2: hiện sự kiện trong lịch của máy (Google Calendar…) trên tab Lịch.
  bool deviceCalendarOn = false;
  DeviceCalendar? _deviceCalendar;
  DeviceCalendar get deviceCalendar =>
      _deviceCalendar ??= DeviceCalendar(PlatformBridge.instance.calendarEvents)..addListener(notifyListeners);

  /// Kiểm thử: thay nguồn đọc lịch.
  set deviceCalendar(DeviceCalendar c) {
    _deviceCalendar?.removeListener(notifyListeners);
    _deviceCalendar = c..addListener(notifyListeners);
  }

  /// Sự kiện của lịch trên máy trong ngày [day] (rỗng nếu đang tắt).
  List<DeviceEvent> eventsOn(DateTime day) => deviceCalendarOn ? deviceCalendar.eventsOn(day) : const [];
  bool showPinnedOnToday = true;
  int focusWorkMin = 25;
  int focusBreakMin = 5;
  bool focusSound = true;

  // Lời nhắc tách riêng với việc ẩn mô-đun: ẩn Thói quen khỏi màn hình
  // không tắt lời nhắc, và ngược lại.
  bool habitReminders = true;
  bool focusAlerts = true;

  // Trải nghiệm.
  bool showCompanion = true;
  bool effects = true; // Hiệu ứng mừng / chuyển động trang trí.
  bool haptics = true;
  String gardenKind = 'mam';

  /// Khoá app và ghi chú bí mật (xem data/lock.dart).
  LockController lock = LockController();

  // ---- 5.5: Mật khẩu cho file sao lưu (xem data/backup_crypto.dart) ----
  BackupKeyStore backupKeys = BackupKeyStore();
  BackupKey? _backupKey;
  bool get backupPasswordOn => _backupKey != null;

  Future<void> loadBackupKey() async {
    _backupKey = await backupKeys.read();
  }

  Future<void> setBackupPassword(String password) async {
    final k = await BackupCrypto.derive(password);
    await backupKeys.write(k);
    _backupKey = k;
    notifyListeners();
  }

  Future<void> clearBackupPassword() async {
    await backupKeys.clear();
    _backupKey = null;
    notifyListeners();
  }

  /// Bản sẽ ra ngoài máy: mã hoá nếu đã đặt mật khẩu.
  Future<Map<String, Object?>> sealForOutside(Map<String, Object?> data) async {
    final k = _backupKey;
    return k == null ? data : BackupCrypto.seal(data, k);
  }

  /// Mở bản mã hoá bằng khoá đang cất trên máy (cùng mật khẩu thì không cần hỏi).
  Future<Map<String, dynamic>?> openWithSavedKey(Map wrapper) async {
    final k = _backupKey;
    if (k == null || wrapper['salt'] != base64Encode(k.salt) || wrapper['iter'] != k.iterations) return null;
    try {
      return await BackupCrypto.openWithKey(wrapper, k);
    } on WrongBackupPassword {
      return null;
    }
  }

  // Góc đồng hành (xem data/companion_models.dart).
  CompanionData companion = const CompanionData();

  /// Hiện Góc đồng hành và nhận Hạt nắng. Tắt = tắt trò chơi hoá; dữ liệu,
  /// thành quả và lời nhắc vẫn giữ nguyên.
  bool cornerVisible = true;

  /// 'garden', 'pet', 'both', 'later' hoặc '' (chưa chọn).
  String companionMode = '';

  /// Nhân vật chính trên Hôm nay / Tập trung: 'plant' (Bạn Mầm) hoặc 'pet'.
  String mainCharacter = 'plant';
  bool charOnToday = true;
  bool charOnFocus = true;
  bool petSound = false; // Không phát âm thanh mặc định.
  /// Phần thưởng gần nhất (để hiện phản hồi ngắn, không mở hộp thoại).
  RewardGrant? lastReward;

  bool get companionChosen => companionMode.isNotEmpty;
  bool get showGarden => cornerVisible && (companionMode == 'garden' || companionMode == 'both');
  bool get showPet => cornerVisible && (companionMode == 'pet' || companionMode == 'both');
  Pet? get pet => companion.pet;

  /// Bé mèo là nhân vật chính và đang hiện.
  bool get petIsMain => showPet && pet != null && mainCharacter == 'pet';
  List<String> todaySections = [...defaultTodaySections];
  Set<String> hiddenTodaySections = {};
  bool onboarded = true;

  /// 5.1: mã các mục dữ liệu mẫu còn trong app (rỗng = không có).
  SampleIds sampleIds = SampleIds.empty;
  bool widgetPrivate = false; // Widget chỉ hiện số lượng, không hiện tên.

  /// Lời nhắc thói quen đặt không được (null = chưa thử).
  int habitReminderFailed = 0;

  PermissionInfo permission = const PermissionInfo();
  ScheduleReport? lastScheduleReport;

  /// 5.1: nhật ký các lần đặt lại lời nhắc (mới nhất trước, tối đa 8).
  List<RescheduleLogEntry> rescheduleLog = [];

  /// Đọc múi giờ hiện tại của máy (thay được trong kiểm thử). Null = không rõ.
  Future<String?> Function() timezoneProbe = probeTimezone;

  /// Gọi sau mỗi lần đọc lại dữ liệu (để cập nhật widget màn hình chính).
  Future<void> Function(AppState state)? onDataChanged;

  /// Nơi cần mở (khi người dùng chạm vào thông báo, widget hoặc chia sẻ).
  final openRequests = StreamController<OpenTarget>.broadcast();
  OpenTarget? pendingOpen;

  /// Chế độ chọn nhiều việc: null = không chọn.
  final selection = ValueNotifier<Set<int>?>(null);

  /// Các việc đang được xử lý, để bỏ qua thao tác bấm lặp lại quá nhanh.
  final Set<int> _busy = {};
  bool isBusy(int? id) => id != null && _busy.contains(id);

  Timer? _tick;
  AppLifecycleListener? _lifecycle;

  /// Đồng hồ (thay được trong kiểm thử).
  DateTime Function() clock = DateTime.now;
  DateTime get now => clock();

  Future<void> load() async {
    try {
      await _loadTaskPart();
      await _loadNotePart();
      imagesDir = await _db.imagesDir;
      planTemplates = await _db.getPlanTemplates();
      countdowns = await _db.getCountdowns();
      tagInfos = await _db.getTags();
      if (online != null) {
        try {
          final (l, d) = await loadSharedInfo(await _db.db);
          sharedLists = l;
          sharedDoneBy = d;
        } catch (_) {}
      }
      // 5.3: đọc mọi cài đặt trong một lượt thay vì từng mục.
      final s = await _db.getAllSettings();
      themeMode = ThemeMode.values.asNameMap()[s['theme']] ?? ThemeMode.system;
      widgetAppColors = s['widget_colors'] == 'app';
      tipsOn = s['tips_on'] != '0';
      tipsSeen = {for (final x in (s['tips_seen'] ?? '').split(',')) if (x.isNotEmpty) x};
      _tipsDay = int.tryParse(s['tips_day'] ?? '') ?? 0;
      notesAsGrid = s['notes_view'] != 'list';
      voiceExplained = s['voice_explained'] == '1';
      _notif.alarmsEnabled = s['alarms_on'] != '0';
      roundupOn = s['roundup_on'] != '0';
      _gentleDay = int.tryParse(s['gentle_day'] ?? '') ?? 0;
      _moodDay = int.tryParse(s['mood_day'] ?? '') ?? 0;
      _moodValue = s['mood_value'] ?? '';
      focusAmbient = s['focus_ambient'] ?? 'off';
      autoBackupOn = s['auto_backup'] != '0';
      lastAutoBackupAt = DateTime.tryParse(s['auto_backup_at'] ?? '');
      backupFolderUri = switch (s['backup_folder']) { final v? when v.isNotEmpty => v, _ => null };
      backupFolderName = s['backup_folder_name'];
      roundupMinute = int.tryParse(s['roundup_minute'] ?? '') ?? 21 * 60;
      try {
        recentSearches = (jsonDecode(s['search_recent'] ?? '[]') as List).whereType<String>().take(5).toList();
      } catch (_) {
        recentSearches = [];
      }
      lastBackupAt = DateTime.tryParse(s['last_backup_at'] ?? '');
      permissionAsked = s['perm_asked'] == '1';
      userTemplates = await _db.getTemplates();
      habits = await _db.getHabits();
      habitLogs = await _db.getHabitLogs(since: DateTime(now.year, now.month, now.day - 400));
      focusSessions = await _db.getFocusSessions(since: DateTime(now.year, now.month, now.day - 400));
      themeSeed = int.tryParse(s['seed'] ?? '') ?? brandSeed;
      // 5.1: chủ đề theo mã; người nâng cấp giữ đúng màu đã chọn từ "seed".
      paletteId = s['palette'] ?? paletteFromSeed(themeSeed).id;
      customThemes = CustomTheme.parseList(s['custom_themes']);
      fontId = fontById(s['font']).id;
      recentColors = _parseRecentColors(s['recent_colors']);
      bgImage = switch (s['bg_image']) { final v? when v.isNotEmpty => v, _ => null };
      bgDim = (int.tryParse(s['bg_dim'] ?? '') ?? 35).clamp(0, 85);
      bgBlur = (int.tryParse(s['bg_blur'] ?? '') ?? 0).clamp(0, 20);
      bgAll = s['bg_scope'] == 'all';
      notebookColors = _parseColorMap(s['notebook_colors']);
      _loadGoogleSettings(s);
      _loadCalendarExport(s);
      seasonSetting = s['season'] ?? 'off';
      glass = s['glass'] != '0';
      nextOnly = s['today_mode'] == 'next';
      doneGroupOpen = s['today_done_open'] == '1';
      compact = s['density'] == 'compact';
      showHabits = s['show_habits'] != '0';
      showFocus = s['show_focus'] != '0';
      deviceCalendarOn = s['device_cal'] == '1';
      showPinnedOnToday = s['show_pinned_today'] != '0';
      focusWorkMin = (int.tryParse(s['focus_work'] ?? '') ?? 25).clamp(1, 180);
      focusBreakMin = (int.tryParse(s['focus_break'] ?? '') ?? 5).clamp(1, 60);
      focusSound = s['focus_sound'] != '0';
      focus = FocusTimer.tryParse(s['focus_state']);
      habitReminders = s['habit_reminders'] != '0';
      focusAlerts = s['focus_alerts'] != '0';
      showCompanion = s['companion'] != '0';
      effects = s['effects'] != '0';
      haptics = s['haptics'] != '0';
      gardenKind = s['garden_kind'] ?? 'mam';
      cornerVisible = s['companion_corner'] != '0';
      mainCharacter = s['companion_main'] == 'pet' ? 'pet' : 'plant';
      charOnToday = s['char_today'] != '0';
      charOnFocus = s['char_focus'] != '0';
      petSound = s['pet_sound'] == '1';
      todaySections = parseSections(s['today_sections']);
      hiddenTodaySections = (s['today_hidden'] ?? '').split(',').where((e) => e.isNotEmpty).toSet();
      widgetPrivate = s['widget_private'] == '1';
      _notif.applySettings(s);
      rescheduleLog = RescheduleLogEntry.parseList(s['resched_log']);
      // 5.3: người chỉ dùng thói quen hay đếm ngược cũng là đã dùng app.
      onboarded = s['onboarded'] == '1' || tasks.isNotEmpty || notes.isNotEmpty || habits.isNotEmpty || countdowns.isNotEmpty;
      sampleIds = SampleIds.parse(s['sample_data']);
      storySeen = int.tryParse(s['story_seen'] ?? '');
      if ((s['startup_ms'] ?? '').split(',') case [final a, final b]) {
        final x = int.tryParse(a), y = int.tryParse(b);
        if (x != null && y != null) lastStartup ??= (x, y);
      }
      lists = await _db.getLists();
      notebookMeta = {for (final m in await _db.getNotebookMeta()) m.name: m};
      reviews = await _db.getReviews();
      companionMode = s['companion_mode'] ?? '';
      if (!const {'garden', 'pet', 'both', 'later'}.contains(companionMode)) {
        companionMode = '';
        // Nâng cấp từ bản cũ: giữ nguyên vườn và lựa chọn bật/tắt vườn,
        // không bắt chọn lại hay làm hướng dẫn mới.
        if (onboarded || garden.isNotEmpty) {
          companionMode = s['garden'] == '0' ? 'later' : 'garden';
          await _db.setSetting('companion_mode', companionMode);
        }
      }
      loadError = null;
    } catch (e) {
      debugPrint('Không đọc được dữ liệu: $e');
      loadError = 'Không đọc được dữ liệu trên máy.';
    }
    _afterLoad();
  }

  void _afterLoad() {
    loading = false;
    notifyListeners();
    _scheduleCalendarSync();
    _pushContextWatch();
    _scheduleTick();
    onDataChanged?.call(this);
    unawaited(_scheduleRoundup());
  }

  /// Phần dữ liệu đổi khi thao tác với việc: việc, checklist, việc chờ,
  /// thùng rác, cùng phần thưởng (Hạt nắng, vườn) có thể đổi khi xong việc.
  Future<void> _loadTaskPart() async {
    tasks = await _db.getTasks();
    subtasks = await _db.getAllSubtasks();
    deps = await _db.getDeps();
    trash = await _db.getTrash();
    garden = await _db.getGarden();
    companion = await _db.getCompanion(now);
    await _loadAttachments();
    contexts = await _db.getContexts();
  }

  // ---- Nhắc theo ngữ cảnh (5.4) ----

  Map<int, ContextTrigger> contexts = {};
  String? _lastWatch;

  /// Hàm báo phần Android (thay được trong kiểm thử).
  Future<void> Function({required bool charge, required List<String> bluetooth}) contextWatch =
      PlatformBridge.instance.contextWatch;

  ContextTrigger? contextOf(int? taskId) => taskId == null ? null : contexts[taskId];

  Future<void> setTaskContext(int taskId, ContextTrigger? c) async {
    await _db.setContext(taskId, c);
    contexts = await _db.getContexts();
    _pushContextWatch();
    notifyListeners();
  }

  void _pushContextWatch() {
    final spec = watchSpec(tasks, contexts);
    final key = '${spec.charge}|${spec.bluetooth.join(',')}';
    if (key == _lastWatch) return;
    _lastWatch = key;
    unawaited(contextWatch(charge: spec.charge, bluetooth: spec.bluetooth).catchError((_) {}));
  }

  /// Phần Android báo vừa cắm sạc ('charge') hoặc vừa nối Bluetooth ('bt:<địa chỉ>').
  /// Hiện thông báo cho các việc đang chờ ngữ cảnh đó. Trả về số việc đã nhắc.
  Future<int> handleContextEvent(String event) async {
    final due = dueForEvent(tasks, contexts, event, now);
    var n = 0;
    for (final (t, c) in due) {
      final why = c.kind == ContextKind.charge
          ? 'Bạn vừa cắm sạc'
          : 'Vừa nối ${c.deviceName.isEmpty ? 'Bluetooth' : c.deviceName}';
      if (await _notif.showContext(t, why)) {
        await _db.markContextFired(t.id!, now);
        n++;
      }
    }
    if (n > 0) contexts = await _db.getContexts();
    return n;
  }

  Future<void> _loadAttachments() async {
    final map = <int, List<TaskAttachment>>{};
    for (final a in await _db.getAttachments()) {
      (map[a.taskId] ??= []).add(a);
    }
    attachments = map;
    if (attachmentsDir.isEmpty) attachmentsDir = await _db.attachmentsDir;
  }

  List<TaskAttachment> attachmentsOf(int? taskId) => taskId == null ? const [] : (attachments[taskId] ?? const []);

  String attachmentPath(TaskAttachment a) => p.join(attachmentsDir, a.file);

  /// Gắn tệp từ [bytes] (ảnh chụp, tệp chọn trong máy).
  Future<TaskAttachment> addAttachment(int taskId, List<int> bytes, {required String name, AttachKind? kind}) async {
    final a = await _db.addAttachment(taskId, bytes, now, name: name, kind: kind);
    await _loadAttachments();
    notifyListeners();
    return a;
  }

  /// Đường dẫn để ghi âm thẳng vào thư mục đính kèm.
  Future<String> newRecordingPath() => _db.newAttachmentPath('ghi_am.m4a', now);

  /// Gắn bản ghi âm đã ghi xong ở [path].
  Future<TaskAttachment> addRecording(int taskId, String path, int durationMs) async {
    final t = now;
    String two(int n) => n.toString().padLeft(2, '0');
    final a = await _db.addAttachmentFile(taskId, path, t,
        kind: AttachKind.audio, name: 'Ghi âm ${two(t.hour)}:${two(t.minute)} ${two(t.day)}/${two(t.month)}', durationMs: durationMs);
    await _loadAttachments();
    notifyListeners();
    return a;
  }

  Future<void> removeAttachment(int id) async {
    await _db.removeAttachment(id);
    await _loadAttachments();
    notifyListeners();
  }

  Future<void> renameAttachment(int id, String name) async {
    await _db.renameAttachment(id, name);
    await _loadAttachments();
    notifyListeners();
  }

  Future<void> _loadNotePart() async {
    notes = await _db.getNotes();
    final images = <int, List<NoteImage>>{};
    for (final i in await _db.getNoteImages()) {
      (images[i.noteId] ??= []).add(i);
    }
    noteImages = images;
  }

  /// 5.3: đọc lại một phần thay vì cả [load] (khoảng 30 lượt đọc) sau mỗi thao tác.
  /// Lỗi thì quay về đọc lại toàn bộ.
  Future<void> _reload(Future<void> Function() part) async {
    if (loadError != null) return load();
    try {
      await part();
    } catch (e) {
      debugPrint('Đọc lại một phần lỗi, đọc lại toàn bộ: $e');
      return load();
    }
    _afterLoad();
  }

  /// Đọc lại phần việc (sau khi thêm, sửa, xong, hoãn, xoá việc).
  Future<void> reloadTasks() => _reload(_loadTaskPart);

  /// Đọc lại phần ghi chú.
  Future<void> reloadNotes() => _reload(_loadNotePart);

  /// Đọc lại phần thói quen (nhật ký 400 ngày và phần thưởng).
  Future<void> reloadHabits() => _reload(() async {
    habits = await _db.getHabits();
    habitLogs = await _db.getHabitLogs(since: DateTime(now.year, now.month, now.day - 400));
    garden = await _db.getGarden();
    companion = await _db.getCompanion(now);
  });

  // ---- Sao lưu tự động ----

  bool autoBackupOn = true;
  DateTime? lastAutoBackupAt;

  /// 5.1: thư mục người dùng chọn để chép thêm bản tự động (Storage Access Framework).
  String? backupFolderUri;
  String? backupFolderName;

  Future<bool> chooseBackupFolder() async {
    final uri = await PlatformBridge.instance.pickBackupFolder();
    if (uri == null) return false;
    backupFolderUri = uri;
    backupFolderName = await PlatformBridge.instance.backupFolderLabel(uri) ?? 'Thư mục đã chọn';
    await _db.setSetting('backup_folder', uri);
    await _db.setSetting('backup_folder_name', backupFolderName!);
    notifyListeners();
    await maybeAutoBackup(force: true);
    return true;
  }

  Future<void> clearBackupFolder() async {
    backupFolderUri = null;
    backupFolderName = null;
    await _db.setSetting('backup_folder', '');
    await _db.setSetting('backup_folder_name', '');
    notifyListeners();
  }
  String? autoBackupError; // Lỗi lần gần nhất (hiện trong Cài đặt).

  Future<void> setAutoBackup(bool on) async {
    autoBackupOn = on;
    notifyListeners();
    await _db.setSetting('auto_backup', on ? '1' : '0');
    if (on) await maybeAutoBackup();
  }

  /// Sao lưu tự động nếu đã đủ 7 ngày. [force] = sao lưu ngay.
  /// Trả về false nếu lỗi (lỗi được ghi lại, không bao giờ báo thành công giả).
  Future<bool> maybeAutoBackup({bool force = false}) async {
    if (!force && (!autoBackupOn || !autoBackupDue(lastAutoBackupAt, now))) return true;
    try {
      final f = await _db.writeAutoBackup(now);
      lastAutoBackupAt = f.at;
      autoBackupError = null;
      await _db.setSetting('auto_backup_at', f.at.toIso8601String());
      final folder = backupFolderUri;
      if (folder != null && folder.isNotEmpty) {
        try {
          var bytes = await File(f.path).readAsBytes();
          if (_backupKey != null) {
            final plain = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
            bytes = utf8.encode(jsonEncode(await sealForOutside(plain)));
          }
          await PlatformBridge.instance.writeBackupToFolder(folder, f.path.split(RegExp(r'[\\/]')).last, bytes,
              keep: autoBackupKeep);
        } catch (e) {
          debugPrint('Chép sao lưu ra thư mục lỗi: $e');
          autoBackupError = 'Đã sao lưu trong máy, nhưng chưa chép được ra thư mục "${backupFolderName ?? ''}". '
              'Bấm "Chọn lại thư mục" để cấp quyền lại.';
          notifyListeners();
          return false;
        }
      }
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Sao lưu tự động lỗi: $e');
      autoBackupError =
          'Lần sao lưu tự động lúc ${now.hour}:${now.minute.toString().padLeft(2, '0')} không thành công (có thể bộ nhớ đầy).';
      notifyListeners();
      return false;
    }
  }

  Future<List<AutoBackupFile>> autoBackups() => _db.listAutoBackups();

  // ---- Ngày nhẹ nhàng ----

  int _gentleDay = 0;

  /// Hôm nay đang bật "Ngày nhẹ nhàng" (tự tắt sang ngày mới).
  bool get gentleToday => _gentleDay == dayKey(now);

  Future<void> setGentleToday(bool on) async {
    _gentleDay = on ? dayKey(now) : 0;
    notifyListeners();
    await _db.setSetting('gentle_day', '$_gentleDay');
  }

  // ---- Check-in năng lượng đầu ngày (Mental Wellness nhẹ nhàng) ----

  int _moodDay = 0;
  String _moodValue = ''; // 'high' | 'normal' | 'tired'

  /// Năng lượng hôm nay người dùng vừa check-in (tự làm mới sang ngày mới).
  String? get todayMood => _moodDay == dayKey(now) && _moodValue.isNotEmpty ? _moodValue : null;

  Future<void> setTodayMood(String? mood) async {
    final clean = mood == null || mood.isEmpty ? '' : mood;
    _moodDay = clean.isEmpty ? 0 : dayKey(now);
    _moodValue = clean;
    notifyListeners();
    try {
      await _db.setSetting('mood_day', '$_moodDay');
      await _db.setSetting('mood_value', _moodValue);
    } catch (_) {}
  }

  /// Tối đa 3 việc cho Ngày nhẹ nhàng: ba việc quan trọng đã chọn, nếu chưa
  /// đủ thì thêm việc quá hạn / hôm nay theo ưu tiên và giờ.
  List<Task> get gentleTasks {
    final picked = <Task>[...topTasksOn(now)];
    final pool = [...overdue, ...today]
      ..sort((a, b) {
        final p = b.priority.index.compareTo(a.priority.index);
        if (p != 0) return p;
        return (a.remindBase ?? a.dueAt!).compareTo(b.remindBase ?? b.dueAt!);
      });
    for (final t in pool) {
      if (picked.length >= 3) break;
      if (!picked.any((x) => x.id == t.id)) picked.add(t);
    }
    return picked.take(3).toList();
  }

  // ---- Gom việc cuối ngày ----

  bool roundupOn = true;
  int roundupMinute = 21 * 60;
  String _roundupKey = '';

  Future<void> setRoundup({bool? on, int? minute}) async {
    if (on != null) roundupOn = on;
    if (minute != null) roundupMinute = minute.clamp(0, 1439);
    notifyListeners();
    await _db.setSetting('roundup_on', roundupOn ? '1' : '0');
    await _db.setSetting('roundup_minute', '$roundupMinute');
    _roundupKey = '';
    await _scheduleRoundup();
  }

  Future<void> _scheduleRoundup() async {
    final next = roundupOn ? nextRoundup(now, roundupMinute, (d) => leftOn(d).length) : null;
    final key = next == null ? 'off' : '${next.$1.millisecondsSinceEpoch}:${next.$2}';
    if (key == _roundupKey) return; // Không đổi: khỏi đặt lại.
    _roundupKey = key;
    await _notif.scheduleRoundup(next?.$1, count: next?.$2 ?? 0);
  }

  // ---- Đếm ngược ----

  List<Countdown> countdowns = [];

  /// Sự kiện hiện trên Hôm nay, gần nhất trước.
  List<Countdown> get todayCountdowns {
    final list = countdowns.where((c) => c.onToday && c.daysLeft(now) >= 0).toList()
      ..sort((a, b) => a.daysLeft(now).compareTo(b.daysLeft(now)));
    return list;
  }

  Future<Countdown> saveCountdown(Countdown c) async {
    final saved = await _db.saveCountdown(c);
    await _notif.scheduleCountdown(saved, now);
    await load();
    return saved;
  }

  Future<void> deleteCountdown(Countdown c) async {
    await _notif.cancelCountdown(c.id!);
    await _db.deleteCountdown(c.id!);
    await load();
  }

  Future<void> scheduleCountdowns() async {
    for (final c in countdowns) {
      await _notif.scheduleCountdown(c, now);
    }
  }

  /// Khi mở app hoặc quay lại app: dồn các lần lặp bị lỡ, đọc lại dữ liệu
  /// (nút Xong / Hoãn trên thông báo có thể đã đổi dữ liệu khi app chạy nền)
  /// và đặt lại lời nhắc nếu quyền thông báo vừa thay đổi.
  /// 5.2: lần làm mới đầy đủ gần nhất (để quay lại app nhanh hơn).
  DateTime? lastFullRefresh;

  /// 5.2: quay lại app. Nếu vừa làm mới đầy đủ trong 10 phút qua (cùng ngày)
  /// thì chỉ đọc lại dữ liệu (widget / thông báo có thể vừa đổi) và quyền,
  /// không dồn việc lặp, dọn rác, đặt lại nhắc hay kiểm tra sao lưu nữa.
  Future<void> onResume() async {
    // Lịch trên máy có thể vừa đổi (vừa thêm sự kiện trong Google Calendar).
    if (deviceCalendarOn) deviceCalendar.clear();
    final last = lastFullRefresh;
    if (last != null && isSameDay(last, now) && now.difference(last) < const Duration(minutes: 10)) {
      await load();
      await _settleFocus();
      await checkPermissions();
      return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    lastFullRefresh = now;
    try {
      final rolled = await _db.rollForward(now);
      for (final t in rolled) {
        await _notif.schedule(t);
      }
    } catch (e) {
      debugPrint('Không dồn được việc lặp: $e');
    }
    try {
      await _db.purgeTrash(now);
    } catch (_) {}
    try {
      await _db.purgeOrphanImages();
    } catch (_) {}
    try {
      await _db.purgeOrphanAttachments();
    } catch (_) {}
    await load();
    await _settleFocus();
    await checkEnvironment();
    await checkPermissions();
    await scheduleHabits();
    await scheduleCountdowns();
    await maybeAutoBackup();
    unawaited(maybeDriveBackup());
  }

  /// 5.1: vừa cập nhật app hoặc vừa đổi múi giờ thì đặt lại mọi lời nhắc.
  /// (Khi app tắt, phần Android làm việc này qua RescheduleReceiver; đây là
  /// lớp bảo vệ thứ hai khi mở app.)
  Future<void> checkEnvironment() async {
    try {
      final tzId = await timezoneProbe();
      final lastTz = await _db.getSetting('last_tz');
      final lastBuild = await _db.getSetting('last_build');
      String? reason;
      if (lastBuild != '$appBuild') {
        reason = 'update';
      } else if (tzId != null && lastTz != null && lastTz != tzId) {
        reason = 'timezone';
      } else if (await _db.getSetting('resched_day') != '${dayKey(now)}') {
        // 5.2: lời nhắc chỉ được đặt sẵn 14 ngày tới, nên mỗi ngày nạp lại một lần.
        reason = 'daily';
      }
      if (tzId != null && lastTz != tzId) {
        await initTimezone();
        await _set('last_tz', tzId);
      }
      if (reason != null) {
        await _set('last_build', '$appBuild');
        await rescheduleAll(reason: reason);
      }
    } catch (e) {
      debugPrint('Không kiểm tra được múi giờ / phiên bản: $e');
    }
  }

  Future<void> _logReschedule(RescheduleLogEntry e) async {
    // 5.4.1: đọc lại từ DB trước khi ghi: phần chạy nền (sau khi cập nhật app,
    // khởi động lại máy) có thể vừa ghi một dòng mà bản trong bộ nhớ chưa có.
    try {
      final saved = RescheduleLogEntry.parseList(await _db.getSetting('resched_log'));
      if (saved.isNotEmpty) rescheduleLog = saved;
    } catch (_) {}
    rescheduleLog = [e, ...rescheduleLog].take(8).toList();
    try {
      await _db.setSetting('resched_log', RescheduleLogEntry.encodeList(rescheduleLog));
    } catch (_) {}
  }

  /// Đọc lại quyền thông báo. Nếu quyền vừa được bật lại hoặc quyền nhắc
  /// chính xác vừa thay đổi thì đặt lại toàn bộ lời nhắc.
  Future<void> checkPermissions() async {
    final before = permission;
    final after = await _notif.permissions();
    permission = after;
    final turnedOn = before.notifications == false && after.notifications == true;
    final exactChanged = before.exactAlarms != null && before.exactAlarms != after.exactAlarms;
    if (turnedOn || exactChanged) await rescheduleAll(reason: exactChanged ? 'exact' : 'permission');
    notifyListeners();
  }

  Future<PermissionInfo> requestPermissions() async {
    await markPermissionAsked();
    final before = permission;
    permission = await _notif.requestPermissions();
    if (before.notifications != true && permission.notifications == true ||
        before.exactAlarms != permission.exactAlarms) {
      await rescheduleAll(reason: 'permission');
    }
    notifyListeners();
    return permission;
  }

  /// 5.1: bật thông báo. Lần đầu hiện hộp hỏi quyền của hệ thống; nếu
  /// người dùng đã từ chối trước đó (Android không hỏi lại nữa) thì mở thẳng
  /// trang cài đặt thông báo của app.
  Future<void> fixNotifications() async {
    final after = await requestPermissions();
    if (after.notifications == false) await PlatformBridge.instance.openAppNotificationSettings();
  }

  Future<void> markPermissionAsked() async {
    if (permissionAsked) return;
    permissionAsked = true;
    try {
      await _db.setSetting('perm_asked', '1');
    } catch (_) {}
  }

  /// Đặt lại mọi lời nhắc; lưu báo cáo để hiện trong Cài đặt và màn
  /// "Kiểm tra lời nhắc". [reason]: manual, boot, update, time, timezone,
  /// exact, permission, restore.
  Future<ScheduleReport> rescheduleAll({String reason = 'manual'}) async {
    final open = tasks.where((t) => !t.done && t.remindAt != null).length;
    final failed = await _notif.rescheduleAll(tasks, now: now);
    // Huỷ hết ở trên cũng huỷ nhắc thói quen và hẹn giờ tập trung: đặt lại.
    await scheduleHabits();
    await scheduleCountdowns();
    _roundupKey = '';
    await _scheduleRoundup();
    final end = focus?.endsAt();
    if (end != null && end.isAfter(now)) await _alertFocus();
    try {
      await _db.setSetting('resched_day', '${dayKey(now)}');
    } catch (_) {}
    lastScheduleReport = ScheduleReport(now, open, failed);
    await _logReschedule(RescheduleLogEntry(now, reason, open, failed));
    notifyListeners();
    return lastScheduleReport!;
  }

  // ---- Tự cập nhật nhóm việc ----

  void startAutoRefresh() {
    _lifecycle ??= AppLifecycleListener(onResume: onResume);
    _scheduleTick();
  }

  /// Thời điểm gần nhất mà nhóm của một việc sẽ đổi.
  DateTime nextBoundary(DateTime now) {
    var next = DateTime(now.year, now.month, now.day + 1); // Nửa đêm.
    for (final t in tasks) {
      if (t.done) continue;
      for (final d in [t.dueAt, t.snoozedUntil, t.remindAt, t.followingSlot()?.at]) {
        if (d != null && d.isAfter(now) && d.isBefore(next)) next = d;
      }
    }
    return next;
  }

  void _scheduleTick() {
    if (_lifecycle == null) return;
    _tick?.cancel();
    final n = now;
    final wait = nextBoundary(n).difference(n) + const Duration(seconds: 1);
    _tick = Timer(wait, () async {
      // Một lần lặp mới đã tới: dồn việc lặp rồi cập nhật nhóm.
      await refresh();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _calTimer?.cancel();
    _lifecycle?.dispose();
    openRequests.close();
    selection.dispose();
    super.dispose();
  }

  // ---- Cài đặt ----

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await _db.setSetting('theme', mode.name);
  }

  Future<void> _set(String key, String value) async {
    notifyListeners();
    try {
      await _db.setSetting(key, value);
    } catch (e) {
      debugPrint('Không lưu được cài đặt $key: $e');
    }
  }

  Future<void> setThemeSeed(int seed) {
    themeSeed = seed;
    return _set('seed', '$seed');
  }

  // ---- 5.1: Giao diện 2.0 ----

  /// Mã chủ đề màu (xem lib/ui/palette.dart) hoặc 'dynamic' (theo hình nền).
  String paletteId = paletteIndigo.id;

  /// Màu hệ thống (Android 12+) cho chủ đề "Theo hình nền"; null nếu máy không hỗ trợ.
  (Color, Color)? systemColors;

  /// Cài đặt chủ đề mùa: off (mặc định), auto, tet, trungthu, noel.
  String seasonSetting = 'off';

  /// Kính mờ cho thanh tab, tấm trượt, thanh nhập nhanh.
  bool glass = true;

  /// 5.1: chế độ "Chỉ việc tiếp theo" trên màn Hôm nay.
  bool nextOnly = false;

  /// 5.1: nhóm "Đã xong" trên màn Hôm nay đang mở.
  bool doneGroupOpen = false;

  /// 5.1: nhân vật đầu trang phản ứng ngắn khi vừa xong việc (không lưu).
  DateTime? reactedAt;
  bool reactedAllDone = false;
  void react({bool allDone = false}) {
    reactedAt = now;
    reactedAllDone = allDone;
    notifyListeners();
  }

  /// Ngày (dayKey) nhân vật đã vẫy chào buổi sáng, để chỉ vẫy một lần mỗi ngày.
  int? wavedDay;

  /// 5.1: thời gian mở app gần nhất (ms): khung đầu tiên, và lúc dữ liệu đã hiện.
  (int, int)? lastStartup;

  Future<void> recordStartup(int firstFrameMs, int readyMs) {
    lastStartup = (firstFrameMs, readyMs);
    return _set('startup_ms', '$firstFrameMs,$readyMs');
  }

  /// 5.5: số lỗi mới từ lần mở trước (đọc nhật ký lỗi, đánh dấu đã báo).
  Future<int> takeNewCrashes(CrashLog log) async {
    try {
      final list = await log.read();
      final seen = DateTime.tryParse((await _db.getSetting('crash_seen')) ?? '');
      final fresh = list.where((e) => seen == null || e.at.isAfter(seen)).length;
      if (list.isNotEmpty) await _set('crash_seen', list.first.at.toIso8601String());
      return fresh;
    } catch (_) {
      return 0;
    }
  }

  /// 5.1: thứ Hai đã xem / bỏ qua lời mời xem tổng kết tuần (dayKey).
  int? storySeen;

  /// Hôm nay là thứ Hai và chưa xem tổng kết tuần trước.
  bool get weekStoryDue => now.weekday == DateTime.monday && storySeen != dayKey(now);

  Future<void> markStorySeen() {
    storySeen = dayKey(now);
    return _set('story_seen', '$storySeen');
  }

  Future<void> setNextOnly(bool v) {
    nextOnly = v;
    notifyListeners();
    return _set('today_mode', v ? 'next' : 'all');
  }

  Future<void> setDoneGroupOpen(bool v) {
    doneGroupOpen = v;
    notifyListeners();
    return _set('today_done_open', v ? '1' : '0');
  }

  /// Việc đã xong trong hôm nay (không tính lần bỏ qua), mới xong trước.
  List<Task> get doneToday {
    final n = now;
    return tasks.where((t) => t.done && !t.skipped && t.completedAt != null && isSameDay(t.completedAt!, n)).toList()
      ..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));
  }

  /// 5.5: mẹo dùng app (xem ui/feature_tips.dart).
  bool tipsOn = true;
  Set<String> tipsSeen = {};
  int _tipsDay = 0;

  Future<void> setTipsOn(bool v) async {
    tipsOn = v;
    await _set('tips_on', v ? '1' : '0');
  }

  /// Mẹo cho lần mở app hôm nay (mỗi ngày tối đa một mẹo, chưa xem). Đánh
  /// dấu đã xem ngay khi lấy.
  Future<FeatureTip?> takeDailyTip() async {
    if (!tipsOn || !onboarded) return null;
    final today = dayKey(now);
    if (_tipsDay == today) return null;
    final tip = nextTip(tipsSeen);
    if (tip == null) return null;
    tipsSeen = {...tipsSeen, tip.id};
    _tipsDay = today;
    await _set('tips_seen', tipsSeen.join(','));
    await _set('tips_day', '$today');
    return tip;
  }

  /// 5.5: widget màn hình chính dùng màu của app thay vì màu hệ thống.
  bool widgetAppColors = false;

  Future<void> setWidgetAppColors(bool v) async {
    widgetAppColors = v;
    notifyListeners();
    await _set('widget_colors', v ? 'app' : 'system');
    await onDataChanged?.call(this);
  }

  AppPalette get palette {
    if (paletteId == dynamicPaletteId) {
      final c = systemColors;
      if (c != null) return dynamicPalette(c.$1, c.$2);
    }
    if (CustomTheme.isCustomId(paletteId)) {
      final t = customThemeById(paletteId);
      if (t != null) return t.toPalette();
    }
    return paletteById(paletteId) ?? paletteFromSeed(themeSeed);
  }

  // ---- 5.4: Chủ đề của tôi, ảnh nền, màu sổ ghi chú ----

  List<CustomTheme> customThemes = [];

  CustomTheme? customThemeById(String id) {
    for (final t in customThemes) {
      if (t.id == id) return t;
    }
    return null;
  }

  String newCustomThemeId() => '${CustomTheme.prefix}${now.microsecondsSinceEpoch.toRadixString(36)}';

  /// Lưu (thêm hoặc sửa) một chủ đề của tôi; [apply] = dùng ngay.
  Future<void> saveCustomTheme(CustomTheme t, {bool apply = true}) async {
    final i = customThemes.indexWhere((x) => x.id == t.id);
    customThemes = [...customThemes];
    if (i < 0) {
      customThemes.add(t);
    } else {
      customThemes[i] = t;
    }
    if (apply) paletteId = t.id;
    notifyListeners();
    await _set('custom_themes', CustomTheme.encodeList(customThemes));
    if (apply) await _set('palette', t.id);
  }

  /// Xoá chủ đề; đang dùng thì quay về chủ đề mặc định.
  Future<void> deleteCustomTheme(String id) async {
    customThemes = customThemes.where((t) => t.id != id).toList();
    await _set('custom_themes', CustomTheme.encodeList(customThemes));
    if (paletteId == id) {
      await setPalette(paletteIndigo.id);
    } else {
      notifyListeners();
    }
  }

  /// Nhập chủ đề từ mã chia sẻ. Trả về chủ đề đã thêm, hoặc null nếu mã sai.
  Future<CustomTheme?> importThemeCode(String code) async {
    final t = CustomTheme.fromShareCode(code, id: newCustomThemeId());
    if (t == null) return null;
    await saveCustomTheme(t);
    return t;
  }

  /// Ảnh nền (đường dẫn tệp trong thư mục của app), độ tối phủ lên (%),
  /// độ mờ (px), và phạm vi: chỉ màn Hôm nay hay mọi màn.
  String? bgImage;
  int bgDim = 35;
  int bgBlur = 0;
  bool bgAll = false;

  /// Chép ảnh người dùng chọn vào thư mục của app rồi dùng làm nền.
  Future<void> setBackgroundImage(List<int> bytes, {String ext = 'jpg'}) async {
    final dir = Directory(p.join(p.dirname(await _db.imagesDir), 'backgrounds'));
    await dir.create(recursive: true);
    final old = bgImage;
    final f = File(p.join(dir.path, 'bg_${now.millisecondsSinceEpoch}.$ext'));
    await f.writeAsBytes(bytes, flush: true);
    bgImage = f.path;
    notifyListeners();
    await _set('bg_image', f.path);
    if (old != null && old != f.path) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  Future<void> clearBackgroundImage() async {
    final old = bgImage;
    bgImage = null;
    notifyListeners();
    await _set('bg_image', '');
    if (old != null) {
      try {
        await File(old).delete();
      } catch (_) {}
    }
  }

  Future<void> setBackgroundLook({int? dim, int? blur, bool? all}) async {
    if (dim != null) bgDim = dim.clamp(0, 85);
    if (blur != null) bgBlur = blur.clamp(0, 20);
    if (all != null) bgAll = all;
    notifyListeners();
    await _set('bg_dim', '$bgDim');
    await _set('bg_blur', '$bgBlur');
    await _set('bg_scope', bgAll ? 'all' : 'today');
  }

  /// Màu riêng của sổ ghi chú (ARGB), lưu trong cài đặt `notebook_colors`.
  Map<String, int> notebookColors = {};

  static Map<String, int> _parseColorMap(String? raw) {
    if (raw == null || raw.isEmpty) return {};
    try {
      final m = jsonDecode(raw);
      if (m is! Map) return {};
      return {for (final e in m.entries) if (e.key is String && e.value is int) e.key as String: e.value as int};
    } catch (_) {
      return {};
    }
  }

  Future<void> setNotebookColor(String name, int? color) {
    notebookColors = {...notebookColors};
    if (color == null) {
      notebookColors.remove(name);
    } else {
      notebookColors[name] = color;
    }
    notifyListeners();
    return _set('notebook_colors', jsonEncode(notebookColors));
  }

  Season get season => resolveSeason(seasonSetting, now);

  /// Chế độ sáng/tối thực tế: chủ đề Đêm tối khi đang "Theo hệ thống".
  ThemeMode get effectiveThemeMode =>
      themeMode == ThemeMode.system && palette.prefersDark ? ThemeMode.dark : themeMode;

  Future<void> setPalette(String id) {
    paletteId = id;
    final p = paletteById(id);
    if (p != null) themeSeed = p.seed;
    notifyListeners();
    return _set('palette', id);
  }

  Future<void> setSeason(String v) {
    seasonSetting = v;
    notifyListeners();
    return _set('season', v);
  }

  Future<void> setGlass(bool v) {
    glass = v;
    notifyListeners();
    return _set('glass', v ? '1' : '0');
  }

  // ---- 5.4.1: phông chữ, màu vừa dùng ----

  /// Mã phông chữ (xem lib/ui/fonts.dart).
  String fontId = defaultFontId;
  AppFont get font => fontById(fontId);

  Future<void> setFont(String id) {
    fontId = fontById(id).id;
    notifyListeners();
    return _set('font', fontId);
  }

  /// Màu người dùng vừa chọn trong bảng chọn màu (mới nhất trước, tối đa 12).
  List<Color> recentColors = const [];

  static const recentColorsMax = 12;

  static List<Color> _parseRecentColors(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    final out = <Color>[];
    for (final part in raw.split(',')) {
      final v = int.tryParse(part.trim(), radix: 16);
      if (v == null || v < 0 || v > 0xFFFFFF) continue;
      final c = Color(0xFF000000 | v);
      if (!out.contains(c)) out.add(c);
      if (out.length == recentColorsMax) break;
    }
    return out;
  }

  Future<void> rememberColor(Color c) {
    final solid = Color(0xFF000000 | (c.toARGB32() & 0xFFFFFF));
    recentColors = [solid, ...recentColors.where((x) => x != solid)].take(recentColorsMax).toList();
    return _set('recent_colors',
        recentColors.map((x) => (x.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')).join(','));
  }

  /// Đọc màu hệ thống (gọi khi mở app).
  Future<void> loadSystemColors() async {
    systemColors = await PlatformBridge.instance.systemColors();
    notifyListeners();
  }

  Future<void> setCompact(bool v) {
    compact = v;
    return _set('density', v ? 'compact' : 'comfortable');
  }

  Future<void> setShowHabits(bool v) async {
    showHabits = v;
    await _set('show_habits', v ? '1' : '0');
  }

  /// 5.2: bật / tắt hiện lịch trên máy. Bật thì hỏi quyền đọc lịch trước;
  /// trả về false nếu không được phép (khi đó vẫn tắt).
  Future<bool> setDeviceCalendar(bool v) async {
    if (v) {
      final granted = await PlatformBridge.instance.calendarPermission() == true ||
          await PlatformBridge.instance.requestCalendarPermission();
      if (!granted) {
        notifyListeners();
        return false;
      }
    }
    deviceCalendarOn = v;
    deviceCalendar.clear();
    await _set('device_cal', v ? '1' : '0');
    return true;
  }

  Future<void> setShowFocus(bool v) {
    showFocus = v;
    return _set('show_focus', v ? '1' : '0');
  }

  Future<void> setShowPinnedOnToday(bool v) {
    showPinnedOnToday = v;
    return _set('show_pinned_today', v ? '1' : '0');
  }

  Future<void> setFocusDurations({int? work, int? rest}) async {
    if (work != null) focusWorkMin = work.clamp(1, 180);
    if (rest != null) focusBreakMin = rest.clamp(1, 60);
    await _set('focus_work', '$focusWorkMin');
    await _set('focus_break', '$focusBreakMin');
  }

  Future<void> setHabitReminders(bool v) async {
    habitReminders = v;
    await _set('habit_reminders', v ? '1' : '0');
    await scheduleHabits();
  }

  Future<void> setFocusAlerts(bool v) async {
    focusAlerts = v;
    await _set('focus_alerts', v ? '1' : '0');
    final end = focus?.endsAt();
    if (!v) {
      await _notif.cancelFocus();
    } else if (end != null && end.isAfter(now)) {
      await _notif.scheduleFocusEnd(end, isBreak: focus!.isBreak, sound: focusSound);
    }
  }

  Future<void> setShowCompanion(bool v) {
    showCompanion = v;
    return _set('companion', v ? '1' : '0');
  }

  Future<void> setEffects(bool v) {
    effects = v;
    return _set('effects', v ? '1' : '0');
  }

  Future<void> setHaptics(bool v) {
    haptics = v;
    return _set('haptics', v ? '1' : '0');
  }

  /// Bật/tắt vườn cây (giữ nguyên lựa chọn thú cưng).
  Future<void> setShowGarden(bool v) =>
      setCompanionModules(garden: v, pet: companionMode == 'pet' || companionMode == 'both');

  /// Chọn mô-đun: trồng cây, nuôi thú, cả hai, hoặc để sau. Không xoá dữ liệu.
  Future<void> setCompanionModules({required bool garden, required bool pet}) async {
    companionMode = garden && pet ? 'both' : (garden ? 'garden' : (pet ? 'pet' : 'later'));
    if (garden || pet) cornerVisible = true;
    await _set('companion_mode', companionMode);
    await _set('garden', garden ? '1' : '0');
    if (garden || pet) await _set('companion_corner', '1');
    if (pet && !garden) mainCharacter = 'pet';
    if (!pet) mainCharacter = 'plant';
    await _set('companion_main', mainCharacter);
  }

  Future<void> setCompanionMode(String mode) =>
      setCompanionModules(garden: mode == 'garden' || mode == 'both', pet: mode == 'pet' || mode == 'both');

  Future<void> setCornerVisible(bool v) {
    cornerVisible = v;
    return _set('companion_corner', v ? '1' : '0');
  }

  Future<void> setMainCharacter(String v) {
    mainCharacter = v == 'pet' ? 'pet' : 'plant';
    return _set('companion_main', mainCharacter);
  }

  Future<void> setCharOnToday(bool v) {
    charOnToday = v;
    return _set('char_today', v ? '1' : '0');
  }

  Future<void> setCharOnFocus(bool v) {
    charOnFocus = v;
    return _set('char_focus', v ? '1' : '0');
  }

  Future<void> setPetSound(bool v) {
    petSound = v;
    return _set('pet_sound', v ? '1' : '0');
  }

  Future<void> setGardenKind(String k) {
    gardenKind = k;
    return _set('garden_kind', k);
  }

  Future<void> setTodaySections(List<String> order, Set<String> hidden) async {
    todaySections = parseSections(order.join(','));
    hiddenTodaySections = {...hidden};
    await _set('today_sections', todaySections.join(','));
    await _set('today_hidden', hiddenTodaySections.join(','));
  }

  bool todayShows(String section) => !hiddenTodaySections.contains(section);

  Future<void> setWidgetPrivate(bool v) async {
    widgetPrivate = v;
    await _set('widget_private', v ? '1' : '0');
    await onDataChanged?.call(this);
  }

  Future<void> finishOnboarding() {
    onboarded = true;
    return _set('onboarded', '1');
  }

  /// 5.1: thêm dữ liệu mẫu (vài việc, hai ghi chú, một thói quen) và nhớ mã
  /// của chúng để xoá đúng những mục này sau.
  Future<void> addSampleData() async {
    final t = [for (final x in sampleTasks(now)) await _db.insertTask(x)];
    final n = [for (final x in sampleNotes(now)) await _db.insertNote(x)];
    final h = await _db.saveHabit(sampleHabit(now));
    final ids = SampleIds([
      ...sampleIds.tasks,
      for (final x in t) x.id!,
    ], [
      ...sampleIds.notes,
      for (final x in n) x.id!,
    ], [
      ...sampleIds.habits,
      h.id!,
    ]);
    await _db.setSetting('sample_data', ids.encode());
    sampleIds = ids;
    await load();
    for (final x in t) {
      final saved = taskById(x.id!);
      if (saved != null) await _notif.schedule(saved);
    }
  }

  /// Xoá hẳn mọi mục mẫu còn lại (kể cả khi bạn đã sửa chúng). Dữ liệu bạn
  /// tự tạo không bị đụng tới. Trả về số mục đã xoá.
  Future<int> removeSampleData() async {
    var n = 0;
    for (final id in sampleIds.tasks) {
      if (tasks.any((t) => t.id == id) || trash.any((t) => t.id == id)) {
        await _notif.cancel(id);
        await _db.deleteTask(id);
        n++;
      }
    }
    for (final id in sampleIds.notes) {
      if (notes.any((x) => x.id == id)) {
        await _db.deleteNote(id);
        n++;
      }
    }
    for (final id in sampleIds.habits) {
      if (habits.any((x) => x.id == id)) {
        await _notif.cancelHabit(id);
        await _db.deleteHabit(id);
        n++;
      }
    }
    sampleIds = SampleIds.empty;
    await _db.setSetting('sample_data', '');
    await load();
    return n;
  }

  Future<void> setFocusSound(bool v) {
    focusSound = v;
    return _set('focus_sound', v ? '1' : '0');
  }

  // ---- Báo thức ----

  bool get alarmsEnabled => _notif.alarmsEnabled;

  // ---- 5.1: giờ yên tĩnh, nhắc lại đến khi xác nhận, thông báo đang diễn ra ----

  QuietHours get quietHours => _notif.quiet;
  int get nagEvery => _notif.nagEvery;
  int get nagCount => _notif.nagCount;
  bool get nagHighOnly => _notif.nagHighOnly;
  bool get ongoingEnabled => _notif.ongoingEnabled;

  Future<void> setQuietHours({bool? on, int? from, int? to}) async {
    final q = _notif.quiet;
    _notif.quiet = QuietHours(on: on ?? q.on, from: from ?? q.from, to: to ?? q.to);
    await _set('quiet_on', _notif.quiet.on ? '1' : '0');
    await _set('quiet_from', '${_notif.quiet.from}');
    await _set('quiet_to', '${_notif.quiet.to}');
    await rescheduleAll(reason: 'settings');
  }

  Future<void> setNag({int? every, int? count, bool? highOnly}) async {
    if (every != null) _notif.nagEvery = every;
    if (count != null) _notif.nagCount = count.clamp(1, maxNagCount);
    if (highOnly != null) _notif.nagHighOnly = highOnly;
    await _set('nag_every', '${_notif.nagEvery}');
    await _set('nag_count', '${_notif.nagCount}');
    await _set('nag_high', _notif.nagHighOnly ? '1' : '0');
    await rescheduleAll(reason: 'settings');
  }

  Future<void> setOngoing(bool v) async {
    _notif.ongoingEnabled = v;
    await _set('ongoing_on', v ? '1' : '0');
    if (!v) await _notif.cancelFocusOngoing();
    await _showFocusOngoing();
    await rescheduleAll(reason: 'settings');
  }

  /// Thông báo đang chạy của phiên tập trung (hoặc gỡ nếu không có phiên).
  Future<void> _showFocusOngoing() async {
    final f = focus;
    if (f == null) {
      await _notif.cancelFocusOngoing();
      await PlatformBridge.instance.clearFocusLiveTimer();
      return;
    }
    final title = f.taskId == null ? null : taskById(f.taskId!)?.title;
    final endsAt = f.endsAt();
    await _notif.showFocusOngoing(
      endsAt: endsAt,
      isBreak: f.isBreak,
      taskTitle: title,
      remainingSec: (f.plannedSec - f.elapsedSec(now)).clamp(0, 1 << 30),
    );
    if (f.running && endsAt != null) {
      await PlatformBridge.instance.showFocusLiveTimer(endsAt, title: title ?? '', isBreak: f.isBreak);
    } else {
      await PlatformBridge.instance.clearFocusLiveTimer();
    }
  }

  /// Âm thanh nền offline khi tập trung: 'off' | 'rain' | 'bamboo' | 'brown' | 'cafe'.
  String focusAmbient = 'off';

  Future<void> setFocusAmbient(String kind) async {
    focusAmbient = kind;
    notifyListeners();
    try {
      await _db.setSetting('focus_ambient', kind);
    } catch (_) {}
    if (focus?.running == true && kind != 'off') {
      await PlatformBridge.instance.setFocusSound(kind);
    } else if (kind == 'off') {
      await PlatformBridge.instance.setFocusSound('off');
    }
  }

  Future<void> setAlarmsEnabled(bool v) async {
    _notif.alarmsEnabled = v;
    notifyListeners();
    await _db.setSetting('alarms_on', v ? '1' : '0');
    await rescheduleAll();
  }

  /// Tắt tiếng báo thức đang kêu của việc [id].
  Future<void> stopAlarm(int id) => _notif.cancel(id);

  // ---- Nhập bằng giọng nói ----

  bool voiceExplained = false;

  Future<void> setVoiceExplained() async {
    voiceExplained = true;
    await _db.setSetting('voice_explained', '1');
  }

  // ---- Tìm kiếm gần đây (tối đa 5) ----

  List<String> recentSearches = [];

  Future<void> addRecentSearch(String q) async {
    final v = q.trim();
    if (v.length < 2) return;
    recentSearches = [v, ...recentSearches.where((e) => e.toLowerCase() != v.toLowerCase())].take(5).toList();
    notifyListeners();
    await _db.setSetting('search_recent', jsonEncode(recentSearches));
  }

  Future<void> clearRecentSearches() async {
    recentSearches = [];
    notifyListeners();
    await _db.setSetting('search_recent', '[]');
  }

  Future<void> setNotesAsGrid(bool grid) async {
    notesAsGrid = grid;
    notifyListeners();
    await _db.setSetting('notes_view', grid ? 'grid' : 'list');
  }

  // ---- Nhóm việc ----

  List<Task> get open => tasks.where((t) => !t.done).toList();
  List<Task> get overdue => _sorted(tasks.where((t) => t.overdueAt(now)));
  List<Task> get today =>
      _sorted(tasks.where((t) => !t.done && !t.overdueAt(now) && t.dueAt != null && isSameDay(t.dueAt!, now)));
  List<Task> get upcoming =>
      _sorted(tasks.where((t) => !t.done && t.dueAt != null && !t.overdueAt(now) && !isSameDay(t.dueAt!, now)));
  List<Task> get unscheduled => tasks.where((t) => !t.done && t.dueAt == null).toList();
  List<Task> get completed {
    final list = tasks.where((t) => t.done).toList()
      ..sort((a, b) => (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt));
    return list;
  }

  List<Task> _sorted(Iterable<Task> it) =>
      it.toList()..sort((a, b) => (a.startAt ?? a.dueAt!).compareTo(b.startAt ?? b.dueAt!));

  /// Việc gần đến giờ nhất: hạn trong 24 giờ tới, chưa xong.
  Task? get nextUp {
    final n = now;
    final limit = n.add(const Duration(hours: 24));
    Task? best;
    DateTime? bestKey;
    for (final t in tasks) {
      final d = t.dueAt;
      // Khung giờ: tính theo giờ bắt đầu; đang diễn ra vẫn là "tiếp theo".
      final key = t.startAt ?? d;
      if (t.done || d == null || key == null || !d.isAfter(n) || key.isAfter(limit)) continue;
      if (bestKey == null || key.isBefore(bestKey)) {
        best = t;
        bestKey = key;
      }
    }
    return best;
  }

  /// Tiến độ hôm nay. Cách tính (giải thích trong app):
  /// * Tổng = các việc có hạn trong hôm nay + các việc quá hạn từ trước được
  ///   hoàn thành hôm nay + các việc còn quá hạn.
  /// * Đã xong = các việc trong tổng đã hoàn thành (không tính lần bị bỏ qua).
  ({int done, int total, int left}) get todayProgress {
    final n = now;
    var done = 0, total = 0, left = 0;
    for (final t in tasks) {
      if (t.skipped) continue;
      final dueToday = t.dueAt != null && isSameDay(t.dueAt!, n);
      final doneToday = t.done && t.completedAt != null && isSameDay(t.completedAt!, n);
      final stillOverdue = t.overdueAt(n);
      if (dueToday || stillOverdue || (doneToday && t.dueAt != null && t.dueAt!.isBefore(n))) {
        total++;
        if (t.done) {
          done++;
        } else {
          left++;
        }
      }
    }
    return (done: done, total: total, left: left);
  }

  /// Việc của một ngày (theo hạn hoặc giờ bắt đầu), chưa xoá.
  /// Sắp theo giờ bắt đầu (khung giờ) hoặc hạn (hạn chót).
  List<Task> tasksOn(DateTime day) => tasks.where((t) {
    final d = t.startAt ?? t.dueAt;
    if (d == null) return false;
    return isSameDay(d, day) || (t.dueAt != null && isSameDay(t.dueAt!, day));
  }).toList()..sort((a, b) => (a.startAt ?? a.dueAt!).compareTo(b.startAt ?? b.dueAt!));

  /// Tìm việc theo từ khoá, không phân biệt dấu.
  List<Task> searchTasks(String q) => tasks
      .where((t) => matchesQuery(q, [t.title, t.description, t.tag, ...subtasksOf(t).map((s) => s.title)]))
      .toList();

  /// Các việc có khung giờ trùng với [t] (chỉ là cảnh báo, không chặn).
  List<Task> overlapsWith(Task t, {DateTime? start, DateTime? end}) {
    final s0 = start ?? t.startAt ?? t.dueAt;
    final e0 = end ?? t.dueAt;
    if (s0 == null || e0 == null || !e0.isAfter(s0)) return const [];
    return tasks.where((o) {
      if (o.id == t.id || o.done || !o.isBlock) return false;
      return o.startAt!.isBefore(e0) && o.dueAt!.isAfter(s0);
    }).toList();
  }

  List<Note> get pinnedNotes => notes.where((n) => n.pinned).toList();
  List<Subtask> subtasksOf(Task t) => subtasks[t.id] ?? const [];

  /// 5.3: tra theo mã bằng bảng băm (trước là duyệt cả danh sách, mỗi
  /// dòng việc gọi vài lần nên chậm khi có hàng nghìn việc).
  Task? taskById(int id) => (_byId ??= {for (final t in _tasks) if (t.id != null) t.id!: t})[id];

  // ---- Nhãn ----

  List<String> get tags => tagInfos.map((t) => t.name).toList();

  int? tagColor(String name) {
    for (final t in tagInfos) {
      if (t.name == name) return t.color;
    }
    return null;
  }

  Future<void> addTag(String name, int color) async {
    await _db.upsertTag(TagInfo(name: name.trim(), color: color));
    await load();
  }

  Future<void> deleteTag(String name) async {
    await _db.deleteTag(name);
    await load();
  }

  // ---- Việc ----

  /// Lưu việc và checklist trong một giao dịch, rồi đặt lời nhắc.
  /// Ném lỗi (kể cả [ConflictException]) nếu không lưu được; khi đó dữ liệu
  /// trong máy không đổi và màn hình sửa giữ nguyên nội dung.
  Future<(Task, ScheduleResult)> saveTask(Task t, {List<Subtask>? subs, bool notifyNow = false, Set<int>? deps}) async {
    if (deps != null && t.id != null) {
      final others = {...this.deps}..remove(t.id);
      for (final d in deps) {
        if (createsCycle(others, t.id!, d)) throw const DependencyCycle();
      }
    }
    final saved = await _db.saveTaskWithSubtasks(t, subs);
    if (deps != null) await _db.setDeps(saved.id!, deps);
    final result = notifyNow ? await _notif.showNow(saved) : await _notif.schedule(saved);
    await reloadTasks();
    return (saved, result);
  }

  Future<T?> _guard<T>(int id, Future<T?> Function() body) async {
    if (!_busy.add(id)) return null;
    notifyListeners();
    try {
      return await body();
    } finally {
      _busy.remove(id);
      await reloadTasks();
    }
  }

  /// Hoàn thành (hoặc bỏ qua lần này nếu [skip]). Trả về null nếu việc đang
  /// được xử lý (bấm nhanh nhiều lần).
  Future<CompletionOutcome?> complete(Task t, {bool skip = false}) => _guard(t.id!, () async {
    final o = await completeAndSchedule(t.id!, now: now, skip: skip);
    if (o.result.reward.any) lastReward = o.result.reward;
    return o;
  });

  /// Bỏ đánh dấu xong; đặt lại lời nhắc nếu còn.
  Future<ScheduleResult?> reopen(Task t) => _guard(t.id!, () async {
    final reopened = await _db.reopenTask(t.id!);
    await rescheduleDependents(t.id!);
    return reopened == null ? null : _notif.schedule(reopened);
  });

  // ---- Việc chờ việc khác ----

  Map<int, Set<int>> deps = {};

  /// Các việc [t] còn đang chờ (chưa xong).
  List<Task> waitingOn(Task t) => t.id == null ? const [] : waitingFor(deps, t.id!, taskById);

  /// Việc chưa xong đang chờ [t].
  List<Task> dependentsOf(Task t) => [
    for (final e in deps.entries)
      if (e.value.contains(t.id))
        if (taskById(e.key) case final x? when !x.done) x,
  ];

  /// Có thể cho [t] chờ [other] không (không tạo vòng).
  bool canWaitOn(Task t, Task other) =>
      other.id != null && (t.id == null || !createsCycle({...deps}..remove(t.id), t.id!, other.id!));

  /// Hoãn lời nhắc tới [until]; hạn chót giữ nguyên.
  Future<ScheduleResult?> snooze(Task t, DateTime until) => _guard(t.id!, () async {
    final (_, r) = await snoozeAndSchedule(t.id!, until);
    return r;
  });

  /// Bỏ lần hoãn, quay lại nhắc theo giờ nhắc gốc.
  Future<ScheduleResult?> clearSnooze(Task t) => _guard(t.id!, () async {
    final fresh = await _db.getTask(t.id!);
    if (fresh == null) return null;
    final cleared = await _db.updateTask(fresh.copyWith(clearSnooze: true));
    return _notif.schedule(cleared);
  });

  /// Dời hạn của lần này sang [due] (lịch lặp giữ nguyên).
  Future<ScheduleResult?> postpone(Task t, DateTime due) => _guard(t.id!, () async {
    final moved = await _db.rescheduleTask(t.id!, due);
    return moved == null ? null : _notif.schedule(moved);
  });

  /// Nhân bản việc (kể cả checklist). Trả về bản sao và kết quả đặt nhắc.
  Future<(Task, ScheduleResult)?> duplicate(Task t) => _guard(t.id!, () async {
    final copy = await _db.duplicateTask(t.id!, now);
    if (copy == null) return null;
    return (copy, await _notif.schedule(copy));
  });

  Future<void> toggleSubtask(Subtask s) async {
    await _db.setSubtaskDone(s.id!, !s.done);
    await reloadTasks();
  }

  /// Chuyển việc vào thùng rác (giữ 30 ngày). Trả về checklist để hoàn tác.
  Future<List<Subtask>> deleteTask(Task t) async {
    final subs = subtasksOf(t);
    tasks = tasks.where((x) => x.id != t.id).toList();
    notifyListeners();
    try {
      await _notif.cancel(t.id!);
      await _db.trashTask(t.id!, now);
      await rescheduleDependents(t.id!);
    } finally {
      await reloadTasks();
    }
    return subs;
  }

  /// Lấy lại việc từ thùng rác (dữ liệu và checklist vẫn còn nguyên).
  Future<ScheduleResult?> restoreTask(Task t, [List<Subtask>? _]) async {
    final back = await _db.untrashTask(t.id!);
    final r = back == null ? null : await _notif.schedule(back);
    await rescheduleDependents(t.id!);
    await reloadTasks();
    return r;
  }

  /// Xoá hẳn một việc trong thùng rác.
  Future<void> deleteForever(Task t) async {
    await _db.deleteTask(t.id!);
    await reloadTasks();
  }

  /// Dọn sạch thùng rác. Trả về số việc đã xoá.
  Future<int> emptyTrash() async {
    final n = trash.length;
    for (final t in [...trash]) {
      await _db.deleteTask(t.id!);
    }
    await reloadTasks();
    return n;
  }

  // ---- Thao tác nhiều việc ----

  Future<BulkResult> completeMany(Iterable<int> ids) async {
    var changed = 0, failed = 0, remind = 0;
    for (final id in ids) {
      final t = taskById(id);
      if (t == null || t.done) continue;
      try {
        final o = await completeAndSchedule(id, now: now);
        if (!o.result.alreadyDone) changed++;
        if (o.nextSchedule?.status == ScheduleStatus.failed) remind++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(changed, failed: failed, reminderFailed: remind);
  }

  Future<BulkResult> postponeMany(Iterable<int> ids, DateTime due) async {
    var changed = 0, failed = 0, remind = 0;
    for (final id in ids) {
      try {
        final moved = await _db.rescheduleTask(id, due);
        if (moved == null) continue;
        changed++;
        if ((await _notif.schedule(moved)).status == ScheduleStatus.failed) remind++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(changed, failed: failed, reminderFailed: remind);
  }

  Future<BulkResult> tagMany(Iterable<int> ids, String tag) async {
    var changed = 0, failed = 0;
    for (final id in ids) {
      try {
        final t = await _db.getTask(id);
        if (t == null) continue;
        await _db.updateTask(t.copyWith(tag: tag));
        changed++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(changed, failed: failed);
  }

  /// Chuyển nhiều việc sang danh sách [listId] (null = Hộp thư chung).
  Future<BulkResult> moveManyToList(Iterable<int> ids, int? listId) async {
    var changed = 0, failed = 0;
    for (final id in ids) {
      try {
        final t = await _db.getTask(id);
        if (t == null) continue;
        await _db.updateTask(t.copyWith(listId: listId, clearList: listId == null));
        changed++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(changed, failed: failed);
  }

  /// Chuyển nhiều việc vào thùng rác; trả về dữ liệu để hoàn tác.
  Future<List<(Task, List<Subtask>)>> deleteMany(Iterable<int> ids) async {
    final removed = <(Task, List<Subtask>)>[];
    for (final id in ids) {
      final t = taskById(id);
      if (t == null) continue;
      try {
        await _notif.cancel(id);
        await _db.trashTask(id, now);
        removed.add((t, subtasksOf(t)));
      } catch (_) {}
    }
    await reloadTasks();
    return removed;
  }

  Future<void> restoreMany(List<(Task, List<Subtask>)> items) async {
    for (final (t, _) in items) {
      final back = await _db.untrashTask(t.id!);
      if (back != null) await _notif.schedule(back);
    }
    await reloadTasks();
  }

  // ---- Mẫu việc ----

  List<TaskTemplate> get templates => [...builtInTemplates, ...userTemplates];

  Future<TaskTemplate> saveTemplate(TaskTemplate t) async {
    final saved = await _db.insertTemplate(t);
    await load();
    return saved;
  }

  Future<void> deleteTemplate(TaskTemplate t) async {
    if (t.id == null) return;
    await _db.deleteTemplate(t.id!);
    await load();
  }

  // ---- Thói quen ----

  Habit? habitById(int id) => habits.where((h) => h.id == id).firstOrNull;

  Map<int, int> logsOf(Habit h) => habitLogs[h.id] ?? const {};
  HabitStats statsOf(Habit h) => HabitStats.compute(h, logsOf(h), now);

  /// Thói quen cần làm hôm nay (đang chạy, đúng lịch).
  List<Habit> get habitsToday => habits.where((h) => !h.paused && h.scheduledOn(now)).toList();

  Future<Habit> saveHabit(Habit h) async {
    final saved = await _db.saveHabit(h);
    await load();
    await _scheduleHabit(saved);
    return saved;
  }

  Future<void> deleteHabit(Habit h) async {
    await _notif.cancelHabit(h.id!);
    await _db.deleteHabit(h.id!);
    await load();
  }

  /// Ghi giá trị cho một ngày (sửa được ngày cũ nếu ghi nhầm). 0 = xoá.
  Future<RewardGrant> setHabitValue(Habit h, DateTime day, int value) async {
    final grant = await _db.setHabitValue(h.id!, dayKey(day), value < 0 ? 0 : value, now: now);
    if (grant.any) lastReward = grant;
    await reloadHabits();
    if (isSameDay(day, now)) await _scheduleHabit(h);
    return grant;
  }

  /// Bấm nhanh: thói quen đếm thì +1, thói quen phút thì cộng [minutes].
  /// Trả về giá trị trước đó (để hoàn tác) và phần thưởng (nếu có).
  Future<(int before, RewardGrant grant)> logHabit(Habit h, {int? minutes}) async {
    final cur = logsOf(h)[dayKey(now)] ?? 0;
    final add = h.kind == HabitKind.count ? 1 : (minutes ?? h.target);
    return (cur, await setHabitValue(h, now, cur + add));
  }

  Future<void> _scheduleHabit(Habit h) async {
    final r = await _notif.scheduleHabit(h, now, doneToday: statsOf(h).doneToday);
    if (r == null) habitReminderFailed++;
  }

  /// Đặt lại nhắc cho mọi thói quen (khi mở app, hoặc sau khi huỷ hết thông báo).
  Future<void> scheduleHabits() async {
    habitReminderFailed = 0;
    for (final h in habits) {
      if (!habitReminders || h.paused) {
        await _notif.cancelHabit(h.id!);
      } else {
        await _scheduleHabit(h);
      }
    }
  }

  // ---- Tập trung ----

  Future<bool> _alertFocus() async {
    final end = focus?.endsAt();
    if (!focusAlerts || end == null) return true;
    return _notif.scheduleFocusEnd(end, isBreak: focus!.isBreak, sound: focusSound);
  }

  /// Bắt đầu một phiên. Không đặt việc là xong khi hết giờ.
  /// Trả về false nếu không đặt được thông báo hết giờ (đồng hồ vẫn chạy).
  /// Nếu phiên trước chưa lưu được thì không bắt đầu phiên mới (ném [FocusSaveException]).
  Future<bool> startFocus({int? taskId, bool isBreak = false, int? minutes}) async {
    if (focus != null) {
      await finishFocus();
      if (focus != null) throw FocusSaveException(focusError ?? 'Chưa lưu được phiên trước.');
    }
    final plan = (minutes ?? (isBreak ? focusBreakMin : focusWorkMin)) * 60;
    focus = FocusTimer.start(now, taskId: taskId, isBreak: isBreak, plannedSec: plan);
    await _saveFocus();
    await _showFocusOngoing();
    if (focusAmbient != 'off') await PlatformBridge.instance.setFocusSound(focusAmbient);
    return _alertFocus();
  }

  Future<void> pauseFocus() async {
    if (focus == null) return;
    focus = focus!.pause(now);
    await _notif.cancelFocus();
    await PlatformBridge.instance.setFocusSound('off');
    await _saveFocus();
    await _showFocusOngoing();
  }

  Future<bool> resumeFocus() async {
    if (focus == null) return false;
    focus = focus!.resume(now);
    await _saveFocus();
    await _showFocusOngoing();
    if (focusAmbient != 'off') await PlatformBridge.instance.setFocusSound(focusAmbient);
    return _alertFocus();
  }

  /// Kết thúc phiên (kể cả sớm): lưu thời gian thực tế vào lịch sử và cộng
  /// phút cho khu vườn, trong một giao dịch. Nếu lưu lỗi: phiên vẫn được giữ
  /// (đã dừng đồng hồ), [focusError] cho biết lỗi, và có thể [retryFocusSave].
  /// Trả về phiên đã lưu, hoặc null nếu chưa lưu được.
  Future<FocusSession?> finishFocus() async {
    final f = focus;
    if (f == null) return null;
    final session = f.finish(now);
    await _notif.cancelFocus();
    await _notif.cancelFocusOngoing();
    await PlatformBridge.instance.clearFocusLiveTimer();
    await PlatformBridge.instance.setFocusSound('off');
    try {
      RewardGrant? grant;
      final saved = await _db.finishFocusSession(
        session,
        gardenKind: showGarden ? gardenKind : null,
        now: now,
        onReward: (g) => grant = g,
      );
      focus = null;
      focusError = null;
      lastFinishedFocus = saved;
      lastFocusReward = grant;
      if (grant != null && grant!.any) lastReward = grant;
      try {
        focusSessions = await _db.getFocusSessions(since: DateTime(now.year, now.month, now.day - 400));
        garden = await _db.getGarden();
        companion = await _db.getCompanion(now);
      } catch (_) {}
      notifyListeners();
      onDataChanged?.call(this); // Widget: phiên tập trung đã kết thúc.
      return saved;
    } catch (e) {
      debugPrint('Không lưu được phiên tập trung: $e');
      // Dừng đồng hồ ở thời gian thực tế để lần thử lại ghi đúng số phút.
      focus = f.pause(now);
      focusError = 'Chưa lưu được phiên tập trung vào bộ nhớ máy.';
      try {
        await _db.setSetting('focus_state', focus!.toJson());
      } catch (_) {}
      notifyListeners();
      return null;
    }
  }

  /// Phiên vừa kết thúc và đã lưu (để hiện lời chúc mừng / khu vườn).
  FocusSession? lastFinishedFocus;

  /// Phần thưởng của phiên vừa kết thúc (null nếu không có).
  RewardGrant? lastFocusReward;

  /// Thử lưu lại phiên tập trung đã kết thúc nhưng lưu lỗi.
  Future<bool> retryFocusSave() async => (await finishFocus()) != null || focus == null;

  /// Bỏ phiên đang chạy mà không ghi lịch sử.
  Future<void> discardFocus() async {
    final before = focus;
    focus = null;
    await _notif.cancelFocus();
    await _notif.cancelFocusOngoing();
    await PlatformBridge.instance.clearFocusLiveTimer();
    await PlatformBridge.instance.setFocusSound('off');
    try {
      await _db.deleteSetting('focus_state');
      focusError = null;
    } catch (e) {
      focus = before;
      focusError = 'Chưa xoá được phiên tập trung.';
    }
    notifyListeners();
    onDataChanged?.call(this);
  }

  /// Phiên đã hết giờ khi app ở nền / tắt: ghi lại khi mở app. Phiên lưu lỗi
  /// lần trước (đang dừng và có lỗi) cũng được thử lại ở đây.
  Future<void> _settleFocus() async {
    final f = focus;
    if (f == null) return;
    if (f.finished(now) || focusError != null) await finishFocus();
  }

  Future<void> _saveFocus() async {
    notifyListeners();
    // Widget màn hình chính hiện trạng thái tập trung: cập nhật ngay khi
    // bắt đầu / tạm dừng / tiếp tục (trước đây chỉ cập nhật khi đọc lại dữ liệu).
    onDataChanged?.call(this);
    try {
      await _db.setSetting('focus_state', focus!.toJson());
      focusError = null;
    } catch (e) {
      debugPrint('Không lưu được trạng thái tập trung: $e');
      focusError = 'Chưa lưu được trạng thái phiên. Nếu tắt app, phiên này có thể mất.';
      notifyListeners();
    }
  }

  /// Cây đang trồng (chưa lớn hẳn) và các cây đã trồng xong.
  GardenPlant? get currentPlant {
    for (final p in garden) {
      if (!p.grown) return p;
    }
    return null;
  }

  List<GardenPlant> get grownPlants => garden.where((p) => p.grown).toList();
  bool unlocked(PlantKind k) => grownPlants.length >= k.unlockAt;

  // ---- Thú cưng & vật phẩm ----

  Future<void> _reloadCompanion() async {
    companion = await _db.getCompanion(now);
    notifyListeners();
  }

  /// Bé đang xem trong Nhà thú (mặc định là thú chính).
  int? housePetId;
  Pet? get housePet => companion.petById(housePetId) ?? pet;

  void viewPet(int? id) {
    housePetId = id;
    notifyListeners();
  }

  /// Nhận nuôi (mỗi loài một bé). Ném [ArgumentError] nếu tên không hợp lệ.
  /// Bé đầu tiên trở thành nhân vật chính; nuôi thêm thì hỏi riêng.
  Future<Pet> adoptPet(String name, String coat, {String species = 'cat', bool makeMain = true}) async {
    final first = companion.pets.isEmpty;
    final pet = await _db.adoptPet(name: name, coat: coat, species: species, now: now);
    if (!showPet) await setCompanionModules(garden: showGarden, pet: true);
    if (first || makeMain) {
      await _db.setSetting('main_pet_id', '${pet.id}');
      if (mainCharacter != 'pet') await setMainCharacter('pet');
    }
    housePetId = pet.id;
    await _reloadCompanion();
    return pet;
  }

  /// Chọn bé làm nhân vật chính (Hôm nay, Tập trung, nhận điểm phát triển).
  Future<void> setMainPet(int id) async {
    await _db.setSetting('main_pet_id', '$id');
    if (mainCharacter != 'pet') await setMainCharacter('pet');
    await _reloadCompanion();
  }

  Future<void> updatePetLook({String? name, String? coat}) async {
    final p = housePet;
    if (p == null) return;
    await _db.updatePetLook(p.id!, name: name, coat: coat);
    await _reloadCompanion();
  }

  final Set<String> _buying = {};

  /// Mua vật phẩm; bấm nhiều lần chỉ xử lý một lần. Trả về null nếu đang xử lý.
  Future<ShopResult?> buyItem(ShopItem item) async {
    if (!_buying.add(item.id)) return null;
    try {
      final r = await _db.buyItem(item.id, now);
      await _reloadCompanion();
      return r;
    } finally {
      _buying.remove(item.id);
    }
  }

  bool isBuying(String id) => _buying.contains(id);

  /// Trang bị / tháo ([itemId] rỗng) vật phẩm.
  Future<ShopResult> equip(ItemCategory category, String itemId) async {
    final p = housePet;
    if (p == null) return ShopResult.unknown;
    final r = await _db.equip(p.id!, category, itemId);
    await _reloadCompanion();
    return r;
  }

  /// Cho ăn món thưởng (không cộng Hạt nắng hay điểm phát triển).
  Future<ShopResult> feed(String itemId) async {
    final r = await _db.useTreat(itemId);
    await _reloadCompanion();
    return r;
  }

  Future<void> markStageSeen() async {
    final p = housePet;
    if (p == null || p.stageSeen >= p.stage) return;
    await _db.markStageSeen(p.id!, p.stage);
    await _reloadCompanion();
  }

  final Set<String> _capNoticed = {};

  /// Chỉ báo "đã đủ Hạt nắng hôm nay" một lần mỗi nguồn mỗi ngày.
  bool noteCapOnce(RewardSource s) => _capNoticed.add('${s.key}:${dayKey(now)}');

  /// Đã xem phản hồi phần thưởng gần nhất.
  void clearLastReward() => lastReward = null;

  /// Tổng phút tập trung (không tính nghỉ) trong ngày [day].
  int focusMinutesOn(DateTime day) =>
      focusSessions.where((s) => !s.isBreak && isSameDay(s.startedAt, day)).fold<int>(0, (a, s) => a + s.actualSec) ~/
      60;

  int focusMinutesForTask(int taskId) =>
      focusSessions.where((s) => s.taskId == taskId && !s.isBreak).fold<int>(0, (a, s) => a + s.actualSec) ~/ 60;

  // ---- Ghi chú ----

  /// Lưu ghi chú và trả về bản đã lưu (có id). Ném lỗi nếu không lưu được.
  ///
  /// Ghi chú bí mật: tiêu đề và nội dung được mã hoá vào `cipher` trước khi
  /// ghi; cơ sở dữ liệu chỉ giữ tiêu đề / nội dung rỗng. Trả về bản rõ (để
  /// trình soạn thảo tiếp tục hiển thị).
  Future<Note> saveNote(Note n, {bool reload = true}) async {
    var plain = n.copyWith(updatedAt: now);
    var stored = plain;
    if (n.secret) {
      final cipher = await lock.encrypt(jsonEncode({'title': n.title, 'content': n.content}));
      stored = plain.copyWith(title: '', content: '', cipher: cipher);
    } else if (n.cipher.isNotEmpty) {
      stored = plain.copyWith(cipher: '');
    }
    if (n.id == null) {
      stored = await _db.insertNote(stored);
    } else {
      await _db.updateNote(stored);
    }
    plain = plain.copyWith(id: stored.id, cipher: stored.cipher);
    if (reload) await reloadNotes();
    return plain;
  }

  /// Bản rõ của ghi chú bí mật (cần đã mở khoá). Ghi chú thường trả về nguyên.
  Future<Note> openSecret(Note n) async {
    if (!n.secret) return n;
    final m = jsonDecode(await lock.decrypt(n.cipher)) as Map<String, dynamic>;
    return n.copyWith(title: m['title'] as String? ?? '', content: m['content'] as String? ?? '');
  }

  Future<void> togglePin(Note n) async {
    await _db.updateNote(n.copyWith(pinned: !n.pinned));
    await reloadNotes();
  }

  Future<void> deleteNote(Note n) async {
    await _db.deleteNote(n.id!);
    await reloadNotes();
  }

  Future<void> restoreNote(Note n) async {
    // Ghi chú bí mật: chỉ ghi lại bản đã mã hoá, không bao giờ ghi chữ thường.
    await _db.insertNote(n.secret ? n.copyWith(title: '', content: '') : n);
    await reloadNotes();
  }

  Future<NoteImage> addNoteImage(int noteId, List<int> bytes, {String ext = 'jpg'}) async {
    final img = await _db.addNoteImage(noteId, bytes, now, ext: ext);
    await reloadNotes();
    return img;
  }

  Future<void> removeNoteImage(int id) async {
    await _db.removeNoteImage(id);
    await reloadNotes();
  }

  Future<void> savePlanTemplate(String name, List<PlanItem> items) async {
    await _db.savePlanTemplate(name, items, now);
    await load();
  }

  Future<void> deletePlanTemplate(int id) async {
    await _db.deletePlanTemplate(id);
    await load();
  }

  /// Tạo nhiều việc cùng lúc từ một mẫu kế hoạch; đặt lời nhắc cho từng việc.
  /// Trả về số việc đã tạo và số lời nhắc chưa đặt được.
  Future<BulkResult> createPlanTasks(List<Task> drafts) async {
    final saved = await _db.insertTasks(drafts);
    var failed = 0;
    for (final t in saved) {
      try {
        final r = await _notif.schedule(t);
        if (!r.ok) failed++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(saved.length, reminderFailed: failed);
  }

  /// Nháp ghi chú chưa lưu được (ví dụ app bị tắt giữa chừng).
  /// Bản nháp của ô thêm nhanh (giữ lại khi lỡ đóng bảng).
  Future<String> quickAddDraft() async {
    try {
      return await _db.getSetting('quick_add_draft') ?? '';
    } catch (_) {
      return '';
    }
  }

  Future<void> saveQuickAddDraft(String text) async {
    try {
      text.trim().isEmpty ? await _db.deleteSetting('quick_add_draft') : await _db.setSetting('quick_add_draft', text);
    } catch (_) {}
  }

  /// Ngày đang chọn trên dải tuần / lịch (dùng chung giữa Hôm nay và Lịch).
  DateTime? _pickedDay;
  DateTime get selectedDay => _pickedDay ?? startOfDay(now);
  bool get viewingToday => isSameDay(selectedDay, now);
  void selectDay(DateTime d) {
    _pickedDay = isSameDay(d, now) ? null : startOfDay(d);
    notifyListeners();
  }

  /// Nháp tổng kết ngày (giữ khi thoát giữa chừng; chỉ dùng cho đúng ngày đó).
  Future<Map<String, Object?>?> reviewDraft(DateTime day) async {
    try {
      final raw = await _db.getSetting('review_draft');
      if (raw == null) return null;
      final m = jsonDecode(raw);
      if (m is! Map<String, Object?> || m['day'] != dayKey(day)) return null;
      return m;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveReviewDraft(
    DateTime day, {
    required String note,
    required List<int> top,
    required List<int> move,
  }) async {
    try {
      await _db.setSetting('review_draft', jsonEncode({'day': dayKey(day), 'note': note, 'top': top, 'move': move}));
    } catch (_) {}
  }

  Future<void> clearReviewDraft() async {
    try {
      await _db.deleteSetting('review_draft');
    } catch (_) {}
  }

  Future<Map<String, Object?>?> noteDraft(int? noteId) async {
    try {
      final raw = await _db.getSetting('note_draft_${noteId ?? 'new'}');
      if (raw == null) return null;
      final m = jsonDecode(raw);
      return m is Map<String, Object?> ? m : null;
    } catch (_) {
      return null;
    }
  }

  /// Ghi chú bí mật không bao giờ được lưu nháp dạng chữ thường.
  Future<void> saveNoteDraft(int? noteId, Map<String, Object?> draft) async {
    if (draft['secret'] == true) return;
    await _db.setSetting('note_draft_${noteId ?? 'new'}', jsonEncode(draft));
  }

  Future<void> clearNoteDraft(int? noteId) async {
    try {
      await _db.deleteSetting('note_draft_${noteId ?? 'new'}');
    } catch (_) {}
  }

  Task draftTaskFromNote(Note n) =>
      Task(title: n.title, description: n.content, tag: n.tag, noteId: n.id, createdAt: now);

  /// Các sổ ghi chú đang dùng (theo thứ tự chữ cái).
  List<String> get notebooks => (notes.map((n) => n.notebook).where((b) => b.isNotEmpty).toSet().toList()..sort());

  /// Đánh dấu / bỏ đánh dấu một mục checklist ngay trên thẻ ghi chú.
  Future<void> toggleNoteTodo(Note n, int lineIndex, String Function(String, int) toggle) async {
    await saveNote(n.copyWith(content: toggle(n.content, lineIndex)));
  }

  Note? noteById(int? id) {
    if (id == null) return null;
    for (final n in notes) {
      if (n.id == id) return n;
    }
    return null;
  }

  // ---- Danh sách / dự án ----

  List<TaskList> get activeLists => lists.where((l) => !l.archived).toList();
  List<TaskList> get archivedLists => lists.where((l) => l.archived).toList();

  TaskList? listById(int? id) {
    if (id == null) return null;
    for (final l in lists) {
      if (l.id == id) return l;
    }
    return null;
  }

  /// Việc (chưa xoá) thuộc danh sách [id]; null = Hộp thư chung.
  List<Task> tasksInList(int? id) => tasks.where((t) => t.listId == id).toList();

  /// Tiến độ danh sách: (đã xong, tổng) — không tính lần lặp bị bỏ qua.
  ({int done, int total}) listProgress(int id) {
    final items = tasks.where((t) => t.listId == id && !t.skipped);
    return (done: items.where((t) => t.done).length, total: items.length);
  }

  Future<TaskList> saveList(TaskList l) async {
    final saved = await _db.saveList(l.id == null ? l.copyWith(position: lists.length) : l);
    await load();
    return saved;
  }

  NotebookMeta notebookOf(String name) => notebookMeta[name] ?? NotebookMeta(name: name);

  /// Lưu biểu tượng và ảnh bìa của sổ ghi chú (có trong bản sao lưu).
  Future<void> saveNotebookMeta(NotebookMeta m) async {
    await _db.saveNotebookMeta(m);
    notebookMeta = {...notebookMeta, m.name: m};
    notifyListeners();
  }

  Future<void> setListArchived(TaskList l, bool archived) => saveList(l.copyWith(archived: archived));

  /// Xoá danh sách; việc bên trong được giữ và chuyển về Hộp thư chung.
  Future<void> deleteList(TaskList l) async {
    await _db.deleteList(l.id!);
    await load();
  }

  /// Chuyển một việc sang danh sách khác (null = Hộp thư chung).
  Future<void> moveToList(Task t, int? listId) async {
    final fresh = await _db.getTask(t.id!);
    if (fresh == null) return;
    await _db.updateTask(fresh.copyWith(listId: listId, clearList: listId == null));
    await reloadTasks();
  }

  // ---- Kế hoạch tuần ----

  /// Đánh dấu / bỏ đánh dấu việc quan trọng của tuần hiện tại.
  Future<void> setWeekImportant(Task t, bool on, {DateTime? week}) async {
    final fresh = await _db.getTask(t.id!);
    if (fresh == null) return;
    await _db.updateTask(on ? fresh.copyWith(weekKey: weekKeyOf(week ?? now)) : fresh.copyWith(clearWeek: true));
    await reloadTasks();
  }

  /// Việc quan trọng của tuần chứa [day] (gồm cả việc đã xong, để thấy tiến độ).
  List<Task> weekImportant(DateTime day) {
    final k = weekKeyOf(day);
    return tasks.where((t) => t.weekKey == k).toList()
      ..sort((a, b) => (a.startAt ?? a.dueAt ?? DateTime(9999)).compareTo(b.startAt ?? b.dueAt ?? DateTime(9999)));
  }

  /// Tải công việc từng ngày trong tuần chứa [day]: số việc chưa xong có hạn
  /// trong ngày và tổng thời lượng dự kiến (chỉ việc có khung giờ).
  List<DayLoad> weekLoads(DateTime day) {
    final start = startOfWeek(day);
    return [
      for (var i = 0; i < 7; i++)
        () {
          final d = DateTime(start.year, start.month, start.day + i);
          final items = tasks.where(
            (t) => !t.done && (t.startAt ?? t.dueAt) != null && isSameDay(t.startAt ?? t.dueAt!, d),
          );
          return DayLoad(d, items.length, items.fold(0, (a, t) => a + t.durationMin));
        }(),
    ];
  }

  /// Xếp việc vào ngày [day]: giữ giờ cũ nếu có, nếu không đặt 9:00.
  /// Việc có khung giờ giữ nguyên thời lượng.
  Future<ScheduleResult?> assignDay(Task t, DateTime day) {
    final ref = t.startAt ?? t.dueAt;
    final start = DateTime(day.year, day.month, day.day, ref?.hour ?? 9, ref?.minute ?? 0);
    return postpone(t, start.add(Duration(minutes: t.durationMin)));
  }

  /// Chuyển các việc [ids] sang ngày [day] (giữ giờ cũ). Chỉ chạy khi người
  /// dùng bấm xác nhận; không bao giờ tự dời hàng loạt.
  Future<BulkResult> moveTasksToDay(Iterable<int> ids, DateTime day) async {
    var changed = 0, failed = 0, reminderFailed = 0;
    for (final id in ids) {
      final t = taskById(id);
      if (t == null) continue;
      try {
        final r = await assignDay(t, day);
        changed++;
        if (r != null && !r.ok) reminderFailed++;
      } catch (_) {
        failed++;
      }
    }
    await reloadTasks();
    return BulkResult(changed, failed: failed, reminderFailed: reminderFailed);
  }

  // ---- Ba việc quan trọng / tổng kết ngày ----

  /// Các việc chưa xong được chọn là quan trọng cho ngày [day] (tối đa 3).
  List<Task> topTasksOn(DateTime day) {
    final k = dayKey(day);
    return tasks.where((t) => !t.done && t.topDay == k).take(3).toList();
  }

  DayReview? reviewOf(DateTime day) {
    final k = dayKey(day);
    for (final r in reviews) {
      if (r.day == k) return r;
    }
    return null;
  }

  /// Việc đã xong trong ngày [day] (không tính lần bị bỏ qua).
  List<Task> doneOn(DateTime day) =>
      tasks.where((t) => t.done && !t.skipped && t.completedAt != null && isSameDay(t.completedAt!, day)).toList();

  /// Việc còn lại của ngày [day]: có hạn trong ngày hoặc quá hạn, chưa xong.
  List<Task> leftOn(DateTime day) {
    final end = DateTime(day.year, day.month, day.day + 1);
    return _sorted(tasks.where((t) => !t.done && t.dueAt != null && t.dueAt!.isBefore(end)));
  }

  /// Lưu tổng kết ngày [day]; [topIds] là tối đa 3 việc quan trọng cho ngày mai.
  Future<void> saveReview(DateTime day, {String note = '', List<int>? topIds}) async {
    final tomorrow = DateTime(day.year, day.month, day.day + 1);
    await _db.saveReview(
      DayReview(day: dayKey(day), note: note.trim(), doneCount: doneOn(day).length, createdAt: now),
      topDay: topIds == null ? null : dayKey(tomorrow),
      topIds: topIds ?? const [],
    );
    await load();
  }

  // ---- Thống kê ----

  Stats get stats => Stats.from(tasks, now);

  // ---- Sao lưu ----

  /// Bản sao lưu ra file: kèm tệp đính kèm tới [backupAttachBudget].
  Future<Map<String, Object?>> exportData() => _db.exportAll(now: now, attachBudget: backupAttachBudget);

  Future<void> markBackedUp() async {
    lastBackupAt = now;
    notifyListeners();
    await _db.setSetting('last_backup_at', lastBackupAt!.toIso8601String());
  }

  /// Khôi phục từ [data] (đã kiểm tra bằng [validateBackup]).
  ///
  /// 1. Tạo bản dự phòng dữ liệu hiện tại; không tạo được thì dừng
  ///    ([SafetyBackupException]) và không đổi gì.
  /// 2. Thay dữ liệu trong một giao dịch (lỗi thì dữ liệu cũ giữ nguyên).
  /// 3. Đặt lại lời nhắc; lỗi ở bước này không ảnh hưởng dữ liệu đã khôi phục.
  Future<RestoreOutcome> restore(Map<String, dynamic> data) async {
    validateBackup(data, currentVersion: AppDatabase.version);
    String safety;
    try {
      safety = await _db.writeSafetyBackup(now);
    } catch (e) {
      throw SafetyBackupException(e);
    }
    await _db.importAll(data);
    // Dữ liệu vừa thay toàn bộ: lần đồng bộ sau so lại từ đầu, không xóa gì trên máy chủ.
    try {
      await resetSyncState(await _db.db);
    } catch (_) {}
    final rec = VaultRecord.fromJson(data['vault']);
    if (rec != null) await lock.adoptRecord(rec);
    await load();
    var failed = 0;
    try {
      failed = (await rescheduleAll(reason: 'restore')).failed;
    } catch (_) {
      failed = tasks.where((t) => !t.done && t.remindAt != null).length;
    }
    return RestoreOutcome(
      safetyBackupPath: safety,
      tasks: tasks.length,
      notes: notes.length,
      habits: habits.length,
      reminderFailed: failed,
    );
  }

  // ---- 5.4: Đưa việc sang lịch trên máy (tự lên Google Calendar) ----

  bool calendarExportOn = false;
  int? calendarExportId;
  String calendarExportName = '';
  Map<int, CalendarLink> _calLinks = {};
  String? calendarExportError;
  Timer? _calTimer;
  bool _calRunning = false;

  /// Thay được trong kiểm thử.
  Future<Map<String, int>?> Function(int calendarId, List<Map<String, Object?>> upserts, List<int> deletes) calendarApply =
      PlatformBridge.instance.calendarApply;

  void _loadCalendarExport(Map<String, String> s) {
    calendarExportOn = s['cal_export'] == '1';
    calendarExportId = int.tryParse(s['cal_export_id'] ?? '');
    calendarExportName = s['cal_export_name'] ?? '';
    _calLinks = parseLinks(s['cal_links']);
  }

  int get calendarExportCount => _calLinks.length;

  /// Bật: ghi việc vào lịch [cal] (đã có quyền ghi lịch).
  Future<void> enableCalendarExport(WritableCalendar cal) async {
    // Đổi sang lịch khác: xoá sự kiện ở lịch cũ trước.
    if (calendarExportId != null && calendarExportId != cal.id && _calLinks.isNotEmpty) {
      await _removeExportedEvents();
    }
    calendarExportOn = true;
    calendarExportId = cal.id;
    calendarExportName = cal.account.isEmpty ? cal.name : '${cal.name} (${cal.account})';
    notifyListeners();
    await _set('cal_export', '1');
    await _set('cal_export_id', '${cal.id}');
    await _set('cal_export_name', calendarExportName);
    await syncCalendarExport();
  }

  /// Tắt; [removeEvents] = xoá luôn các sự kiện app đã tạo.
  Future<void> disableCalendarExport({bool removeEvents = true}) async {
    if (removeEvents) await _removeExportedEvents();
    calendarExportOn = false;
    notifyListeners();
    await _set('cal_export', '0');
  }

  Future<void> _removeExportedEvents() async {
    final id = calendarExportId;
    if (id == null || _calLinks.isEmpty) return;
    try {
      await calendarApply(id, const [], [for (final l in _calLinks.values) l.eventId]);
    } catch (e) {
      debugPrint('Không xoá được sự kiện cũ: $e');
    }
    _calLinks = {};
    await _set('cal_links', encodeLinks(_calLinks));
  }

  void _scheduleCalendarSync() {
    if (!calendarExportOn) return;
    _calTimer?.cancel();
    _calTimer = Timer(const Duration(seconds: 2), () => unawaited(syncCalendarExport()));
  }

  /// So việc với lịch và ghi phần thay đổi. Gọi sau mỗi lần dữ liệu việc đổi.
  Future<void> syncCalendarExport() async {
    final id = calendarExportId;
    if (!calendarExportOn || id == null || _calRunning) return;
    _calRunning = true;
    try {
      final plan = planCalendarExport(tasks, _calLinks, now);
      if (plan.isEmpty) return;
      final ids = await calendarApply(id, plan.upserts, plan.deletes);
      if (ids == null) {
        calendarExportError = 'Chưa có quyền ghi lịch. Bật lại "Đưa việc sang lịch" để cấp quyền.';
        notifyListeners();
        return;
      }
      final next = {...plan.keep};
      for (final u in plan.upserts) {
        final key = int.parse(u['key']! as String);
        final ev = ids['$key'];
        if (ev != null) next[key] = CalendarLink(ev, u['hash']! as String);
      }
      _calLinks = next;
      calendarExportError = null;
      await _set('cal_links', encodeLinks(_calLinks));
    } catch (e) {
      debugPrint('Ghi lịch lỗi: $e');
      calendarExportError = 'Lần ghi lịch gần nhất không thành công.';
      notifyListeners();
    } finally {
      _calRunning = false;
    }
  }

  // ---- 5.4: Tài khoản Google & sao lưu Google Drive ----

  /// Thay được trong kiểm thử.
  GoogleAuth google = PluginGoogleAuth();
  RawHttp driveHttp = IoRawHttp();
  GoogleUser? googleUser;

  /// Tự sao lưu lên Drive mỗi ngày khi mở app (mặc định bật sau khi đăng nhập).
  bool driveAuto = true;
  DateTime? driveLastAt;

  /// Số tệp đính kèm không kèm được vào lần sao lưu Drive gần nhất (quá 50 MB).
  int driveSkipped = 0;
  String? driveError;
  bool driveBusy = false;

  /// 5.4.1: đã liên kết Google nhưng chưa cho phép lưu vào Drive (Android cần
  /// người dùng bấm "Cho phép"). Khi đó không tự thử lại ngầm nữa cho đến khi
  /// người dùng bấm nút trong Cài đặt > Google.
  bool driveNeedsConsent = false;
  static const driveConsentMessage = 'Chưa được phép lưu vào Google Drive. Bấm "Cho phép lưu vào Drive" để bật sao lưu.';

  bool get googleAvailable => google.configured;

  DriveBackup get _drive => DriveBackup(driveHttp, () => google.driveToken());

  void _loadGoogleSettings(Map<String, String> s) {
    driveAuto = s['drive_auto'] != '0';
    driveLastAt = DateTime.tryParse(s['drive_last_at'] ?? '');
  }

  /// Đăng nhập lại im lặng khi mở app, rồi sao lưu nếu đến hạn.
  Future<void> initGoogle() async {
    if (!google.configured) return;
    // Chưa từng liên kết thì không gọi Google lúc mở app (tránh hiện bảng đăng nhập).
    final email = (await _db.getSetting('google_email')) ?? '';
    if (email.isEmpty) return;
    googleUser = await google.restore();
    notifyListeners();
    await maybeDriveBackup();
  }

  /// Đăng nhập (người dùng bấm nút) và xin quyền lưu vào Drive ngay.
  Future<void> googleSignIn() async {
    final u = await google.signIn();
    googleUser = u;
    driveError = null;
    notifyListeners();
    await _set('google_email', u.email);
    // Xin quyền Drive ngay lúc người dùng vừa bấm (Android cần thao tác của người dùng).
    try {
      final t = await google.driveToken(interactive: true);
      driveNeedsConsent = t == null;
      if (t == null) driveError = driveConsentMessage;
    } catch (e) {
      driveNeedsConsent = true;
      driveError = '$e';
    }
    notifyListeners();
  }

  /// 5.4: đăng nhập đồng bộ online bằng tài khoản Google (không xin quyền Drive).
  Future<void> onlineGoogleSignIn() async {
    final svc = online;
    if (svc == null) throw StateError('Bản app này chưa bật đồng bộ online.');
    if (googleUser == null) {
      googleUser = await google.signIn();
      await _set('google_email', googleUser!.email);
      notifyListeners();
    }
    final token = await google.idToken();
    if (token == null) throw const GoogleAuthError('Chưa lấy được mã đăng nhập Google. Thử đăng nhập Google lại nhé.');
    await svc.signInWithGoogle(token, email: googleUser!.email, name: googleUser!.name);
  }

  Future<void> googleSignOut() async {
    await google.signOut();
    googleUser = null;
    driveError = null;
    driveNeedsConsent = false;
    notifyListeners();
    await _set('google_email', '');
  }

  Future<void> setDriveAuto(bool on) async {
    driveAuto = on;
    notifyListeners();
    await _set('drive_auto', on ? '1' : '0');
  }

  /// Sao lưu lên Drive nếu đã hơn 1 ngày. [force] = người dùng bấm "Sao lưu ngay"
  /// (được hỏi cấp quyền nếu cần). Trả về true nếu thành công hoặc chưa đến hạn.
  Future<bool> maybeDriveBackup({bool force = false}) async {
    if (googleUser == null || driveBusy) return !force;
    if (!force && (!driveAuto || (driveLastAt != null && now.difference(driveLastAt!) < const Duration(hours: 23)))) {
      return true;
    }
    // Lần tự sao lưu ngầm: chưa có quyền Drive thì ghi nhận và dừng, không hỏi người dùng.
    if (!force && driveNeedsConsent) return false;
    driveBusy = true;
    notifyListeners();
    try {
      if (force) {
        await google.driveToken(interactive: true);
      } else if (await google.driveToken() == null) {
        driveNeedsConsent = true;
        driveError = driveConsentMessage;
        return false;
      }
      driveNeedsConsent = false;
      final data = await _db.exportAll(now: now, attachBudget: backupAttachBudget);
      driveSkipped = (data['task_attachment_skipped'] as int?) ?? 0;
      final f = await _drive.upload(Map<String, dynamic>.from(await sealForOutside(data)), now);
      driveLastAt = now;
      driveError = null;
      await _set('drive_last_at', now.toIso8601String());
      debugPrint('Đã sao lưu lên Drive: ${f.name}');
      return true;
    } catch (e) {
      debugPrint('Sao lưu Drive lỗi: $e');
      driveError = e is DriveError || e is GoogleAuthError ? '$e' : friendlyNet(e);
      return false;
    } finally {
      driveBusy = false;
      notifyListeners();
    }
  }

  /// Các bản trên Drive (người dùng mở danh sách: được hỏi cấp quyền).
  Future<List<DriveFile>> driveBackups() async {
    await google.driveToken(interactive: true);
    return _drive.list();
  }

  /// Khôi phục từ một bản trên Drive (có bản dự phòng trong máy trước khi thay).
  Future<RestoreOutcome> restoreFromDrive(DriveFile f) async => restore(await _drive.download(f));

  /// Tải một bản trên Drive về (có thể là bản mã hoá, xem [BackupCrypto.isEncrypted]).
  Future<Map<String, dynamic>> downloadDrive(DriveFile f) => _drive.download(f);

  static String friendlyNet(Object e) =>
      e is OfflineException ? 'Không có mạng. App sẽ thử lại lần mở sau.' : 'Sao lưu Drive không thành công: $e';
}

/// Số liệu cho màn hình thống kê (không tính các lần bị bỏ qua).
class Stats {
  final int doneThisWeek;
  final int pending;
  final int overdue;
  final int streak;
  final List<int> last7Days; // Số việc xong mỗi ngày, cũ nhất trước.

  const Stats({
    required this.doneThisWeek,
    required this.pending,
    required this.overdue,
    required this.streak,
    required this.last7Days,
  });

  factory Stats.from(List<Task> tasks, DateTime now) {
    DateTime day(DateTime d) => DateTime(d.year, d.month, d.day);
    final today = day(now);
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final doneDays = <DateTime, int>{};
    for (final t in tasks) {
      final c = t.completedAt;
      if (t.done && !t.skipped && c != null) doneDays.update(day(c), (v) => v + 1, ifAbsent: () => 1);
    }
    var cursor = doneDays.containsKey(today) ? today : DateTime(today.year, today.month, today.day - 1);
    var streak = 0;
    while (doneDays.containsKey(cursor)) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return Stats(
      doneThisWeek: doneDays.entries.where((e) => !e.key.isBefore(weekStart)).fold(0, (a, e) => a + e.value),
      pending: tasks.where((t) => !t.done).length,
      overdue: tasks.where((t) => t.overdueAt(now)).length,
      streak: streak,
      last7Days: [for (var i = 6; i >= 0; i--) doneDays[DateTime(today.year, today.month, today.day - i)] ?? 0],
    );
  }
}
