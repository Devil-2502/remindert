import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/notifications.dart' show alarmChannelId;
import '../data/platform_bridge.dart';
import '../ui/theme.dart';

/// Cài đặt báo thức: bật/tắt hẳn, quyền báo thức chính xác, quyền hiện toàn
/// màn hình, âm thanh của kênh báo thức. Luôn nói rõ trạng thái thật.
class AlarmSettingsSection extends StatefulWidget {
  const AlarmSettingsSection({super.key});

  @override
  State<AlarmSettingsSection> createState() => _AlarmSettingsSectionState();
}

class _AlarmSettingsSectionState extends State<AlarmSettingsSection> with WidgetsBindingObserver {
  bool? _fullScreen;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _check();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    final fs = await PlatformBridge.instance.canFullScreen();
    if (mounted) setState(() => _fullScreen = fs);
    if (mounted) await context.read<AppState>().checkPermissions();
  }

  Widget _status(String text, {bool bad = false}) => Text(text,
      style: TextStyle(color: bad ? Theme.of(context).colorScheme.error : null, fontWeight: bad ? FontWeight.w600 : null));

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final exact = state.permission.exactAlarms;
    final on = state.alarmsEnabled;
    final alarmTasks = state.tasks.where((t) => t.alarm && !t.done && t.deletedAt == null).length;
    return Column(children: [
      SwitchListTile(
        secondary: const Icon(Icons.alarm_rounded),
        title: const Text('Cho phép kiểu báo thức'),
        subtitle: Text(on
            ? 'Việc bật "Báo thức" sẽ kêu như đồng hồ báo thức ($alarmTasks việc đang bật)'
            : 'Đang tắt: mọi việc chỉ nhắc bằng thông báo thường'),
        value: on,
        onChanged: (v) => state.setAlarmsEnabled(v),
      ),
      if (on) ...[
        const Divider(indent: 56),
        ListTile(
          leading: const Icon(Icons.schedule_rounded),
          title: const Text('Báo thức và lời nhắc chính xác'),
          subtitle: switch (exact) {
            true => _status('Đã cho phép: báo thức kêu đúng phút'),
            false => _status('Chưa cho phép: việc báo thức chỉ nhắc như thông báo thường, có thể lệch vài phút', bad: true),
            null => _status('Không kiểm tra được trên máy này'),
          },
        ),
        if (exact == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, Gap.page, Gap.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: PlatformBridge.instance.openExactAlarmSettings,
                child: const Text('Mở cài đặt "Báo thức và lời nhắc"'),
              ),
            ),
          ),
        const Divider(indent: 56),
        ListTile(
          leading: const Icon(Icons.fullscreen_rounded),
          title: const Text('Hiện toàn màn hình khi khoá máy'),
          subtitle: switch (_fullScreen) {
            true => _status('Đã cho phép'),
            false => _status('Chưa cho phép: báo thức chỉ hiện như thông báo nổi, không bật sáng màn hình khoá', bad: true),
            null => _status('Không kiểm tra được trên máy này'),
          },
        ),
        if (_fullScreen == false)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, Gap.page, Gap.sm),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: PlatformBridge.instance.openFullScreenSettings,
                child: const Text('Mở cài đặt hiện toàn màn hình'),
              ),
            ),
          ),
        const Divider(indent: 56),
        ListTile(
          leading: const Icon(Icons.volume_up_rounded),
          title: const Text('Âm thanh và rung của báo thức'),
          subtitle: const Text('Đổi trong cài đặt kênh "Báo thức việc" của điện thoại'),
          trailing: const Icon(Icons.open_in_new_rounded),
          onTap: () => PlatformBridge.instance.openNotificationChannel(alarmChannelId),
        ),
      ],
    ]);
  }
}
