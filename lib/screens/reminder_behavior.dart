import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ui/theme.dart';

String _hm(int m) => '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// 5.1: cách nhắc — nhắc lại đến khi xác nhận, giờ yên tĩnh, thông báo
/// "đang diễn ra". Mỗi lựa chọn nói rõ điều gì sẽ xảy ra.
class ReminderBehaviorSection extends StatelessWidget {
  const ReminderBehaviorSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final q = state.quietHours;
    final sub = context.text.bodySmall?.copyWith(color: context.status.subtle);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: const Icon(Icons.replay_rounded),
          title: const Text('Nhắc lại đến khi bạn xác nhận'),
          subtitle: Text(
            state.nagEvery == 0
                ? 'Đang tắt: mỗi lời nhắc báo một lần.'
                : 'Mỗi ${state.nagEvery} phút, tối đa ${state.nagCount} lần'
                      '${state.nagHighOnly ? ', chỉ việc ưu tiên cao' : ''}. Dừng khi bạn chạm vào thông báo hoặc bấm Xong / Hoãn.',
            style: sub,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(56, 0, Gap.page, Gap.xs),
          child: Wrap(
            spacing: Gap.sm,
            runSpacing: Gap.xs,
            children: [
              for (final (v, label) in const [(0, 'Tắt'), (5, '5 phút'), (10, '10 phút'), (15, '15 phút')])
                ChoiceChip(
                  label: Text(label),
                  selected: state.nagEvery == v,
                  onSelected: (_) => state.setNag(every: v),
                ),
            ],
          ),
        ),
        if (state.nagEvery > 0) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, Gap.page, 0),
            child: Wrap(
              spacing: Gap.xs,
              runSpacing: Gap.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: Gap.xs),
                  child: Text('Tối đa', style: context.text.bodyMedium),
                ),
                for (final n in const [2, 3, 5])
                  ChoiceChip(
                    label: Text('$n lần'),
                    selected: state.nagCount == n,
                    onSelected: (_) => state.setNag(count: n),
                  ),
              ],
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.fromLTRB(56, 0, Gap.md, 0),
            title: const Text('Chỉ việc ưu tiên cao'),
            value: state.nagHighOnly,
            onChanged: (v) => state.setNag(highOnly: v),
          ),
        ],
        const Divider(indent: 56),
        SwitchListTile(
          secondary: const Icon(Icons.bedtime_rounded),
          title: const Text('Giờ yên tĩnh'),
          subtitle: Text(
            q.on
                ? 'Từ ${_hm(q.from)} đến ${_hm(q.to)}: lời nhắc thường được dời tới ${_hm(q.to)} và gom chung. '
                      'Báo thức và việc ưu tiên cao vẫn báo đúng giờ.'
                : 'Đang tắt',
            style: sub,
          ),
          value: q.on,
          onChanged: (v) => state.setQuietHours(on: v),
        ),
        if (q.on)
          Padding(
            padding: const EdgeInsets.fromLTRB(56, 0, Gap.page, Gap.sm),
            child: Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.xs,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.nightlight_round, size: 18),
                  label: Text('Từ ${_hm(q.from)}'),
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: q.from ~/ 60, minute: q.from % 60),
                    );
                    if (t != null) await state.setQuietHours(from: t.hour * 60 + t.minute);
                  },
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.wb_sunny_rounded, size: 18),
                  label: Text('Đến ${_hm(q.to)}'),
                  onPressed: () async {
                    final t = await showTimePicker(
                      context: context,
                      initialTime: TimeOfDay(hour: q.to ~/ 60, minute: q.to % 60),
                    );
                    if (t != null) await state.setQuietHours(to: t.hour * 60 + t.minute);
                  },
                ),
              ],
            ),
          ),
        const Divider(indent: 56),
        SwitchListTile(
          secondary: const Icon(Icons.timelapse_rounded),
          title: const Text('Thông báo "đang diễn ra"'),
          subtitle: Text('Khi một khung giờ bắt đầu hoặc đang tập trung: một thông báo im lặng đếm ngược, có nút Xong.', style: sub),
          value: state.ongoingEnabled,
          onChanged: state.setOngoing,
        ),
      ],
    );
  }
}
