import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/notifications.dart';
import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'battery_guide.dart';
import 'feedback.dart';
import 'format.dart';

/// 5.1: màn "Kiểm tra lời nhắc".
///
/// Một nơi duy nhất trả lời câu hỏi "Lời nhắc của mình có đến đúng giờ
/// không?": quyền nào đang thiếu (kèm nút mở thẳng trang cài đặt), gửi thử
/// thông báo / báo thức, số lời nhắc đang chờ và nhật ký đặt lại lịch nhắc.
Future<void> openReminderCheck(BuildContext context, {bool fromTest = false, bool fromAlarm = false}) =>
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ReminderCheckScreen(fromTest: fromTest, fromAlarm: fromAlarm),
    ));

/// Một mục cần kiểm tra. [ok] null = không kiểm tra được trên máy này.
class CheckItem {
  final String id;
  final IconData icon;
  final String title;
  final bool? ok;
  final String okText;
  final String badText;
  final String? actionLabel;
  final Future<void> Function()? action;

  /// Mục "nên làm" (vàng) thay vì "phải sửa" (đỏ).
  final bool soft;

  const CheckItem({
    required this.id,
    required this.icon,
    required this.title,
    required this.ok,
    required this.okText,
    required this.badText,
    this.actionLabel,
    this.action,
    this.soft = false,
  });
}

/// Danh sách mục cần kiểm tra, tách khỏi giao diện để kiểm thử.
List<CheckItem> buildCheckItems({
  required DeviceDiagnostics? diag,
  required PermissionInfo perm,
  required bool alarmsEnabled,
  required bool usesAlarms,
  Future<void> Function()? requestNotifications,
}) {
  final bridge = PlatformBridge.instance;
  final notifOk = diag?.notifications ?? perm.notifications;
  final sdk = diag?.sdk ?? 0;
  return [
    CheckItem(
      id: 'notifications',
      icon: Icons.notifications_rounded,
      title: 'Quyền gửi thông báo',
      ok: notifOk,
      okText: 'Đã cho phép',
      badText: 'Đang tắt: ReminderT không nhắc được việc nào.',
      actionLabel: 'Bật thông báo',
      action: requestNotifications ?? bridge.openAppNotificationSettings,
    ),
    if (diag != null && notifOk != false)
      CheckItem(
        id: 'channel',
        icon: Icons.tune_rounded,
        title: 'Loại thông báo "Nhắc việc"',
        ok: !diag.channelOff('reminders'),
        okText: 'Đang bật',
        badText: 'Bạn đã tắt riêng loại "Nhắc việc" trong cài đặt của điện thoại.',
        actionLabel: 'Mở cài đặt',
        action: () => bridge.openNotificationChannel('reminders'),
      ),
    CheckItem(
      id: 'exact',
      icon: Icons.schedule_rounded,
      title: 'Báo thức và lời nhắc chính xác',
      ok: diag?.exact ?? perm.exactAlarms,
      okText: sdk > 0 && sdk < 31 ? 'Máy này không cần cấp quyền riêng' : 'Đã cho phép: nhắc đúng phút',
      badText: 'Chưa cho phép: lời nhắc có thể đến trễ vài phút, báo thức chỉ hiện như thông báo thường.',
      actionLabel: 'Cho phép',
      action: bridge.openExactAlarmSettings,
    ),
    if (alarmsEnabled && usesAlarms)
      CheckItem(
        id: 'fullscreen',
        icon: Icons.fullscreen_rounded,
        title: 'Hiện báo thức toàn màn hình',
        ok: diag?.fullScreen,
        okText: 'Đã cho phép: báo thức hiện cả khi khoá màn hình',
        badText: 'Chưa cho phép: báo thức chỉ hiện ở thanh thông báo khi khoá máy.',
        actionLabel: 'Cho phép',
        action: bridge.openFullScreenSettings,
      ),
    CheckItem(
      id: 'background',
      icon: Icons.block_rounded,
      title: 'Chạy nền',
      ok: diag == null ? null : !diag.backgroundRestricted,
      okText: 'Không bị chặn',
      badText: 'Điện thoại đang chặn ReminderT chạy nền: lời nhắc có thể không đến.',
      actionLabel: 'Mở thông tin app',
      action: bridge.openAppDetails,
    ),
    CheckItem(
      id: 'battery',
      icon: Icons.battery_saver_rounded,
      title: 'Tối ưu pin',
      ok: diag?.ignoringBattery,
      okText: 'Không bị tối ưu pin: lời nhắc ổn định nhất',
      badText: 'Đang bị tối ưu pin. Phần lớn máy vẫn nhắc đúng, nhưng một số hãng có thể làm trễ hoặc bỏ lời nhắc.',
      actionLabel: 'Mở cài đặt pin',
      action: bridge.openBatterySettings,
      soft: true,
    ),
  ];
}

class ReminderCheckScreen extends StatefulWidget {
  const ReminderCheckScreen({super.key, this.fromTest = false, this.fromAlarm = false});
  final bool fromTest;
  final bool fromAlarm;

  @override
  State<ReminderCheckScreen> createState() => _ReminderCheckScreenState();
}

class _ReminderCheckScreenState extends State<ReminderCheckScreen> with WidgetsBindingObserver {
  DeviceDiagnostics? _diag;
  int? _pending;
  bool _loaded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // Quay lại từ trang cài đặt của điện thoại: đọc lại trạng thái.
    if (s == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final state = context.read<AppState>();
    final diag = await PlatformBridge.instance.diagnostics();
    await state.checkPermissions();
    final pending = await NotificationService.instance.pendingCount();
    if (!mounted) return;
    setState(() {
      _diag = diag;
      _pending = pending;
      _loaded = true;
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

  Future<void> _testNow() async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await NotificationService.instance.sendTest();
    showMessage(
      messenger,
      r.status == ScheduleStatus.failed
          ? 'Không gửi được thông báo thử. Bật quyền thông báo ở mục trên rồi thử lại.'
          : 'Đã gửi. Kéo thanh trạng thái xuống để xem, chạm vào để thử mở app.',
      error: r.status == ScheduleStatus.failed,
    );
    await _load();
  }

  Future<void> _testLater({required bool alarm}) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await NotificationService.instance.sendTestLater(alarm: alarm);
    final at = r.at == null ? '' : ' lúc ${formatTime(r.at!)}';
    showMessage(
      messenger,
      r.status == ScheduleStatus.failed
          ? 'Không đặt được ${alarm ? 'báo thức' : 'lời nhắc'} thử. Kiểm tra các quyền ở trên.'
          : alarm
              ? 'Báo thức thử sẽ kêu$at. Khoá màn hình rồi chờ.'
              : 'Lời nhắc thử sẽ đến$at. Đóng app, khoá màn hình rồi chờ.',
      error: r.status == ScheduleStatus.failed,
    );
    await _load();
  }

  Future<void> _reschedule(AppState state) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await state.rescheduleAll();
    showMessage(
      messenger,
      r.failed == 0
          ? 'Đã đặt lại lời nhắc cho ${r.total} việc.'
          : 'Đã đặt lại ${r.total - r.failed}/${r.total} lời nhắc; ${r.failed} việc chưa đặt được. Kiểm tra các quyền ở trên.',
      error: r.failed > 0,
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final usesAlarms = state.tasks.any((t) => t.alarm && !t.done && t.deletedAt == null);
    final items = buildCheckItems(
      diag: _diag,
      perm: state.permission,
      alarmsEnabled: state.alarmsEnabled,
      usesAlarms: usesAlarms,
      requestNotifications: state.fixNotifications,
    );
    final hard = items.where((i) => i.ok == false && !i.soft).length;
    final soft = items.where((i) => i.ok == false && i.soft).length;
    final brand = _diag?.brand ?? BatteryBrand.other;
    final upcoming = state.tasks.where((t) => !t.done && t.deletedAt == null && t.remindAt != null && t.remindAt!.isAfter(state.now)).length;

    return Scaffold(
      appBar: AppBar(title: const Text('Kiểm tra lời nhắc')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl * 2),
        children: [
          if (widget.fromTest)
            Padding(
              padding: const EdgeInsets.only(bottom: Gap.md),
              child: InfoBanner(
                tone: Tone.success,
                title: widget.fromAlarm ? 'Báo thức thử đã kêu' : 'Bạn vừa chạm vào thông báo thử',
                text: 'Chạm vào thông báo đã mở đúng màn hình. Phần này hoạt động tốt.',
              ),
            ),
          if (_loaded)
            InfoBanner(
              tone: hard > 0 ? Tone.error : (soft > 0 ? Tone.warning : Tone.success),
              title: hard > 0
                  ? 'Còn $hard điều cần sửa'
                  : soft > 0
                      ? 'Lời nhắc đã sẵn sàng'
                      : 'Mọi thứ đều ổn',
              text: hard > 0
                  ? 'Bấm nút ở từng mục màu đỏ bên dưới. Sửa xong quay lại đây, app tự kiểm tra lại.'
                  : soft > 0
                      ? 'Có $soft điều nên chỉnh thêm để lời nhắc ổn định hơn trên máy ${_brandName(brand)}.'
                      : 'ReminderT có đủ quyền để nhắc đúng giờ.',
            )
          else
            const Padding(
              padding: EdgeInsets.all(Gap.lg),
              child: Center(child: CircularProgressIndicator()),
            ),
          Group(title: 'Quyền và cài đặt', children: [
            for (final (i, item) in items.indexed) ...[
              if (i > 0) const Divider(indent: 56),
              _CheckTile(item: item, busy: _busy, onAction: item.action == null ? null : () => _run(item.action!)),
            ],
          ]),
          Group(title: 'Pin và tự khởi chạy', children: [
            ListTile(
              leading: const Icon(Icons.phone_android_rounded),
              title: Text(_diag == null || _diag!.manufacturer.isEmpty
                  ? 'Hướng dẫn theo hãng điện thoại'
                  : 'Máy của bạn: ${_brandName(brand)}${_diag!.model.isEmpty ? '' : ' (${_diag!.model})'}'),
              subtitle: const Text('Xiaomi, Oppo, Samsung, Vivo, Realme hay tự tắt app chạy nền. Xem cách giữ ReminderT luôn nhắc.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => openBatteryGuide(context, brand: brand),
            ),
          ]),
          Group(title: 'Thử ngay', children: [
            ListTile(
              leading: const Icon(Icons.send_rounded),
              title: const Text('Gửi thông báo thử ngay'),
              subtitle: const Text('Xem thông báo có hiện và có âm thanh không'),
              enabled: !_busy,
              onTap: () => _run(_testNow),
            ),
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.timer_outlined),
              title: const Text('Nhắc thử sau 1 phút'),
              subtitle: const Text('Đóng app, khoá màn hình rồi chờ: kiểm tra nhắc đúng giờ khi app tắt'),
              enabled: !_busy,
              onTap: () => _run(() => _testLater(alarm: false)),
            ),
            if (state.alarmsEnabled) ...[
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.alarm_rounded),
                title: const Text('Báo thức thử sau 1 phút'),
                subtitle: const Text('Kêu liên tục và hiện trên màn hình khoá, bấm Xong để tắt'),
                enabled: !_busy,
                onTap: () => _run(() => _testLater(alarm: true)),
              ),
            ],
          ]),
          Group(title: 'Lịch nhắc', children: [
            ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: Text('$upcoming việc có lời nhắc sắp tới'),
              subtitle: Text(_pending == null
                  ? 'Không đọc được số lời nhắc đang chờ trên máy này'
                  : 'Điện thoại đang giữ $_pending lời nhắc (gồm thói quen, đếm ngược, gom việc cuối ngày). App chỉ hẹn sẵn 14 ngày tới và tự nạp thêm mỗi ngày, để không chạm giới hạn khoảng 500 lời nhắc của Android.'),
            ),
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.restart_alt_rounded),
              title: const Text('Đặt lại tất cả lời nhắc'),
              subtitle: const Text('App tự làm việc này sau khi khởi động lại máy, đổi giờ, đổi múi giờ hoặc cập nhật app'),
              enabled: !_busy,
              onTap: () => _run(() => _reschedule(state)),
            ),
            if (state.rescheduleLog.isNotEmpty) ...[
              const Divider(indent: 56),
              Padding(
                padding: const EdgeInsets.fromLTRB(56, Gap.sm, Gap.page, Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Lần đặt lại gần đây', style: context.text.labelLarge),
                  const SizedBox(height: Gap.xs),
                  for (final e in state.rescheduleLog.take(5))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${formatDue(e.at, now: state.now)} · ${e.reasonText} · '
                        '${e.failed == 0 ? '${e.total} việc' : '${e.total - e.failed}/${e.total} việc, ${e.failed} lỗi'}',
                        style: context.text.bodySmall?.copyWith(
                          color: e.failed > 0 ? context.colors.error : context.status.subtle,
                        ),
                      ),
                    ),
                ]),
              ),
            ],
          ]),
        ],
      ),
    );
  }
}

String _brandName(BatteryBrand b) => switch (b) {
      BatteryBrand.xiaomi => 'Xiaomi',
      BatteryBrand.oppo => 'Oppo',
      BatteryBrand.samsung => 'Samsung',
      BatteryBrand.vivo => 'Vivo',
      BatteryBrand.realme => 'Realme',
      BatteryBrand.other => 'này',
    };

class _CheckTile extends StatelessWidget {
  const _CheckTile({required this.item, required this.busy, this.onAction});
  final CheckItem item;
  final bool busy;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final ok = item.ok;
    final colors = context.colors;
    final (icon, color, label) = switch (ok) {
      true => (Icons.check_circle_rounded, context.status.done, 'Ổn'),
      false when item.soft => (Icons.error_outline_rounded, context.status.high, 'Nên chỉnh'),
      false => (Icons.cancel_rounded, colors.error, 'Cần sửa'),
      null => (Icons.help_outline_rounded, context.status.subtle, 'Không rõ'),
    };
    return Semantics(
      container: true,
      label: '${item.title}: $label',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.md, Gap.page, Gap.md),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ExcludeSemantics(child: Icon(icon, color: color)),
          const SizedBox(width: Gap.lg),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(item.title, style: context.text.titleSmall),
              const SizedBox(height: 2),
              Text(
                switch (ok) {
                  true => item.okText,
                  false => item.badText,
                  null => 'Không kiểm tra được trên máy này',
                },
                style: context.text.bodyMedium?.copyWith(
                  color: ok == false ? (item.soft ? context.status.high : colors.error) : context.status.subtle,
                ),
              ),
              if (ok == false && item.actionLabel != null && onAction != null)
                Padding(
                  padding: const EdgeInsets.only(top: Gap.sm),
                  child: FilledButton.tonal(onPressed: busy ? null : onAction, child: Text(item.actionLabel!)),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}
