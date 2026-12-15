import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/device_calendar.dart';
import '../data/models.dart';
import '../ui/theme.dart';
import 'format.dart';
import 'task_editor.dart';

/// 5.2: hiển thị sự kiện của lịch trên máy (Google Calendar…) trong tab Lịch.
/// Chỉ đọc: chạm vào để xem chi tiết hoặc tạo việc từ sự kiện.

Color eventColor(BuildContext context, DeviceEvent e) =>
    e.color == null ? context.colors.tertiary : Color(e.color!).withAlpha(0xFF);

String eventTimeText(DeviceEvent e, DateTime day) {
  if (e.allDay) return 'Cả ngày';
  final startsToday = isSameDay(e.start, day);
  final endsToday = isSameDay(e.end, day) || e.end == DateTime(day.year, day.month, day.day + 1);
  final from = startsToday ? formatTime(e.start) : 'Từ hôm trước';
  if (e.end == e.start) return from;
  final to = endsToday ? formatTime(e.end) : 'hôm sau';
  return '$from–$to';
}

/// Chi tiết sự kiện: giờ, lịch, địa điểm; nút tạo việc từ sự kiện.
Future<void> showDeviceEvent(BuildContext context, DeviceEvent e, DateTime day) {
  return showModalBottomSheet<void>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.lg),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.event_rounded, color: eventColor(sheet, e)),
              const SizedBox(width: Gap.sm),
              Expanded(child: Text(e.title, style: sheet.text.titleMedium)),
            ],
          ),
          const SizedBox(height: Gap.sm),
          Text('${formatLongDate(day)} · ${eventTimeText(e, day)}', style: sheet.text.bodyMedium),
          if (e.calendar.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text('Lịch: ${e.calendar}', style: sheet.text.bodySmall?.copyWith(color: sheet.status.subtle)),
            ),
          if (e.location.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Gap.xs),
              child: Text('Địa điểm: ${e.location}', style: sheet.text.bodySmall?.copyWith(color: sheet.status.subtle)),
            ),
          const SizedBox(height: Gap.sm),
          Text(
            'Sự kiện này nằm trong lịch của điện thoại. Muốn sửa hay xoá, hãy mở app lịch (ví dụ Google Calendar).',
            style: sheet.text.bodySmall?.copyWith(color: sheet.status.subtle),
          ),
          const SizedBox(height: Gap.md),
          Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.sm,
            alignment: WrapAlignment.end,
            children: [
              TextButton(onPressed: () => Navigator.pop(sheet), child: const Text('Đóng')),
              FilledButton.icon(
                icon: const Icon(Icons.add_task_rounded),
                label: const Text('Tạo việc từ sự kiện'),
                onPressed: () {
                  Navigator.pop(sheet);
                  openTaskEditor(context, null, prefill: taskFromEvent(e, context.read<AppState>().now));
                },
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// Việc mới lấy tên, giờ và địa điểm từ sự kiện. Sự kiện cả ngày thành hạn
/// chót 9:00 ngày đầu; sự kiện có giờ thành khung giờ (tối đa 12 tiếng).
Task taskFromEvent(DeviceEvent e, DateTime now) {
  if (e.allDay) {
    return Task(
      title: e.title,
      description: e.location,
      dueAt: DateTime(e.start.year, e.start.month, e.start.day, 9),
      createdAt: now,
    );
  }
  final minutes = e.end.difference(e.start).inMinutes;
  final dur = minutes <= 0 ? 0 : math.min(minutes, 12 * 60);
  return Task(
    title: e.title,
    description: e.location,
    dueAt: dur == 0 ? e.start : e.start.add(Duration(minutes: dur)),
    durationMin: dur,
    createdAt: now,
  );
}

/// Chip cho sự kiện cả ngày (hoặc kéo dài nhiều ngày) ở đầu lịch ngày.
class DeviceEventChip extends StatelessWidget {
  const DeviceEventChip({super.key, required this.event, required this.day});
  final DeviceEvent event;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = eventColor(context, event);
    return Semantics(
      button: true,
      label: 'Sự kiện lịch máy: ${event.title}, ${eventTimeText(event, day)}',
      excludeSemantics: true,
      child: ActionChip(
        avatar: Icon(Icons.event_rounded, size: 16, color: c),
        backgroundColor: Color.alphaBlend(c.withValues(alpha: .12), context.colors.surface),
        side: BorderSide(color: c.withValues(alpha: .4)),
        label: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 220),
          child: Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        onPressed: () => showDeviceEvent(context, event, day),
      ),
    );
  }
}

/// Khối sự kiện trên dòng thời gian (làn riêng bên phải, không kéo được).
class DeviceEventBlock extends StatelessWidget {
  const DeviceEventBlock({super.key, required this.event, required this.day, required this.height});
  final DeviceEvent event;
  final DateTime day;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = eventColor(context, event);
    final time = eventTimeText(event, day);
    return Semantics(
      button: true,
      label: 'Sự kiện lịch máy: ${event.title}, $time',
      excludeSemantics: true,
      child: Material(
        color: Color.alphaBlend(c.withValues(alpha: .14), context.colors.surface),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md - 2),
          side: BorderSide(color: c.withValues(alpha: .45), style: BorderStyle.solid),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showDeviceEvent(context, event, day),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(5, 3, 4, 3),
            child: Align(
              alignment: Alignment.topLeft,
              child: ClipRect(
                child: Text(
                  height < 44 ? event.title : '${event.title}\n$time',
                  maxLines: height < 44 ? 1 : (height / 20).floor().clamp(2, 6),
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall?.copyWith(color: context.colors.onSurface),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dòng gọn trong lịch tuần / tháng.
class DeviceEventRow extends StatelessWidget {
  const DeviceEventRow({super.key, required this.event, required this.day});
  final DeviceEvent event;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final c = eventColor(context, event);
    final time = eventTimeText(event, day);
    return Semantics(
      button: true,
      label: 'Sự kiện lịch máy: ${event.title}, $time',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: () => showDeviceEvent(context, event, day),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.xs),
            child: Row(
              children: [
                Icon(Icons.event_rounded, size: 18, color: c),
                const SizedBox(width: Gap.sm),
                // Giờ và tên chung một đoạn chữ để chữ to vẫn xuống dòng gọn, không tràn.
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: time, style: context.text.labelLarge?.copyWith(color: c)),
                      const TextSpan(text: '   '),
                      TextSpan(text: event.title, style: context.text.bodyMedium),
                    ]),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Xếp các sự kiện có giờ trong một làn: sự kiện trùng giờ chia cột.
/// Trả về (sự kiện, cột, số cột).
List<(DeviceEvent, int, int)> layoutEventLane(List<DeviceEvent> events) {
  final sorted = [...events]..sort((a, b) => a.start.compareTo(b.start));
  final out = <(DeviceEvent, int, int)>[];
  var i = 0;
  while (i < sorted.length) {
    final cluster = <DeviceEvent>[sorted[i]];
    var end = sorted[i].end;
    var j = i + 1;
    while (j < sorted.length && sorted[j].start.isBefore(end)) {
      cluster.add(sorted[j]);
      if (sorted[j].end.isAfter(end)) end = sorted[j].end;
      j++;
    }
    final colEnds = <DateTime>[];
    final cols = <int>[];
    for (final e in cluster) {
      var c = colEnds.indexWhere((x) => !x.isAfter(e.start));
      if (c == -1) {
        colEnds.add(e.end);
        c = colEnds.length - 1;
      } else {
        colEnds[c] = e.end;
      }
      cols.add(c);
    }
    for (var k = 0; k < cluster.length; k++) {
      out.add((cluster[k], cols[k], colEnds.length));
    }
    i = j;
  }
  return out;
}
