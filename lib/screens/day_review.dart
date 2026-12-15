import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../ui/cat.dart';
import '../ui/companion.dart';
import 'companion_corner.dart' show SeedIcon;
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';
import 'pickers.dart';

Future<void> openDayReview(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DayReviewScreen()));

/// Tổng kết ngày và chuẩn bị ngày mai: người dùng tự mở, không có thông báo
/// tự bật. Việc còn lại chỉ được dời khi người dùng chọn và bấm xác nhận.
class DayReviewScreen extends StatefulWidget {
  const DayReviewScreen({super.key});
  @override
  State<DayReviewScreen> createState() => _DayReviewScreenState();
}

class _DayReviewScreenState extends State<DayReviewScreen> {
  late final AppState _state = context.read<AppState>();
  late final DateTime _day = _state.now;
  late final _note = TextEditingController(text: _state.reviewOf(_day)?.note ?? '');
  final Set<int> _move = {};
  late final Set<int> _top = {
    for (final t in _state.topTasksOn(DateTime(_day.year, _day.month, _day.day + 1))) t.id!,
  };
  bool _saving = false;
  bool _saved = false;
  Timer? _draftTimer;

  @override
  void initState() {
    super.initState();
    _restoreDraft();
    _note.addListener(_queueDraft);
  }

  /// Khôi phục nháp (nếu có) của đúng ngày hôm nay.
  Future<void> _restoreDraft() async {
    final d = await _state.reviewDraft(_day);
    if (d == null || !mounted) return;
    List<int> ids(Object? v) => v is List ? v.whereType<int>().toList() : const [];
    final open = {for (final t in _state.tasks) if (!t.done) t.id};
    setState(() {
      final note = d['note'];
      if (note is String && note.isNotEmpty && _note.text.isEmpty) _note.text = note;
      _top
        ..clear()
        ..addAll(ids(d['top']).where(open.contains).take(3));
      _move
        ..clear()
        ..addAll(ids(d['move']).where(open.contains));
    });
  }

  void _queueDraft() {
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 600), _writeDraft);
  }

  void _writeDraft() {
    if (_saved) return;
    _state.saveReviewDraft(_day, note: _note.text, top: _top.toList(), move: _move.toList());
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _writeDraft(); // Thoát giữa chừng: giữ nháp.
    _note.dispose();
    super.dispose();
  }

  DateTime get _tomorrow => DateTime(_day.year, _day.month, _day.day + 1);

  final Set<int> _kept = {};

  Future<void> _handle(Task t, String v) async {
    final messenger = ScaffoldMessenger.of(context);
    switch (v) {
      case 'keep':
        setState(() => _kept.add(t.id!));
      case 'tomorrow':
        _move
          ..clear()
          ..add(t.id!);
        await _moveSelected(_tomorrow);
      case 'pick':
        final base = t.startAt ?? t.dueAt ?? _tomorrow.add(const Duration(hours: 9));
        final d = await pickDateTime(context, initial: DateTime(_tomorrow.year, _tomorrow.month, _tomorrow.day, base.hour, base.minute));
        if (d == null || !mounted) return;
        try {
          final r = await _state.postpone(t, t.isBlock ? d.add(Duration(minutes: t.durationMin)) : d);
          if (r == null) return;
          final msg = describeSchedule(r, _state.permission, prefix: 'Đã dời "${t.title}" sang ${formatDue(d)}.');
          showMessage(messenger, msg.text, error: msg.error);
        } catch (e) {
          showMessage(messenger, friendlyError('dời việc', e), error: true);
        }
      case 'skip':
        try {
          final o = await _state.complete(t, skip: true);
          if (o == null) return;
          showMessage(messenger, 'Đã bỏ "${t.title}" lần này. Không sao cả.',
              action: SnackBarAction(label: 'Hoàn tác', onPressed: () => _state.reopen(t)));
        } catch (e) {
          showMessage(messenger, friendlyError('bỏ việc', e), error: true);
        }
    }
  }

  Future<void> _moveSelected(DateTime day) async {
    final messenger = ScaffoldMessenger.of(context);
    final r = await _state.moveTasksToDay(_move, day);
    setState(() => _move.clear());
    final parts = ['Đã chuyển ${r.changed} việc sang ${formatLongDate(day).toLowerCase()}.'];
    if (r.failed > 0) parts.add('${r.failed} việc chưa chuyển được.');
    if (r.reminderFailed > 0) parts.add('${r.reminderFailed} việc chưa đặt được lời nhắc.');
    showMessage(messenger, parts.join(' '), error: r.failed + r.reminderFailed > 0);
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await _state.saveReview(_day, note: _note.text, topIds: _top.toList());
      _saved = true;
      _draftTimer?.cancel();
      await _state.clearReviewDraft();
      nav.pop();
      showMessage(messenger, _top.isEmpty ? 'Đã lưu tổng kết ngày.' : 'Đã lưu. ${_top.length} việc quan trọng sẽ hiện ở Hôm nay ngày mai.');
    } catch (e) {
      setState(() => _saving = false);
      showMessage(messenger, friendlyError('lưu tổng kết', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final done = state.doneOn(_day);
    final left = state.leftOn(_day);
    final candidates = {
      ...left,
      ...state.tasksOn(_tomorrow).where((t) => !t.done),
      ...state.unscheduled,
      ...state.weekImportant(_day).where((t) => !t.done),
    }.toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Tổng kết ngày')),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
          children: [
            CompanionSays(text: MamSays.review(done.length), mood: done.isEmpty ? Mood.happy : Mood.cheer, keepTextWhenHidden: true),
            const SizedBox(height: Gap.sm),
            _DaySummary(done: done.length, focusMin: state.focusMinutesOn(_day)),
            SectionHeader('1. Đã hoàn thành', count: done.length, icon: Icons.check_circle_rounded, color: context.status.done),
            if (done.isEmpty)
              Text('Chưa có việc nào xong hôm nay. Không sao cả.', style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            for (final t in done)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.check_rounded, color: context.status.done),
                title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              ),
            SectionHeader('2. Việc còn lại', count: left.length, icon: Icons.pending_actions_rounded),
            if (left.isEmpty)
              Text('Không còn việc tồn. Ngày mai bắt đầu nhẹ nhàng!', style: context.text.bodyMedium?.copyWith(color: context.status.subtle))
            else ...[
              Text('Mỗi việc chọn một cách: dời sang mai, chọn ngày, bỏ lần này hoặc giữ nguyên. Giờ trong ngày và lời nhắc được giữ.',
                  style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              for (final t in left)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text(_kept.contains(t.id)
                      ? 'Giữ nguyên · ${formatDue(t.startAt ?? t.dueAt, now: state.now)}'
                      : formatDue(t.startAt ?? t.dueAt, now: state.now)),
                  trailing: PopupMenuButton<String>(
                    tooltip: 'Xử lý "${t.title}"',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (v) => _handle(t, v),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'tomorrow', child: Text('Dời sang mai')),
                      PopupMenuItem(value: 'pick', child: Text('Chọn ngày…')),
                      PopupMenuItem(value: 'skip', child: Text('Bỏ lần này')),
                      PopupMenuItem(value: 'keep', child: Text('Giữ nguyên')),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: () {
                    _move
                      ..clear()
                      ..addAll(left.where((t) => !_kept.contains(t.id)).map((t) => t.id!));
                    if (_move.isNotEmpty) _moveSelected(_tomorrow);
                  },
                  icon: const Icon(Icons.east_rounded),
                  label: Text(_kept.isEmpty ? 'Dời tất cả sang mai' : 'Dời các việc còn lại sang mai'),
                ),
              ),
            ],
            SectionHeader('3. Ba việc quan trọng cho ngày mai', count: _top.isEmpty ? null : _top.length, icon: Icons.star_rounded),
            Text('Chọn tối đa 3 việc. Chúng sẽ hiện ở đầu màn Hôm nay ngày mai.',
                style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
            if (candidates.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: Gap.sm),
                child: Text('Chưa có việc nào đang mở.', style: context.text.bodyMedium),
              ),
            for (final t in candidates)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _top.contains(t.id),
                title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(t.dueAt == null ? 'Chưa đặt lịch' : formatDue(t.startAt ?? t.dueAt, now: state.now)),
                onChanged: !_top.contains(t.id) && _top.length >= 3
                    ? null
                    : (v) {
                        setState(() => v == true ? _top.add(t.id!) : _top.remove(t.id));
                        _queueDraft();
                      },
              ),
            const SectionHeader('4. Một dòng cảm nhận (không bắt buộc)', icon: Icons.edit_note_rounded),
            TextField(
              controller: _note,
              maxLength: 140,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(hintText: 'Hôm nay mình thấy…'),
            ),
            const SizedBox(height: Gap.md),
            FilledButton.icon(
              onPressed: _saving ? null : _save,
              icon: const Icon(Icons.nightlight_round),
              label: Text(_saving ? 'Đang lưu…' : 'Lưu tổng kết'),
            ),
            if (state.reviews.where((r) => r.note.isNotEmpty && r.day != dayKeyOf(_day)).isNotEmpty) ...[
              const SectionHeader('Những ngày trước', icon: Icons.history_rounded),
              for (final r in state.reviews.where((r) => r.note.isNotEmpty && r.day != dayKeyOf(_day)).take(7))
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.note),
                  subtitle: Text('${r.day % 100}/${(r.day ~/ 100) % 100} · ${r.doneCount} việc xong'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

int dayKeyOf(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

/// Tóm tắt nhẹ nhàng: việc xong, phút tập trung, thành quả đồng hành.
/// Ngày ít hoạt động vẫn được ghi nhận, không có chữ "thất bại".
class _DaySummary extends StatelessWidget {
  const _DaySummary({required this.done, required this.focusMin});
  final int done;
  final int focusMin;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final c = state.companion;
    final showCorner = state.cornerVisible && state.companionChosen && state.companionMode != 'later';
    final pet = state.showPet ? state.pet : null;
    Widget stat(Widget icon, String value, String label) => Expanded(
          child: Semantics(
            label: '$value $label',
            excludeSemantics: true,
            child: Column(children: [
              SizedBox(height: 28, child: Center(child: icon)),
              Text(value, style: context.text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              Text(label, textAlign: TextAlign.center, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(color: context.colors.surfaceContainerLow, borderRadius: BorderRadius.circular(Radii.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          stat(Icon(Icons.check_circle_rounded, color: context.status.done), '$done', 'việc xong'),
          stat(Icon(Icons.timer_rounded, color: context.colors.primary), '$focusMin', 'phút tập trung'),
          if (showCorner) stat(const SeedIcon(size: 24), '+${c.seedsToday}', 'Hạt nắng'),
        ]),
        if (showCorner && pet != null) ...[
          const SizedBox(height: Gap.sm),
          Row(children: [
            CatView(pet: pet, size: 40, animate: false, mood: c.todayGrowth > 0 ? CatMood.happy : CatMood.idle),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Text(
                c.todayGrowth > 0
                    ? '${pet.name} lớn thêm ${c.todayGrowth} điểm hôm nay.'
                    : '${pet.name} vẫn ở đây chờ bạn, ngày mai mình cùng cố gắng nhé.',
                style: context.text.bodySmall,
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
