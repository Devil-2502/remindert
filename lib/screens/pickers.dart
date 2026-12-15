import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ui/theme.dart';
import 'format.dart';

/// Chọn ngày rồi giờ. Trả về null nếu người dùng huỷ.
Future<DateTime?> pickDateTime(BuildContext context, {DateTime? initial}) async {
  final now = DateTime.now();
  final start = initial ?? now.add(const Duration(hours: 1));
  final date = await showDatePicker(
    context: context,
    initialDate: start,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 5),
    helpText: 'Chọn ngày',
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(start),
    helpText: 'Chọn giờ',
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

DateTime _roundUp(DateTime d) {
  // Làm tròn lên phút để giờ hiển thị gọn.
  final r = DateTime(d.year, d.month, d.day, d.hour, d.minute);
  return r.isBefore(d) ? r.add(const Duration(minutes: 1)) : r;
}

/// Các mốc chọn nhanh cho màn thêm/sửa việc, tính từ [now].
List<(String, DateTime)> quickTimes(DateTime now) {
  final tonight = DateTime(now.year, now.month, now.day, 20);
  return [
    ('10 phút nữa', _roundUp(now.add(const Duration(minutes: 10)))),
    ('1 giờ nữa', _roundUp(now.add(const Duration(hours: 1)))),
    if (now.isBefore(tonight.subtract(const Duration(minutes: 30)))) ('Tối nay 20:00', tonight),
    ('Ngày mai 08:00', DateTime(now.year, now.month, now.day + 1, 8)),
    ('Thứ Hai tới 08:00', DateTime(now.year, now.month, now.day + (8 - now.weekday), 8)),
  ];
}

/// 5.1: chip gợi ý của thanh nhập nhanh: Hôm nay, Tối nay, Mai (gọn, quen thuộc).
List<(String, DateTime)> quickAddChips(DateTime now) {
  final tonight = DateTime(now.year, now.month, now.day, 20);
  final soon = _roundUp(now.add(const Duration(hours: 1)));
  return [
    if (isSameDayLocal(soon, now)) ('Hôm nay ${_hm(soon)}', soon),
    if (now.isBefore(tonight.subtract(const Duration(minutes: 30)))) ('Tối nay 20:00', tonight),
    ('Mai 08:00', DateTime(now.year, now.month, now.day + 1, 8)),
    ('10 phút nữa', _roundUp(now.add(const Duration(minutes: 10)))),
  ];
}

bool isSameDayLocal(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
String _hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// Các mốc dời lịch: hôm nay / ngày mai với giờ cụ thể.
List<(String, DateTime)> postponeTimes(DateTime now) {
  final today = [
    for (final h in [9, 12, 15, 18, 20])
      if (DateTime(now.year, now.month, now.day, h).isAfter(now.add(const Duration(minutes: 15))))
        ('Hôm nay, ${h.toString().padLeft(2, '0')}:00', DateTime(now.year, now.month, now.day, h)),
  ];
  return [
    ...today.take(2),
    for (final h in [8, 12, 18])
      ('Ngày mai, ${h.toString().padLeft(2, '0')}:00', DateTime(now.year, now.month, now.day + 1, h)),
    ('Thứ Hai tới, 08:00', DateTime(now.year, now.month, now.day + (8 - now.weekday), 8)),
  ];
}

/// 5.1: ba mốc hoãn nhanh khi vuốt trái: +1 giờ, tối nay 20:00, mai 08:00.
List<(String, DateTime)> swipePostponeTimes(DateTime now) {
  final tonight = DateTime(now.year, now.month, now.day, 20);
  return [
    ('+1 giờ', _roundUp(now.add(const Duration(hours: 1)))),
    if (now.isBefore(tonight.subtract(const Duration(minutes: 30)))) ('Tối nay 20:00', tonight),
    ('Mai 08:00', DateTime(now.year, now.month, now.day + 1, 8)),
  ];
}

/// Bảng hoãn gọn sau khi vuốt trái: ba nút lớn + "Giờ khác…".
Future<DateTime?> showSwipePostponeSheet(BuildContext context, {DateTime? now}) async {
  final n = now ?? DateTime.now();
  final v = await showModalBottomSheet<Object>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: context.sheetMotion,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Hoãn việc này đến', style: ctx.text.titleLarge),
          const SizedBox(height: Gap.md),
          Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            for (final (label, at) in swipePostponeTimes(n))
              FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                onPressed: () => Navigator.pop(ctx, at),
                child: Text(label),
              ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () => Navigator.pop(ctx, 'more'),
              child: const Text('Giờ khác…'),
            ),
          ]),
        ]),
      ),
    ),
  );
  if (v is DateTime) return v;
  if (v == 'more' && context.mounted) return showPostponeSheet(context);
  return null;
}

/// Bảng dời lịch (đổi hạn của lần này). Trả về hạn mới hoặc null.
Future<DateTime?> showPostponeSheet(BuildContext context, {String title = 'Dời lịch sang'}) {
  final now = DateTime.now();
  return showModalBottomSheet<DateTime>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _OptionSheet(
      title: title,
      options: [for (final (label, t) in postponeTimes(now)) (label, Icons.event_rounded, t)],
      customLabel: 'Chọn ngày và giờ khác…',
    ),
  );
}

/// Bảng hoãn nhắc (giữ hạn, chỉ dời thời điểm nhắc). Trả về giờ nhắc mới.
Future<DateTime?> showSnoozeSheet(BuildContext context) {
  final now = DateTime.now();
  return showModalBottomSheet<DateTime>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => _OptionSheet(
      title: 'Hoãn nhắc đến',
      subtitle: 'Hạn của việc giữ nguyên, chỉ lời nhắc được dời.',
      options: [
        for (final (label, d) in [
          ('10 phút nữa', const Duration(minutes: 10)),
          ('30 phút nữa', const Duration(minutes: 30)),
          ('1 giờ nữa', const Duration(hours: 1)),
          ('3 giờ nữa', const Duration(hours: 3)),
        ])
          (label, Icons.snooze_rounded, _roundUp(now.add(d))),
        ('Sáng mai, 08:00', Icons.wb_sunny_rounded, DateTime(now.year, now.month, now.day + 1, 8)),
      ],
      customLabel: 'Chọn giờ khác…',
    ),
  );
}

class _OptionSheet extends StatelessWidget {
  const _OptionSheet({required this.title, this.subtitle, required this.options, required this.customLabel});
  final String title;
  final String? subtitle;
  final List<(String, IconData, DateTime)> options;
  final String customLabel;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: Gap.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: context.text.titleLarge),
              if (subtitle != null)
                Text(subtitle!, style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            ]),
          ),
          for (final (label, icon, time) in options)
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              trailing: Text(formatDue(time), style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              onTap: () => Navigator.pop(context, time),
            ),
          ListTile(
            leading: const Icon(Icons.edit_calendar_rounded),
            title: Text(customLabel),
            onTap: () async {
              final t = await pickDateTime(context);
              if (t != null && context.mounted) Navigator.pop(context, t);
            },
          ),
        ],
      ),
    );
  }
}

/// Xin quyền thông báo đúng lúc đặt lời nhắc đầu tiên, kèm lời giải thích.
/// Chỉ hỏi một lần; các lần sau trả về ngay.
Future<void> askReminderPermissionOnce(BuildContext context) async {
  final state = context.read<AppState>();
  if (state.permissionAsked) return;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.notifications_active_rounded),
      title: const Text('Cho phép ReminderT nhắc bạn?'),
      content: const Text(
        'Để lời nhắc hiện đúng giờ, app cần quyền gửi thông báo và quyền "báo thức và lời nhắc". '
        'App không cần mạng và không gửi dữ liệu đi đâu. Bạn có thể đổi lại trong Cài đặt.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Để sau')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Cho phép')),
      ],
    ),
  );
  if (ok == true) {
    await state.requestPermissions();
  } else {
    await state.markPermissionAsked();
  }
}
