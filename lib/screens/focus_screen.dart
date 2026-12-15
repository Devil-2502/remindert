import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/planner_models.dart';
import '../data/planner_extra.dart';
import '../data/platform_bridge.dart';
import '../data/companion_models.dart';
import '../ui/cat.dart';
import '../ui/companion.dart';
import 'companion_corner.dart' show SeedIcon;
import '../ui/plant.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'garden_screen.dart';
import 'format.dart';
import 'task_actions.dart';

/// Mở màn Tập trung; [taskId] gắn phiên mới với một việc.
Future<void> openFocus(BuildContext context, {int? taskId}) {
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => FocusScreen(taskId: taskId)));
}

String clock(int sec) {
  final s = sec < 0 ? 0 : sec;
  return '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Hẹn giờ tập trung / nghỉ. Thời gian luôn tính lại từ mốc đã lưu, nên khoá
/// máy, chuyển app hay tắt app rồi mở lại vẫn đúng.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key, this.taskId});
  final int? taskId;

  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  Timer? _ticker;
  late int? _taskId = widget.taskId;
  FocusSession? _last;
  bool _finishing = false;
  bool _visible = true; // Màn đang hiện (không bị màn khác che).

  @override
  void initState() {
    super.initState();
    final f = context.read<AppState>().focus;
    if (f != null && widget.taskId == null) _taskId = f.taskId;
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (!mounted) return;
    final state = context.read<AppState>();
    final f = state.focus;
    if (f != null && f.running && f.finished(state.now) && !_finishing) {
      _finishing = true;
      final s = await state.finishFocus();
      if (mounted) setState(() => _last = s);
      _finishing = false;
    } else if (_visible) {
      // Màn bị che (đang ở màn khác): không vẽ lại mỗi giây.
      setState(() {});
    }
  }

  Future<void> _start({required bool isBreak}) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _last = null);
    final bool ok;
    try {
      ok = await state.startFocus(taskId: isBreak ? null : _taskId, isBreak: isBreak);
    } on FocusSaveException catch (e) {
      showMessage(messenger, '$e Hãy bấm Thử lại trước khi bắt đầu phiên mới.', error: true);
      return;
    }
    if (!ok) {
      showMessage(messenger, 'Đồng hồ vẫn chạy, nhưng chưa đặt được thông báo hết giờ. Hãy giữ app mở.', error: true);
    }
  }

  Future<void> _endEarly() async {
    final state = context.read<AppState>();
    final f = state.focus;
    if (f == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(f.isBreak ? 'Kết thúc giờ nghỉ?' : 'Kết thúc phiên sớm?'),
        content: Text('Đã chạy ${formatDuration((f.elapsedSec(state.now) / 60).ceil())}. '
            'Thời gian thực tế được ghi vào lịch sử.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Tiếp tục')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Kết thúc')),
        ],
      ),
    );
    if (ok != true) return;
    final s = await state.finishFocus();
    if (mounted) setState(() => _last = s);
  }

  @override
  Widget build(BuildContext context) {
    _visible = TickerMode.valuesOf(context).enabled;
    final state = context.watch<AppState>();
    final f = state.focus;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tập trung'),
        actions: [
          if (f != null)
            IconButton(
              tooltip: 'Chế độ Bàn học StandBy toàn màn hình',
              icon: const Icon(Icons.fullscreen_rounded),
              onPressed: () => openImmersiveFocus(context),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
          children: [
            if (state.permission.notifications == false)
              const Padding(
                padding: EdgeInsets.only(bottom: Gap.md),
                child: InfoBanner(
                  tone: Tone.warning,
                  icon: Icons.notifications_off_rounded,
                  text: 'Thông báo đang tắt: app chỉ báo hết giờ khi bạn đang mở màn này.',
                ),
              ),
            if (state.focusError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: Gap.md),
                child: InfoBanner(
                  tone: Tone.error,
                  icon: Icons.error_outline_rounded,
                  text: '${state.focusError} Phiên vẫn được giữ trên máy.',
                  action: TextButton(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final ok = await state.retryFocusSave();
                      showMessage(messenger, ok ? 'Đã lưu phiên tập trung.' : 'Vẫn chưa lưu được. Thử lại sau nhé.', error: !ok);
                    },
                    child: const Text('Thử lại'),
                  ),
                ),
              ),
            if (f != null) _running(state, f) else if (_last != null) _summary(state, _last!) else _setup(state),
            // Trong lúc chạy: ít thông tin, không hiện lịch sử.
            if (f == null) ...[
              const SizedBox(height: Gap.xl),
              _history(state),
            ],
          ],
        ),
      ),
    );
  }

  Widget _running(AppState state, FocusTimer f) {
    final now = state.now;
    final remain = f.remainingSec(now);
    final progress = f.plannedSec == 0 ? 0.0 : f.elapsedSec(now) / f.plannedSec;
    final task = f.taskId == null ? null : state.taskById(f.taskId!);
    final colors = context.colors;
    final tone = f.isBreak ? context.status.done : colors.primary;
    return Column(children: [
      Text(f.isBreak ? 'Đang nghỉ' : 'Đang tập trung', style: context.text.titleMedium?.copyWith(color: tone)),
      if (task != null) ...[
        const SizedBox(height: Gap.xs),
        Text(task.title, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodyLarge),
      ],
      const SizedBox(height: Gap.xl),
      Semantics(
        label: 'Còn ${(remain / 60).ceil()} phút${f.running ? '' : ', đang tạm dừng'}',
        excludeSemantics: true,
        child: Container(
          width: 268,
          height: 268,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                tone.withValues(alpha: context.isDark ? .16 : .11),
                tone.withValues(alpha: 0),
              ],
            ),
          ),
          alignment: Alignment.center,
          child: SizedBox.square(
            dimension: 244,
            child: Stack(alignment: Alignment.center, children: [
              // Giữ CircularProgressIndicator chuẩn kích thước cho ngữ nghĩa & kiểm thử.
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  strokeWidth: 12,
                  color: Colors.transparent,
                  backgroundColor: Colors.transparent,
                ),
              ),
              Positioned.fill(
                child: CustomPaint(
                  painter: _FocusRingPainter(
                    progress: progress.clamp(0.0, 1.0),
                    color: tone,
                    accent: f.isBreak ? context.brand.mint : Color.lerp(tone, context.brand.mint, .45)!,
                    track: tone.withValues(alpha: context.isDark ? .18 : .13),
                  ),
                ),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                FittedBox(
                  child: Text(
                    clock(remain),
                    style: context.text.displayLarge?.copyWith(
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                Text(f.running ? 'còn lại' : 'đang tạm dừng', style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
              ]),
            ]),
          ),
        ),
      ),
      const SizedBox(height: Gap.md),
      _growing(state, f),
      const SizedBox(height: Gap.md),
      _ambientBar(state),
      const SizedBox(height: Gap.lg),
      Wrap(alignment: WrapAlignment.center, spacing: Gap.sm, runSpacing: Gap.sm, children: [
        f.running
            ? FilledButton.tonalIcon(onPressed: state.pauseFocus, icon: const Icon(Icons.pause_rounded), label: const Text('Tạm dừng'))
            : FilledButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  if (!await state.resumeFocus()) {
                    showMessage(messenger, 'Chưa đặt được thông báo hết giờ. Hãy giữ app mở.', error: true);
                  }
                },
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Tiếp tục')),
        OutlinedButton.icon(onPressed: _endEarly, icon: const Icon(Icons.stop_rounded), label: const Text('Kết thúc sớm')),
        IconButton.filledTonal(
          tooltip: 'Chế độ Bàn học StandBy',
          onPressed: () => openImmersiveFocus(context),
          icon: const Icon(Icons.fullscreen_rounded),
        ),
      ]),
      const SizedBox(height: Gap.md),
      Text(
        f.running && f.endsAt() != null ? 'Hết giờ lúc ${formatTime(f.endsAt()!)}' : 'Tạm dừng thì thời gian không trôi.',
        style: context.text.bodySmall?.copyWith(color: context.status.subtle),
      ),
    ]);
  }

  /// Góc học tập/đồng hành dưới đồng hồ: thú đọc sách, cây đang lớn hoặc Bạn Mầm.
  Widget _growing(AppState state, FocusTimer f) {
    final pet = state.pet;
    final colors = context.colors;
    final dark = context.isDark;
    final ambientLabel = switch (state.focusAmbient) {
      'rain' => 'Mưa nhẹ',
      'bamboo' => 'Gió rừng trúc',
      'brown' => 'Sóng nâu',
      'cafe' => 'Quán ấm',
      _ => null,
    };
    Widget wrapDesk(Widget child) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: Gap.lg, vertical: Gap.md),
          decoration: BoxDecoration(
            color: dark ? colors.surfaceContainerLow : colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(Radii.xl),
            border: Border.all(
              color: (ambientLabel != null && f.running ? colors.primary : colors.outlineVariant)
                  .withValues(alpha: ambientLabel != null && f.running ? .40 : (dark ? .35 : .52)),
            ),
            boxShadow: dark
                ? null
                : [BoxShadow(color: colors.shadow.withValues(alpha: .05), blurRadius: 14, offset: const Offset(0, 5))],
          ),
          child: Column(
            children: [
              child,
              if (ambientLabel != null && f.running) ...[
                const SizedBox(height: Gap.xs),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: dark ? .55 : .75),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.graphic_eq_rounded, size: 13, color: colors.primary),
                    const SizedBox(width: 4),
                    Text(
                      'Đang phát · $ambientLabel',
                      style: context.text.labelSmall?.copyWith(color: colors.primary, fontWeight: FontWeight.w700),
                    ),
                  ]),
                ),
              ],
            ],
          ),
        );
    if (state.petIsMain && state.charOnFocus && companionOn(context) && pet != null) {
      return wrapDesk(Column(children: [
        CatView(pet: pet, mood: f.isBreak ? CatMood.sleep : CatMood.focus, size: 96, animate: f.running),
        const SizedBox(height: Gap.xs),
        Text(
          f.isBreak ? '${pet.name} đang chợp mắt cùng bạn' : '${pet.name} đang đọc sách cạnh bạn',
          textAlign: TextAlign.center,
          style: context.text.bodyMedium?.copyWith(color: context.status.subtle, fontWeight: FontWeight.w500),
        ),
      ]));
    }
    if (!f.isBreak && state.showGarden) {
      final plant = state.currentPlant;
      final grown = (plant?.grownMin ?? 0) + f.elapsedSec(state.now) ~/ 60;
      final goal = plant?.goalMin ?? plantGoalMinutes;
      return wrapDesk(Column(children: [
        Plant(kind: plant?.kind ?? state.gardenKind, growth: grown / goal, size: 96),
        const SizedBox(height: Gap.xs),
        Text('${plantKind(plant?.kind ?? state.gardenKind).name} · ${plantStageNames[plantStage(grown, goal)]}',
            style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
      ]));
    }
    if (!companionOn(context) || !state.charOnFocus) return const SizedBox.shrink();
    return wrapDesk(Column(children: [
      Mam(mood: f.isBreak ? Mood.sleepy : Mood.focus, size: 80),
      const SizedBox(height: Gap.xs),
      Text(f.isBreak ? 'Mầm đang nghỉ ngơi cùng bạn' : 'Mầm đang tập trung cùng bạn',
          textAlign: TextAlign.center, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
    ]));
  }

  Widget _summary(AppState state, FocusSession s) {
    final task = s.taskId == null ? null : state.taskById(s.taskId!);
    final minutes = (s.actualSec / 60).round();
    final plant = state.grownPlants.isNotEmpty && state.currentPlant == null ? state.grownPlants.last : state.currentPlant;
    final pet = state.petIsMain ? state.pet : null;
    return Column(children: [
      if (companionOn(context) && pet != null)
        CatView(pet: pet, mood: s.isBreak ? CatMood.happy : CatMood.celebrate, size: 112)
      else if (companionOn(context))
        Mam(mood: s.isBreak ? Mood.happy : Mood.cheer, size: 104)
      else
        Spot(icon: s.isBreak ? Icons.local_cafe_rounded : Icons.emoji_events_rounded, tone: Spot.mint),
      const SizedBox(height: Gap.md),
      Text(
        s.isBreak
            ? 'Hết giờ nghỉ'
            : (s.completed ? 'Xong một phiên tập trung!' : 'Đã kết thúc phiên'),
        style: context.text.titleLarge,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: Gap.xs),
      Text('Thời gian thực tế: ${formatDuration(minutes)}', style: context.text.bodyMedium),
      if (state.cornerVisible && state.companionChosen && state.companionMode != 'later') ...[
        const SizedBox(height: Gap.xs),
        _rewardLine(state, s),
      ],
      if (companionOn(context) && minutes > 0) ...[
        const SizedBox(height: Gap.xs),
        Text(s.isBreak ? MamSays.breakDone : MamSays.focusDone(minutes),
            textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
      ],
      if (!s.isBreak && state.showGarden && plant != null) ...[
        const SizedBox(height: Gap.md),
        Semantics(
          button: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.lg),
            onTap: () => openGarden(context),
            child: Padding(
              padding: const EdgeInsets.all(Gap.sm),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Plant(kind: plant.kind, growth: plant.progress, size: 56),
                const SizedBox(width: Gap.sm),
                Flexible(
                  child: Text(
                    plant.grown
                        ? '${plantKind(plant.kind).name} đã ra hoa! Xem khu vườn'
                        : '${plantKind(plant.kind).name}: ${plant.grownMin}/${plant.goalMin} phút · Xem khu vườn',
                    style: context.text.bodyMedium,
                  ),
                ),
              ]),
            ),
          ),
        ),
      ],
      const SizedBox(height: Gap.lg),
      Wrap(alignment: WrapAlignment.center, spacing: Gap.sm, runSpacing: Gap.sm, children: [
        if (!s.isBreak)
          FilledButton.icon(
              onPressed: () => _start(isBreak: true),
              icon: const Icon(Icons.local_cafe_rounded),
              label: Text('Nghỉ ${state.focusBreakMin} phút')),
        FilledButton.tonalIcon(
            onPressed: () => _start(isBreak: false), icon: const Icon(Icons.play_arrow_rounded), label: const Text('Phiên mới')),
        // Không tự đánh dấu xong: người dùng tự quyết.
        if (task != null && !task.done)
          OutlinedButton.icon(
              onPressed: () => TaskActions(context).complete(task),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Đánh dấu việc xong')),
      ]),
    ]);
  }

  /// Phần thưởng của phiên (theo phút thực tế), giải thích nhẹ khi không có.
  Widget _rewardLine(AppState state, FocusSession s) {
    final g = identical(state.lastFinishedFocus, s) ? state.lastFocusReward : null;
    final String text;
    if (s.isBreak) {
      text = 'Giờ nghỉ không tính Hạt nắng. Nghỉ ngơi cũng quan trọng mà.';
    } else if (g != null && g.seeds > 0) {
      final pet = state.showPet ? state.pet : null;
      text = '+${g.seeds} Hạt nắng${pet != null && g.growth > 0 ? ' · ${pet.name} +${g.growth} điểm phát triển' : ''}';
    } else if (g != null && g.capped) {
      text = 'Hôm nay đã đủ Hạt nắng từ tập trung. Thời gian vẫn được ghi lại.';
    } else if (s.actualSec < RewardRules.focusMinutesPerSeed * 60) {
      text = 'Từ ${RewardRules.focusMinutesPerSeed} phút tập trung trở lên sẽ có Hạt nắng.';
    } else {
      return const SizedBox.shrink();
    }
    return Row(mainAxisSize: MainAxisSize.min, children: [
      const SeedIcon(size: 18),
      const SizedBox(width: Gap.xs),
      Flexible(child: Text(text, textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.status.subtle))),
    ]);
  }

  Widget _ambientBar(AppState state) {
    const sounds = [
      ('off', Icons.volume_off_rounded, 'Tắt'),
      ('rain', Icons.water_drop_rounded, 'Mưa nhẹ'),
      ('bamboo', Icons.air_rounded, 'Rừng trúc'),
      ('brown', Icons.waves_rounded, 'Sóng nâu'),
      ('cafe', Icons.local_cafe_rounded, 'Quán ấm'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.xs),
          child: Row(children: [
            Icon(Icons.headphones_rounded, size: 16, color: context.status.subtle),
            const SizedBox(width: 6),
            Flexible(child: Text('Âm thanh nền (offline)', style: context.text.labelMedium?.copyWith(color: context.status.subtle))),
          ]),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (i, item) in sounds.indexed) ...[
                if (i > 0) const SizedBox(width: Gap.xs),
                ChoiceChip(
                  avatar: Icon(item.$2, size: 16),
                  label: Text(item.$3),
                  selected: state.focusAmbient == item.$1,
                  onSelected: (_) => state.setFocusAmbient(item.$1),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _setup(AppState state) {
    final open = state.open;
    final selected = _taskId == null ? null : state.taskById(_taskId!);
    final pet = state.petIsMain ? state.pet : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
          child: companionOn(context)
              ? (pet != null
                  ? Container(
                      width: 140,
                      height: 140,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            context.colors.primary.withValues(alpha: context.isDark ? .24 : .16),
                            context.colors.primary.withValues(alpha: 0),
                          ],
                        ),
                      ),
                      child: CatView(pet: pet, mood: CatMood.focus, size: 116),
                    )
                  : const Mam(mood: Mood.focus, size: 104))
              : const Spot(icon: Icons.timer_rounded)),
      const SizedBox(height: Gap.md),
      Text('Tập trung vào một việc', textAlign: TextAlign.center, style: context.text.titleLarge),
      const SizedBox(height: Gap.xs),
      Text(
          '${companionOn(context) ? '${MamSays.focusStart} ' : ''}Làm liền một khoảng, rồi nghỉ ngắn. '
          'App báo khi hết giờ và không tự đánh dấu việc là xong.',
          textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
      const SizedBox(height: Gap.lg),
      Material(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.md),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.task_alt_rounded),
            title: const Text('Việc'),
            subtitle: Text(selected?.title ?? 'Không gắn việc', maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final id = await _pickTask(open);
              if (id != null) setState(() => _taskId = id == -1 ? null : id);
            },
          ),
          const Divider(indent: 56),
          _Stepper(
            icon: Icons.timer_rounded,
            label: 'Tập trung',
            value: state.focusWorkMin,
            step: 5,
            min: 5,
            max: 180,
            onChanged: (v) => state.setFocusDurations(work: v),
          ),
          const Divider(indent: 56),
          _Stepper(
            icon: Icons.local_cafe_rounded,
            label: 'Nghỉ',
            value: state.focusBreakMin,
            step: 1,
            min: 1,
            max: 60,
            onChanged: (v) => state.setFocusDurations(rest: v),
          ),
          const Divider(indent: 56),
          SwitchListTile(
            secondary: const Icon(Icons.volume_up_rounded),
            title: const Text('Âm thanh khi hết giờ'),
            value: state.focusSound,
            onChanged: state.setFocusSound,
          ),
        ]),
      ),
      const SizedBox(height: Gap.md),
      _ambientBar(state),
      const SizedBox(height: Gap.lg),
      FilledButton.icon(
        onPressed: () => _start(isBreak: false),
        icon: const Icon(Icons.play_arrow_rounded),
        label: Text('Bắt đầu ${state.focusWorkMin} phút'),
      ),
      const SizedBox(height: Gap.sm),
      OutlinedButton.icon(
        onPressed: () => _start(isBreak: true),
        icon: const Icon(Icons.local_cafe_rounded),
        label: Text('Nghỉ ${state.focusBreakMin} phút'),
      ),
    ]);
  }

  Future<int?> _pickTask(List<Task> open) => showModalBottomSheet<int>(
        context: context,
        sheetAnimationStyle: context.sheetMotion,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (ctx) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.6,
          builder: (ctx, scroll) => ListView(controller: scroll, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.sm),
              child: Text('Chọn việc', style: Theme.of(ctx).textTheme.titleLarge),
            ),
            ListTile(leading: const Icon(Icons.block_rounded), title: const Text('Không gắn việc'), onTap: () => Navigator.pop(ctx, -1)),
            for (final t in open)
              ListTile(
                leading: const Icon(Icons.radio_button_unchecked_rounded),
                title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: t.dueAt == null ? null : Text(formatDue(t.dueAt)),
                onTap: () => Navigator.pop(ctx, t.id),
              ),
          ]),
        ),
      );

  Widget _history(AppState state) {
    final now = state.now;
    final today = state.focusMinutesOn(now);
    var week = 0;
    for (var i = 0; i < 7; i++) {
      week += state.focusMinutesOn(DateTime(now.year, now.month, now.day - i));
    }
    final recent = state.focusSessions.where((s) => !s.isBreak).take(5).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionHeader('Lịch sử', icon: Icons.history_rounded),
      Text('Hôm nay ${formatDuration(today)} · 7 ngày qua ${formatDuration(week)}', style: context.text.bodyMedium),
      if (recent.isEmpty)
        Padding(
          padding: const EdgeInsets.only(top: Gap.sm),
          child: Text('Chưa có phiên nào.', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
        ),
      for (final s in recent)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(s.completed ? Icons.check_circle_outline_rounded : Icons.timelapse_rounded,
              color: s.completed ? context.status.done : context.status.subtle),
          title: Text(s.taskId == null ? 'Không gắn việc' : (state.taskById(s.taskId!)?.title ?? 'Việc đã xoá'),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text('${formatDue(s.startedAt, now: now)} · ${formatDuration((s.actualSec / 60).round())}'
              '${s.completed ? '' : ' (kết thúc sớm)'}'),
        ),
    ]);
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.icon,
    required this.label,
    required this.value,
    required this.step,
    required this.min,
    required this.max,
    required this.onChanged,
  });
  final IconData icon;
  final String label;
  final int value, step, min, max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: Gap.lg, right: Gap.xs),
      child: Row(children: [
        Icon(icon, color: context.colors.onSurfaceVariant),
        const SizedBox(width: Gap.lg),
        Expanded(child: Text('$label: $value phút', style: context.text.bodyLarge)),
        IconButton(
          tooltip: 'Giảm thời gian $label',
          onPressed: value <= min ? null : () => onChanged((value - step).clamp(min, max)),
          icon: const Icon(Icons.remove_rounded),
        ),
        IconButton(
          tooltip: 'Tăng thời gian $label',
          onPressed: value >= max ? null : () => onChanged((value + step).clamp(min, max)),
          icon: const Icon(Icons.add_rounded),
        ),
      ]),
    );
  }
}

/// Thanh phiên tập trung nhỏ, hiện ở cuối các màn chính khi đang có phiên.
/// Bấm để mở màn Tập trung; nút bên phải tạm dừng / tiếp tục.
class FocusBanner extends StatefulWidget {
  const FocusBanner({super.key});

  @override
  State<FocusBanner> createState() => _FocusBannerState();
}

class _FocusBannerState extends State<FocusBanner> {
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && context.read<AppState>().focus?.running == true) setState(() {});
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final f = state.focus;
    if (f == null && state.focusError == null) return const SizedBox.shrink();
    final colors = context.colors;
    final task = f?.taskId == null ? null : state.taskById(f!.taskId!);
    final String title;
    final String sub;
    if (state.focusError != null) {
      title = 'Chưa lưu được phiên tập trung';
      sub = 'Chạm để thử lại';
    } else {
      title = f!.isBreak ? 'Đang nghỉ' : (task?.title ?? 'Đang tập trung');
      sub = f.finished(state.now)
          ? 'Đã hết giờ'
          : (f.running ? 'Còn ${clock(f.remainingSec(state.now))}' : 'Đang tạm dừng · ${clock(f.remainingSec(state.now))}');
    }
    return Material(
      color: state.focusError != null ? colors.errorContainer : colors.secondaryContainer,
      child: InkWell(
        onTap: () => openFocus(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.lg, Gap.xs, Gap.xs, Gap.xs),
          child: Row(children: [
            Icon(state.focusError != null
                ? Icons.error_outline_rounded
                : (f!.isBreak ? Icons.local_cafe_rounded : Icons.timer_rounded)),
            const SizedBox(width: Gap.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                Text(sub, style: context.text.bodySmall),
              ]),
            ),
            if (f != null && state.focusError == null && !f.finished(state.now))
              IconButton(
                tooltip: f.running ? 'Tạm dừng' : 'Tiếp tục',
                onPressed: f.running ? state.pauseFocus : state.resumeFocus,
                icon: Icon(f.running ? Icons.pause_rounded : Icons.play_arrow_rounded),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Vòng tiến độ tập trung chuyển sắc SweepGradient + chấm sáng đầu cung.
class _FocusRingPainter extends CustomPainter {
  const _FocusRingPainter({
    required this.progress,
    required this.color,
    required this.accent,
    required this.track,
  });
  final double progress;
  final Color color;
  final Color accent;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const strokeW = 12.0;
    final r = (size.shortestSide - strokeW) / 2;
    final rect = Rect.fromCircle(center: c, radius: r);

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW,
    );

    if (progress <= 0.001) return;
    final sweep = (progress.clamp(0.0, 1.0)) * 2 * math.pi;
    final grad = SweepGradient(
      startAngle: -math.pi / 2,
      endAngle: 1.5 * math.pi,
      colors: [color, accent, color],
      stops: const [0.0, 0.55, 1.0],
      transform: const GradientRotation(-math.pi / 2),
    );
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..shader = grad.createShader(rect)
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeW
        ..strokeCap = StrokeCap.round,
    );

    // Chấm sáng nhỏ ở đầu cung tiến độ.
    final tipAngle = -math.pi / 2 + sweep;
    final tip = c + Offset(math.cos(tipAngle), math.sin(tipAngle)) * r;
    canvas.drawCircle(tip, strokeW * .34, Paint()..color = Colors.white.withValues(alpha: .9));
  }

  @override
  bool shouldRepaint(_FocusRingPainter old) =>
      old.progress != progress || old.color != color || old.accent != accent || old.track != track;
}

/// Mở chế độ Bàn học StandBy toàn màn hình (đồng hồ lớn + thú 3D + giữ sáng màn hình).
Future<void> openImmersiveFocus(BuildContext context) {
  return Navigator.of(context).push(
    PageRouteBuilder<void>(
      pageBuilder: (_, _, _) => const ImmersiveFocusScreen(),
      transitionsBuilder: (_, anim, _, child) => FadeTransition(opacity: anim, child: child),
    ),
  );
}

class ImmersiveFocusScreen extends StatefulWidget {
  const ImmersiveFocusScreen({super.key});

  @override
  State<ImmersiveFocusScreen> createState() => _ImmersiveFocusScreenState();
}

class _ImmersiveFocusScreenState extends State<ImmersiveFocusScreen> {
  Timer? _ticker;
  bool _keepOn = true;

  static const _sounds = [
    ('off', Icons.volume_off_rounded, 'Tắt'),
    ('rain', Icons.water_drop_rounded, 'Mưa nhẹ'),
    ('bamboo', Icons.air_rounded, 'Rừng trúc'),
    ('brown', Icons.waves_rounded, 'Sóng nâu'),
    ('cafe', Icons.local_cafe_rounded, 'Quán ấm'),
  ];

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    PlatformBridge.instance.setKeepScreenOn(true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    PlatformBridge.instance.setKeepScreenOn(false);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _toggleKeepOn() {
    setState(() => _keepOn = !_keepOn);
    PlatformBridge.instance.setKeepScreenOn(_keepOn);
  }

  void _cycleAmbient(AppState state) {
    final idx = _sounds.indexWhere((s) => s.$1 == state.focusAmbient);
    final next = _sounds[(idx + 1) % _sounds.length];
    state.setFocusAmbient(next.$1);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final f = state.focus;
    if (f == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).maybePop();
      });
      return const ColoredBox(color: Color(0xFF0C0E18));
    }
    final now = state.now;
    final remain = f.remainingSec(now);
    final progress = (f.plannedSec == 0 ? 0.0 : f.elapsedSec(now) / f.plannedSec).clamp(0.0, 1.0);
    final task = f.taskId == null ? null : state.taskById(f.taskId!);
    final pet = state.petIsMain ? state.pet : null;
    final accent = f.isBreak ? const Color(0xFF6FD3B0) : const Color(0xFFB4A4FF);
    final soundSpec = _sounds.firstWhere((s) => s.$1 == state.focusAmbient, orElse: () => _sounds.first);

    return Scaffold(
      backgroundColor: const Color(0xFF0B0D16),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            final landscape = box.maxWidth > box.maxHeight;
            final clockBlock = Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: landscape ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(color: accent.withValues(alpha: .35)),
                  ),
                  child: Text(
                    f.isBreak ? 'ĐANG NGHỈ NGẮN' : 'BÀN HỌC STANDBY',
                    style: context.text.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                const SizedBox(height: Gap.md),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    clock(remain),
                    style: TextStyle(
                      fontSize: landscape ? 104 : 78,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      shadows: [Shadow(color: accent.withValues(alpha: .35), blurRadius: 24)],
                    ),
                  ),
                ),
                const SizedBox(height: Gap.sm),
                SizedBox(
                  width: landscape ? 280 : 220,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      color: accent,
                      backgroundColor: Colors.white.withValues(alpha: .12),
                    ),
                  ),
                ),
                if (task != null) ...[
                  const SizedBox(height: Gap.md),
                  Text(
                    task.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: landscape ? TextAlign.start : TextAlign.center,
                    style: context.text.titleMedium?.copyWith(color: Colors.white.withValues(alpha: .86)),
                  ),
                ],
              ],
            );

            final companionBlock = pet != null && companionOn(context)
                ? Container(
                    width: landscape ? 210 : 185,
                    height: landscape ? 210 : 185,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [accent.withValues(alpha: .22), accent.withValues(alpha: 0)],
                      ),
                    ),
                    child: CatView(
                      pet: pet,
                      mood: f.isBreak ? CatMood.sleep : CatMood.focus,
                      size: landscape ? 185 : 162,
                      animate: f.running,
                    ),
                  )
                : const SizedBox.shrink();

            final controls = Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: Colors.white.withValues(alpha: .14)),
              ),
              child: Wrap(
                alignment: WrapAlignment.center,
                spacing: 4,
                runSpacing: 4,
                children: [
                  IconButton(
                    tooltip: f.running ? 'Tạm dừng' : 'Tiếp tục',
                    icon: Icon(f.running ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white),
                    onPressed: f.running ? state.pauseFocus : state.resumeFocus,
                  ),
                  TextButton.icon(
                    onPressed: () => _cycleAmbient(state),
                    icon: Icon(soundSpec.$2, size: 18, color: state.focusAmbient == 'off' ? Colors.white60 : accent),
                    label: Text(
                      soundSpec.$3,
                      style: TextStyle(color: state.focusAmbient == 'off' ? Colors.white70 : Colors.white),
                    ),
                  ),
                  IconButton(
                    tooltip: _keepOn ? 'Đang giữ sáng màn hình' : 'Tự tắt màn hình theo máy',
                    icon: Icon(_keepOn ? Icons.light_mode_rounded : Icons.bedtime_outlined, color: _keepOn ? const Color(0xFFFFD56B) : Colors.white60),
                    onPressed: _toggleKeepOn,
                  ),
                  IconButton(
                    tooltip: 'Thoát toàn màn hình',
                    icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white70),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            );

            return Padding(
              padding: const EdgeInsets.all(Gap.xl),
              child: Column(
                children: [
                  Expanded(
                    child: Center(
                      child: landscape
                          ? Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                if (pet != null && companionOn(context)) ...[
                                  companionBlock,
                                  const SizedBox(width: 40),
                                ],
                                Flexible(child: clockBlock),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (pet != null && companionOn(context)) ...[
                                  companionBlock,
                                  const SizedBox(height: Gap.lg),
                                ],
                                clockBlock,
                              ],
                            ),
                    ),
                  ),
                  controls,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
