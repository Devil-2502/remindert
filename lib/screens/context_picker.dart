import 'package:material_ui/material_ui.dart';

import '../data/context_triggers.dart';
import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import 'feedback.dart';

/// 5.4: chọn nhắc theo ngữ cảnh cho một việc: không, khi cắm sạc, khi nối Bluetooth.
class ContextPicker extends StatelessWidget {
  const ContextPicker({super.key, required this.value, required this.onChanged});
  final ContextTrigger? value;
  final ValueChanged<ContextTrigger?> onChanged;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Nhắc theo ngữ cảnh', style: context.text.titleSmall),
      const SizedBox(height: Gap.xs),
      Text('Nhắc thêm khi bạn làm việc này, kể cả khi việc không có giờ.',
          style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      const SizedBox(height: Gap.sm),
      Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
        ChoiceChip(label: const Text('Không'), selected: v == null, onSelected: (_) => onChanged(null)),
        ChoiceChip(
          avatar: const Icon(Icons.battery_charging_full_rounded, size: 18),
          label: const Text('Khi cắm sạc'),
          selected: v?.kind == ContextKind.charge,
          onSelected: (_) => onChanged(const ContextTrigger(taskId: 0, kind: ContextKind.charge)),
        ),
        ChoiceChip(
          avatar: const Icon(Icons.bluetooth_rounded, size: 18),
          label: Text(v?.kind == ContextKind.bluetooth ? v!.label : 'Khi nối Bluetooth…'),
          selected: v?.kind == ContextKind.bluetooth,
          onSelected: (_) async {
            final c = await pickBluetoothDevice(context);
            if (c != null) onChanged(c);
          },
        ),
      ]),
    ]);
  }
}

/// Xin quyền rồi cho chọn một thiết bị đã ghép đôi (xe, tai nghe, loa).
Future<ContextTrigger?> pickBluetoothDevice(BuildContext context) async {
  final messenger = ScaffoldMessenger.of(context);
  final b = PlatformBridge.instance;
  if (!await b.requestPermission('bluetooth') && await b.sdkInt() >= 31) {
    showMessage(messenger, 'Cần quyền "Thiết bị ở gần" để biết khi nào điện thoại nối Bluetooth.', error: true);
    return null;
  }
  final devices = await b.bluetoothDevices();
  if (!context.mounted) return null;
  if (devices == null || devices.isEmpty) {
    showMessage(
        messenger,
        devices == null
            ? 'Máy này chưa đọc được Bluetooth. Kiểm tra Bluetooth đã bật chưa.'
            : 'Chưa có thiết bị Bluetooth nào đã ghép đôi. Ghép đôi xe / tai nghe trong Cài đặt trước nhé.',
        error: true);
    return null;
  }
  return showModalBottomSheet<ContextTrigger>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .7),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            child: Text('Nhắc khi nối với', style: ctx.text.titleLarge),
          ),
          Flexible(
            child: ListView(shrinkWrap: true, children: [
              for (final d in devices)
                ListTile(
                  leading: const Icon(Icons.bluetooth_rounded),
                  title: Text(d.name),
                  onTap: () => Navigator.pop(
                      ctx, ContextTrigger(taskId: 0, kind: ContextKind.bluetooth, device: d.address, deviceName: d.name)),
                ),
            ]),
          ),
        ]),
      ),
    ),
  );
}
