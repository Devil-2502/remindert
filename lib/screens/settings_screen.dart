import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../version.dart';
import '../data/companion_models.dart';
import 'companion_corner.dart';
import '../data/notifications.dart';
import '../data/platform_bridge.dart';
import '../ui/palette.dart';
import 'theme_studio.dart';
import 'google_screen.dart';
import 'export_sheet.dart';
import '../ui/theme.dart';
import '../ui/theme_preview.dart';
import '../ui/widgets.dart';
import 'alarm_settings.dart';
import 'reminder_behavior.dart';
import 'backup.dart';
import 'import_screen.dart';
import '../ui/feature_tips.dart';
import 'feedback.dart';
import 'online_screen.dart';
import 'reminder_check.dart';
import 'lock_screen.dart';
import 'format.dart';
import 'today_screen.dart' show progressExplanation, removeSampleDataWithMessage;
import '../data/vi_text.dart';
import 'about_screen.dart';
import 'onboarding.dart' show openOnboarding;


/// Cài đặt: Giao diện / Thông báo / Dữ liệu / Thông tin ứng dụng.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  /// 5.1: lọc nhóm theo ô tìm kiếm (không dấu, theo tên nhóm và từ khoá).
  List<Widget> _filter(List<(String, Widget)> all) {
    final q = _query.text.trim();
    if (q.isEmpty) return [for (final e in all) e.$2];
    final hits = [
      for (final e in all)
        if (matchesQuery(q, [e.$1, if (e.$2 is Group) (e.$2 as Group).title])) e.$2,
    ];
    if (hits.isNotEmpty) return hits;
    return [
      Padding(
        padding: const EdgeInsets.only(top: Gap.xl),
        child: StateView(
          kind: StateKind.noResults,
          compact: true,
          title: 'Không có cài đặt nào khớp',
          message: 'Thử từ khác, ví dụ "sao lưu", "giờ yên tĩnh" hoặc "màu".',
          actionLabel: 'Xoá tìm kiếm',
          onAction: () => setState(_query.clear),
        ),
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    // Đọc lại quyền (người dùng có thể vừa đổi trong cài đặt hệ thống).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<AppState>().checkPermissions();
    });
  }

  Future<void> _run(Future<void> Function() body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await body();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _test(AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await NotificationService.instance.sendTest();
    await state.checkPermissions();
    if (r.status == ScheduleStatus.failed) {
      showMessage(messenger, 'Không gửi được thông báo thử. Kiểm tra quyền thông báo.', error: true);
    } else if (state.permission.notifications == false) {
      showMessage(messenger, 'Thông báo đang tắt nên sẽ không hiện. Bấm "Cấp quyền".', error: true);
    } else {
      showMessage(messenger, 'Đã gửi thông báo thử. Kéo thanh trạng thái xuống để xem.');
    }
  }

  Future<void> _rescheduleAll(AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await state.rescheduleAll();
    showMessage(
      messenger,
      r.failed == 0
          ? 'Đã đặt lại lời nhắc cho ${r.total} việc.'
          : 'Đã đặt lại ${r.total - r.failed}/${r.total} lời nhắc; ${r.failed} việc chưa đặt được.',
      error: r.failed > 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final perm = state.permission;
    final now = state.now;
    final upcomingReminders = state.tasks.where((t) => t.notifyAt(now) != null).length;
    final report = state.lastScheduleReport;

    Widget statusText(String text, {bool bad = false}) => Text(text,
        style: context.text.bodyMedium?.copyWith(color: bad ? context.colors.error : context.colors.onSurfaceVariant));

    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
          children: [
            _SearchBox(controller: _query, onChanged: () => setState(() {})),
            ..._filter([
            // 5.2: mọi cài đặt nhắc gom về một nhóm, đặt lên đầu.
            ('nhac nho thong bao quyen nhac chinh xac kiem tra loi nhac gui thu dat lai pin cach nhac nhac lai xac nhan gio yen tinh dang dien ra lam phien bao thuc chuong toan man hinh am thanh rung thoi quen tap trung gom cuoi ngay', Group(title: 'Nhắc nhở', icon: Icons.notifications_rounded, color: _orange, children: [
              ListTile(
                leading: const Icon(Icons.health_and_safety_rounded),
                title: const Text('Kiểm tra lời nhắc'),
                subtitle: statusText('Quyền còn thiếu, pin theo hãng máy, gửi thử thông báo và báo thức'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openReminderCheck(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: Icon(perm.notifications == false ? Icons.notifications_off_rounded : Icons.notifications_rounded),
                title: const Text('Quyền gửi thông báo'),
                subtitle: switch (perm.notifications) {
                  true => statusText('Đã cho phép'),
                  false => statusText('Đang tắt: app sẽ không nhắc được', bad: true),
                  null => statusText('Không kiểm tra được trên máy này'),
                },
              ),
              if (perm.notifications == false)
                _ActionRow(label: 'Cấp quyền', onPressed: () => _run(state.fixNotifications)),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.alarm_rounded),
                title: const Text('Nhắc chính xác'),
                subtitle: switch (perm.exactAlarms) {
                  true => statusText('Đã bật: nhắc đúng phút'),
                  false => statusText('Đang tắt: lời nhắc có thể lệch vài phút', bad: true),
                  null => statusText('Không kiểm tra được trên máy này'),
                },
              ),
              if (perm.exactAlarms == false)
                _ActionRow(label: 'Bật nhắc chính xác', onPressed: () => _run(state.requestPermissions)),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.event_available_rounded),
                title: const Text('Lời nhắc đã đặt'),
                subtitle: statusText(
                  report == null
                      ? '$upcomingReminders việc có lời nhắc sắp tới.'
                      : 'Lần đặt lại lúc ${formatTime(report.at)}: ${report.total - report.failed}/${report.total} thành công'
                          '${report.failed > 0 ? ', ${report.failed} lỗi' : ''}.',
                  bad: (report?.failed ?? 0) > 0,
                ),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.restart_alt_rounded),
                title: const Text('Đặt lại tất cả lời nhắc'),
                subtitle: statusText('Dùng khi đổi quyền hoặc thấy lời nhắc không hiện'),
                onTap: () => _run(() => _rescheduleAll(state)),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.send_rounded),
                title: const Text('Gửi thông báo thử'),
                onTap: () => _run(() => _test(state)),
              ),
              const _SubHeader('Cách nhắc'),
              const ReminderBehaviorSection(),
              const _SubHeader('Báo thức'),
              const AlarmSettingsSection(),
              const _SubHeader('Nhắc khác'),
              SwitchListTile(
                secondary: const Icon(Icons.spa_rounded),
                title: const Text('Nhắc thói quen'),
                subtitle: const Text('Lặp lại hằng tuần theo lịch của từng thói quen, kể cả khi không mở app'),
                value: state.habitReminders,
                onChanged: state.setHabitReminders,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.timer_rounded),
                title: const Text('Báo hết giờ tập trung'),
                value: state.focusAlerts,
                onChanged: state.setFocusAlerts,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.nightlight_round),
                title: const Text('Gom việc cuối ngày'),
                subtitle: Text(state.roundupOn
                    ? 'Lúc ${(state.roundupMinute ~/ 60).toString().padLeft(2, '0')}:${(state.roundupMinute % 60).toString().padLeft(2, '0')}, chỉ khi còn việc chưa xong. Không trừ điểm, không trách.'
                    : 'Đang tắt'),
                value: state.roundupOn,
                onChanged: (v) => state.setRoundup(on: v),
              ),
              if (state.roundupOn)
                _ActionRow(
                  label: 'Đổi giờ',
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: state.roundupMinute ~/ 60, minute: state.roundupMinute % 60),
                    );
                    if (t != null) await state.setRoundup(minute: t.hour * 60 + t.minute);
                  },
                ),
            ])),
            ('giao dien mau sang toi chu de mua kinh mo gon luoi ghi chu xem truoc theme tu chon tao chu de anh nen hinh nen ma mau mau co san phong chu font kieu chu', Group(title: 'Giao diện', icon: Icons.palette_rounded, color: _violet, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Chế độ màu', style: context.text.bodyLarge),
                  const SizedBox(height: Gap.sm),
                  Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                    for (final (mode, label, icon) in [
                      (ThemeMode.light, 'Sáng', Icons.light_mode_rounded),
                      (ThemeMode.dark, 'Tối', Icons.dark_mode_rounded),
                      (ThemeMode.system, 'Theo hệ thống', Icons.brightness_auto_rounded),
                    ])
                      ChoiceChip(
                        avatar: Icon(icon, size: 18),
                        label: Text(label),
                        selected: state.themeMode == mode,
                        onSelected: (_) => state.setThemeMode(mode),
                      ),
                  ]),
                ]),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Chủ đề màu', style: context.text.bodyLarge),
                  const SizedBox(height: Gap.sm),
                  Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                    for (final p in appPalettes)
                      ChoiceChip(
                        avatar: CircleAvatar(radius: 9, backgroundColor: p.primary),
                        label: Text(p.name),
                        selected: state.paletteId == p.id,
                        onSelected: (_) => state.setPalette(p.id),
                      ),
                    if (state.systemColors != null)
                      ChoiceChip(
                        avatar: const Icon(Icons.wallpaper_rounded, size: 18),
                        label: const Text('Màu theo hình nền'),
                        selected: state.paletteId == dynamicPaletteId,
                        onSelected: (_) => state.setPalette(dynamicPaletteId),
                      ),
                  ]),
                  // 5.4: chủ đề của tôi.
                  const SizedBox(height: Gap.md),
                  Text('Chủ đề của tôi', style: context.text.bodyLarge),
                  Text('Chạm để dùng, nhấn giữ để sửa',
                      style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                  const SizedBox(height: Gap.sm),
                  Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                    for (final t in state.customThemes)
                      GestureDetector(
                        onLongPress: () => openThemeStudio(context, theme: t),
                        child: ChoiceChip(
                          avatar: CircleAvatar(radius: 9, backgroundColor: t.primary),
                          label: Text(t.name),
                          selected: state.paletteId == t.id,
                          onSelected: (_) => state.setPalette(t.id),
                        ),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Tạo chủ đề'),
                      onPressed: () => openThemeStudio(context),
                    ),
                    // 5.4.1: 12 mẫu phối sẵn, chọn rồi chỉnh tiếp.
                    ActionChip(
                      avatar: const Icon(Icons.auto_awesome_mosaic_rounded, size: 18),
                      label: const Text('Mẫu có sẵn'),
                      onPressed: () => showThemeTemplates(context),
                    ),
                    if (state.customThemeById(state.paletteId) case final cur?)
                      ActionChip(
                        avatar: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Sửa chủ đề đang dùng'),
                        onPressed: () => openThemeStudio(context, theme: cur),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.qr_code_rounded, size: 18),
                      label: const Text('Nhập mã chủ đề'),
                      onPressed: () => importThemeDialog(context),
                    ),
                  ]),
                  const SizedBox(height: Gap.md),
                  ThemePreview(palette: state.palette, season: state.season),
                  if (state.palette.prefersDark && state.themeMode == ThemeMode.system)
                    Padding(
                      padding: const EdgeInsets.only(top: Gap.sm),
                      child: Text('Chủ đề Đêm luôn hiện tối khi chế độ màu là "Theo hệ thống".',
                          style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                    ),
                ]),
              ),
              const Divider(),
              // 5.4.1: phông chữ.
              const Padding(
                padding: EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
                child: FontSettings(),
              ),
              const Divider(),
              const Padding(
                padding: EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
                child: BackgroundSettings(),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Chủ đề mùa', style: context.text.bodyLarge),
                  Text('Chỉ đổi màu nhấn và hình gấu trúc, không đổi gì khác',
                      style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                  const SizedBox(height: Gap.sm),
                  Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                    for (final (v, label) in const [
                      ('off', 'Tắt'),
                      ('auto', 'Tự động theo ngày'),
                      ('tet', 'Tết'),
                      ('trungthu', 'Trung thu'),
                      ('noel', 'Giáng sinh'),
                    ])
                      ChoiceChip(
                        label: Text(label),
                        selected: state.seasonSetting == v,
                        onSelected: (_) => state.setSeason(v),
                      ),
                  ]),
                ]),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Hiệu ứng kính mờ'),
                subtitle: const Text('Thanh tab, tấm trượt, thanh nhập nhanh trong mờ. Tắt nếu máy chạy chậm.'),
                value: state.glass,
                onChanged: state.setGlass,
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Hiển thị gọn'),
                subtitle: const Text('Thẻ việc sát nhau hơn, thấy nhiều việc hơn; vùng chạm vẫn đủ lớn'),
                value: state.compact,
                onChanged: state.setCompact,
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Ghi chú dạng lưới'),
                subtitle: const Text('Tắt để xem ghi chú dạng danh sách'),
                value: state.notesAsGrid,
                onChanged: state.setNotesAsGrid,
              ),
            ])),
            ('tinh nang thoi quen tap trung ghim lich tren may google calendar su kien', Group(title: 'Tính năng', icon: Icons.widgets_rounded, color: _teal, children: [
              // 5.2: lịch trên máy (Google Calendar…) trong tab Lịch, chỉ đọc.
              SwitchListTile(
                secondary: const Icon(Icons.event_rounded),
                title: const Text('Hiện lịch trên máy'),
                subtitle: const Text('Sự kiện Google Calendar và các lịch khác trên điện thoại hiện trong tab Lịch. '
                    'Chỉ đọc, không gửi đi đâu, không cần đăng nhập'),
                value: state.deviceCalendarOn,
                onChanged: (v) => _run(() async {
                  final ok = await state.setDeviceCalendar(v);
                  if (!ok && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: const Text('Chưa được phép đọc lịch. Bạn có thể cấp quyền "Lịch" cho ReminderT trong cài đặt app.'),
                      action: SnackBarAction(label: 'Mở cài đặt', onPressed: PlatformBridge.instance.openAppDetails),
                    ));
                  }
                }),
              ),
              if (state.deviceCalendarOn && state.deviceCalendar.failed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(56, 0, Gap.lg, Gap.sm),
                  child: statusText('Không đọc được lịch: có thể quyền "Lịch" đã bị tắt.', bad: true),
                ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.spa_rounded),
                title: const Text('Thói quen'),
                subtitle: const Text('Tắt để ẩn khỏi Hôm nay và menu. Dữ liệu vẫn giữ; lời nhắc chỉnh riêng ở mục Nhắc nhở'),
                value: state.showHabits,
                onChanged: state.setShowHabits,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.timer_rounded),
                title: const Text('Tập trung'),
                subtitle: const Text('Nút Bắt đầu trên việc và hẹn giờ tập trung'),
                value: state.showFocus,
                onChanged: state.setShowFocus,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.push_pin_rounded),
                title: const Text('Ghi chú ghim trên Hôm nay'),
                value: state.showPinnedOnToday,
                onChanged: state.setShowPinnedOnToday,
              ),
            ])),
            ('goc dong hanh gau truc thu cung cay hat nang am thanh', const CompanionSettingsGroup()),
            ('trai nghiem sap xep hom nay widget an noi dung mau widget meo goi y huong dan', Group(title: 'Trải nghiệm', icon: Icons.dashboard_customize_rounded, color: _blue, children: [
              ListTile(
                leading: const Icon(Icons.view_agenda_rounded),
                title: const Text('Sắp xếp màn Hôm nay'),
                subtitle: const Text('Ẩn hoặc đổi thứ tự các khu vực'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => editTodaySections(context),
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.visibility_off_rounded),
                title: const Text('Ẩn nội dung trên widget'),
                subtitle: const Text('Widget màn hình chính chỉ hiện số lượng, không hiện tên việc'),
                value: state.widgetPrivate,
                onChanged: state.setWidgetPrivate,
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.lightbulb_outline_rounded),
                title: const Text('Hiện mẹo khi mở app'),
                subtitle: const Text('Mỗi ngày một mẹo nhỏ ở cuối màn hình'),
                value: state.tipsOn,
                onChanged: state.setTipsOn,
              ),
              ListTile(
                leading: const Icon(Icons.tips_and_updates_outlined),
                title: const Text('Mẹo dùng app'),
                subtitle: statusText('${featureTips.length} mẹo giúp dùng app nhanh hơn'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openTips(context),
              ),
              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.format_color_fill_rounded),
                title: const Text('Widget dùng màu của app'),
                subtitle: const Text('Widget đổi theo bảng màu và chủ đề bạn chọn (Android 12 trở lên). Tắt thì theo màu hệ thống'),
                value: state.widgetAppColors,
                onChanged: state.setWidgetAppColors,
              ),
            ])),
            // Chỉ hiện khi đã cấu hình máy chủ (env/online.json).
            if (state.online != null)
              ('truc tuyen tai khoan dong bo chia se', Group(title: 'Trực tuyến', icon: Icons.cloud_rounded, color: _blue, children: [
                ListenableBuilder(
                  listenable: state.online!,
                  builder: (context, _) {
                    final svc = state.online!;
                    return ListTile(
                      leading: const Icon(Icons.cloud_rounded),
                      title: const Text('Tài khoản và đồng bộ'),
                      subtitle: statusText(!svc.signedIn
                          ? 'Chưa đăng nhập. App vẫn chạy đầy đủ trên máy này.'
                          : !svc.syncOn
                              ? '${svc.email}, đồng bộ đang tắt'
                              : svc.lastError ?? '${svc.email}, đồng bộ đang bật',
                          bad: svc.lastError != null),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openOnline(context),
                    );
                  },
                ),
              ])),
            ('khoa app ma pin van tay ghi chu bi mat bao mat', const Group(title: 'Khoá app và ghi chú bí mật', icon: Icons.lock_rounded, color: _slate, children: [LockSettingsSection()])),
            ('du lieu nhap viec todoist google tasks import sao luu mat khau ma hoa khoi phuc tu dong csv pdf ics in xuat nhan du lieu mau xoa thu muc the nho google drive dam may tai khoan lich calendar dang nhap', Group(title: 'Dữ liệu', icon: Icons.storage_rounded, color: _green, children: [
              ListTile(
                leading: const Icon(Icons.account_circle_rounded),
                title: const Text('Google: sao lưu Drive, Google Calendar'),
                subtitle: state.googleUser != null && state.driveNeedsConsent
                    ? statusText('Đã liên kết, nhưng sao lưu Drive chưa được phép. Chạm để bật', bad: true)
                    : statusText(state.googleUser != null
                        ? 'Đã liên kết ${state.googleUser!.email}'
                        : (state.calendarExportOn ? 'Đang đưa việc sang lịch' : 'Chưa liên kết')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openGoogleScreen(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.upload_file_rounded),
                title: const Text('Sao lưu ra file'),
                subtitle: statusText(state.lastBackupAt == null
                    ? 'Chưa sao lưu lần nào'
                    : 'Lần gần nhất: ${formatDateTimeFull(state.lastBackupAt!)}'),
                onTap: () => _run(() => exportBackup(context)),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Khôi phục từ file'),
                subtitle: statusText('Thay toàn bộ dữ liệu hiện có. App xem trước nội dung và tạo bản dự phòng trước khi thay.'),
                onTap: () => _run(() => importBackup(context)),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.enhanced_encryption_outlined),
                title: const Text('Mật khẩu cho bản sao lưu'),
                subtitle: statusText(state.backupPasswordOn
                    ? 'Đang bật: file ra ngoài máy và bản trên Drive đều được khoá'
                    : 'Chưa đặt. File sao lưu ai mở cũng đọc được'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showBackupPasswordSheet(context),
              ),              const Divider(indent: 56),
              SwitchListTile(
                secondary: const Icon(Icons.backup_outlined),
                title: const Text('Sao lưu tự động mỗi tuần'),
                subtitle: statusText(
                  state.autoBackupError ??
                      (!state.autoBackupOn
                          ? 'Đang tắt'
                          : state.lastAutoBackupAt == null
                              ? 'Chưa có bản nào. Giữ 4 bản gần nhất trong máy.'
                              : 'Lần gần nhất: ${formatDateTimeFull(state.lastAutoBackupAt!)}. Giữ 4 bản gần nhất trong máy.'),
                  bad: state.autoBackupError != null,
                ),
                value: state.autoBackupOn,
                onChanged: state.setAutoBackup,
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.drive_folder_upload_rounded),
                title: Text(state.backupFolderUri == null ? 'Chép bản tự động ra thư mục' : 'Chép ra: ${state.backupFolderName ?? 'thư mục đã chọn'}'),
                subtitle: statusText(state.backupFolderUri == null
                    ? 'Chưa chọn, bản tự động chỉ nằm trong máy. Chọn thẻ nhớ, Tải xuống hoặc thư mục của app lưu trữ đám mây.'
                    : 'Mỗi lần sao lưu tự động sẽ chép thêm một bản ra đây, giữ 4 bản mới nhất.'),
                onTap: () => _run(() async {
                  final messenger = ScaffoldMessenger.of(context);
                  final ok = await state.chooseBackupFolder();
                  if (ok) {
                    showMessage(messenger, state.autoBackupError ?? 'Đã chép một bản ra "${state.backupFolderName}".',
                        error: state.autoBackupError != null);
                  }
                }),
              ),
              if (state.backupFolderUri != null)
                _ActionRow(label: 'Ngừng chép ra thư mục', onPressed: () => _run(state.clearBackupFolder)),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: const Text('Bản sao lưu tự động'),
                subtitle: statusText('Khôi phục, lưu ra ngoài hoặc sao lưu ngay'),
                onTap: () => showAutoBackups(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.move_to_inbox_outlined),
                title: const Text('Nhập việc từ app khác'),
                subtitle: statusText('Google Calendar (.ics), Google Tasks, Todoist, CSV hoặc dán danh sách'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showImportSheet(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.table_view_outlined),
                title: const Text('Xuất CSV'),
                subtitle: statusText('Mở bằng Excel hoặc Google Sheets'),
                onTap: () => exportCsv(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('Xuất PDF hoặc lịch .ics'),
                subtitle: statusText('In kế hoạch, hoặc nhập việc vào lịch khác'),
                onTap: () => showExportSheet(context),
              ),
              const Divider(indent: 56),
              if (!state.sampleIds.isEmpty) ...[
                ListTile(
                  leading: const Icon(Icons.science_outlined),
                  title: const Text('Xoá dữ liệu mẫu'),
                  subtitle: statusText('Chỉ xoá các việc, ghi chú, thói quen mẫu; dữ liệu của bạn giữ nguyên'),
                  onTap: () => removeSampleDataWithMessage(context),
                ),
                const Divider(indent: 56),
              ],
              ListTile(
                leading: const Icon(Icons.label_outline_rounded),
                title: const Text('Quản lý nhãn'),
                subtitle: statusText('${state.tagInfos.length} nhãn'),
                onTap: () => _manageTags(context),
              ),
            ])),
            ('thong tin gioi thieu phien ban quyen rieng tu giay phep tien do huong dan', Group(title: 'Thông tin ứng dụng', icon: Icons.info_rounded, color: _violet, children: [
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: Text('Giới thiệu ReminderT $appVersion'),
                subtitle: const Text('Có gì mới, quyền riêng tư, giấy phép'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openAbout(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.school_rounded),
                title: const Text('Xem lại hướng dẫn đầu'),
                onTap: () => openOnboarding(context),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.donut_large_rounded),
                title: const Text('Cách tính tiến độ hôm nay'),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('Cách tính tiến độ'),
                    content: const Text(progressExplanation),
                    actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đã hiểu'))],
                  ),
                ),
              ),
            ])),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _manageTags(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (ctx) => Consumer<AppState>(
        builder: (ctx, state, _) => SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: Gap.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
              child: Text('Nhãn', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            if (state.tagInfos.isEmpty)
              const StateView(kind: StateKind.empty, compact: true, title: 'Chưa có nhãn nào',
                  message: 'Tạo nhãn khi thêm việc hoặc ghi chú.'),
            for (final t in state.tagInfos)
              ListTile(
                leading: Icon(Icons.circle_rounded, color: Color(t.color)),
                title: Text(t.name),
                trailing: IconButton(
                  tooltip: 'Xoá nhãn',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: ctx,
                      builder: (d) => AlertDialog(
                        title: Text('Xoá nhãn "${t.name}"?'),
                        content: const Text('Các việc và ghi chú đang dùng nhãn này sẽ thành không nhãn.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Huỷ')),
                          FilledButton(onPressed: () => Navigator.pop(d, true), child: const Text('Xoá')),
                        ],
                      ),
                    );
                    if (ok == true) await state.deleteTag(t.name);
                  },
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Nút hành động đặt dưới một mục cài đặt (không chen vào bên phải, nên
/// không bị ép khi chữ lớn).
/// Bảng ẩn / đổi thứ tự các khu vực trên màn Hôm nay.
Future<void> editTodaySections(BuildContext context) {
  final state = context.read<AppState>();
  final order = [...state.todaySections];
  final hidden = {...state.hiddenTodaySections};
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        void move(int i, int d) {
          final j = i + d;
          if (j < 0 || j >= order.length) return;
          setSheet(() {
            final x = order.removeAt(i);
            order.insert(j, x);
          });
          state.setTodaySections(order, hidden);
        }

        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Gap.lg), children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
              child: Text('Màn Hôm nay', style: ctx.text.titleLarge),
            ),
            for (var i = 0; i < order.length; i++)
              ListTile(
                leading: Checkbox(
                  value: !hidden.contains(order[i]),
                  semanticLabel: 'Hiện ${todaySectionNames[order[i]]}',
                  onChanged: (v) {
                    setSheet(() => v == true ? hidden.remove(order[i]) : hidden.add(order[i]));
                    state.setTodaySections(order, hidden);
                  },
                ),
                title: Text(todaySectionNames[order[i]]!),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: 'Đưa ${todaySectionNames[order[i]]} lên',
                    onPressed: i == 0 ? null : () => move(i, -1),
                    icon: const Icon(Icons.arrow_upward_rounded),
                  ),
                  IconButton(
                    tooltip: 'Đưa ${todaySectionNames[order[i]]} xuống',
                    onPressed: i == order.length - 1 ? null : () => move(i, 1),
                    icon: const Icon(Icons.arrow_downward_rounded),
                  ),
                ]),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: () {
                    setSheet(() {
                      order
                        ..clear()
                        ..addAll(defaultTodaySections);
                      hidden.clear();
                    });
                    state.setTodaySections(order, hidden);
                  },
                  child: const Text('Về mặc định'),
                ),
              ),
            ),
          ]),
        );
      },
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(64, 0, Gap.lg, Gap.sm),
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonal(onPressed: onPressed, child: Text(label)),
        ),
      );
}

/// Mọi tuỳ chọn đồng hành trong một nhóm. Ẩn mô-đun không xoá dữ liệu,
/// không bỏ thành quả và không đổi lịch nhắc. Không có lời nhắc chăm thú.
class CompanionSettingsGroup extends StatelessWidget {
  const CompanionSettingsGroup({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final pet = state.pet;
    final modeLabel = switch (state.companionMode) {
      'garden' => 'Trồng cây',
      'pet' => 'Nuôi thú',
      'both' => 'Trồng cây và nuôi thú',
      'later' => 'Để sau (chưa dùng)',
      _ => 'Chưa chọn',
    };
    final on = state.cornerVisible;
    return Group(title: 'Góc đồng hành', icon: Icons.yard_rounded, color: const Color(0xFF3F9A4A), children: [
      SwitchListTile(
        secondary: const Icon(Icons.yard_rounded),
        title: const Text('Hiện Góc đồng hành'),
        subtitle: const Text('Tắt để tắt hẳn trò chơi hoá: không hiện cây, thú, Hạt nắng. Dữ liệu, thành quả và lời nhắc vẫn giữ nguyên'),
        value: on,
        onChanged: state.setCornerVisible,
      ),
      if (on) ...[
        const Divider(indent: 56),
        ListTile(
          leading: const Icon(Icons.tune_rounded),
          title: const Text('Bạn đồng hành'),
          subtitle: Text(modeLabel),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => showModalBottomSheet(
            context: context,
            sheetAnimationStyle: context.sheetMotion,
            isScrollControlled: true,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
                child: CompanionChooser(onChosen: () => Navigator.pop(ctx)),
              ),
            ),
          ),
        ),
        if (state.showPet && pet != null) ...[
          const Divider(indent: 56),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.lg, Gap.md),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Nhân vật chính', style: context.text.bodyLarge),
              Text('Hiện cạnh lời chào và trong lúc tập trung', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              const SizedBox(height: Gap.sm),
              Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                ChoiceChip(
                  avatar: const Icon(Icons.eco_rounded, size: 18),
                  label: const Text('Bạn Mầm'),
                  selected: state.mainCharacter == 'plant',
                  onSelected: (_) => state.setMainCharacter('plant'),
                ),
                for (final p in state.companion.pets)
                  ChoiceChip(
                    avatar: const Icon(Icons.pets_rounded, size: 18),
                    label: Text(p.name, overflow: TextOverflow.ellipsis),
                    tooltip: p.kind.name,
                    selected: state.mainCharacter == 'pet' && state.pet?.id == p.id,
                    onSelected: (_) => state.setMainPet(p.id!),
                  ),
              ]),
            ]),
          ),
        ],
      ],
      const Divider(indent: 56),
      SwitchListTile(
        secondary: const Icon(Icons.emoji_nature_rounded),
        title: const Text('Nhân vật và lời nhắn'),
        subtitle: const Text('Lời nhắn ngắn khi bắt đầu, khi xong hết việc và lúc tổng kết ngày'),
        value: state.showCompanion,
        onChanged: state.setShowCompanion,
      ),
      if (state.showCompanion) ...[
        const Divider(indent: 56),
        SwitchListTile(
          secondary: const Icon(Icons.today_rounded),
          title: const Text('Hiện nhân vật trên Hôm nay'),
          value: state.charOnToday,
          onChanged: state.setCharOnToday,
        ),
        const Divider(indent: 56),
        SwitchListTile(
          secondary: const Icon(Icons.timer_rounded),
          title: const Text('Hiện nhân vật khi Tập trung'),
          value: state.charOnFocus,
          onChanged: state.setCharOnFocus,
        ),
      ],
      const Divider(indent: 56),
      SwitchListTile(
        secondary: const Icon(Icons.auto_awesome_rounded),
        title: const Text('Chuyển động và hiệu ứng'),
        subtitle: Text(MediaQuery.disableAnimationsOf(context)
            ? 'Máy đang bật giảm chuyển động: nhân vật đứng yên, hiệu ứng ở mức tối thiểu'
            : 'Nhân vật thở, đuôi đung đưa; hiệu ứng mừng và thanh tiến độ. Tắt thì dùng hình tĩnh'),
        value: state.effects,
        onChanged: state.setEffects,
      ),
      const Divider(indent: 56),
      SwitchListTile(
        secondary: const Icon(Icons.vibration_rounded),
        title: const Text('Rung nhẹ'),
        subtitle: const Text('Khi đánh dấu xong, ghi thói quen và vuốt ve nhân vật'),
        value: state.haptics,
        onChanged: state.setHaptics,
      ),
      const Divider(indent: 56),
      SwitchListTile(
        secondary: const Icon(Icons.volume_up_rounded),
        title: const Text('Âm thanh khi chạm nhân vật'),
        subtitle: const Text('Tiếng "tách" nhẹ của hệ thống. Mặc định tắt'),
        value: state.petSound,
        onChanged: state.setPetSound,
      ),
      const Divider(indent: 56),
      ListTile(
        leading: const SeedIcon(size: 24),
        title: const Text('Cách nhận Hạt nắng'),
        subtitle: Text('Việc +${RewardRules.taskSeeds}, thói quen đạt +${RewardRules.habitSeeds}, mỗi ${RewardRules.focusMinutesPerSeed} phút tập trung +1'),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => showRewardRules(context),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.md),
        child: Text('Không có lời nhắc chăm thú. Cây và thú không bao giờ héo, đói hay bỏ đi khi bạn vắng. '
            'Tắt mọi thứ ở đây không ảnh hưởng việc, lịch, ghi chú hay lời nhắc.',
            style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      ),
    ]);
  }
}

const _violet = Color(0xFF6C5CE7);
const _teal = Color(0xFF0E9F8E);
const _blue = Color(0xFF2F7DE1);
const _orange = Color(0xFFE8772E);
const _slate = Color(0xFF5B6478);
const _green = Color(0xFF3F9A4A);

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: Gap.sm),
        child: TextField(
          controller: controller,
          textInputAction: TextInputAction.search,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            hintText: 'Tìm cài đặt',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Xoá nội dung tìm',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      controller.clear();
                      onChanged();
                    },
                  ),
          ),
        ),
      );
}

/// 5.2: tiêu đề nhỏ chia các phần trong một nhóm cài đặt.
class _SubHeader extends StatelessWidget {
  final String text;
  const _SubHeader(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.lg, Gap.lg, Gap.xs),
        child: Semantics(
          header: true,
          child: Text(text, style: context.text.labelLarge?.copyWith(color: context.colors.primary)),
        ),
      );
}
