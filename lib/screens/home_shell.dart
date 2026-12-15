import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'onboarding.dart';

import '../app_state.dart';
import '../data/database.dart';
import '../data/notifications.dart';
import '../online/sharing.dart' show invitePrefix;
import 'day_review.dart';
import 'share_intake.dart';
import 'calendar_screen.dart';
import 'feedback.dart';
import 'focus_screen.dart';
import 'companion_corner.dart';
import 'lists_screen.dart';
import 'week_plan.dart';
import 'habits_screen.dart';
import 'note_editor.dart';
import 'notes_screen.dart';
import 'online_screen.dart' show joinByInvite, openOnline;
import 'quick_add.dart';
import '../ui/cat.dart';
import '../ui/panda.dart';
import '../ui/pill_tab_bar.dart';
import '../ui/theme.dart';
import 'reminder_check.dart';
import 'alarm_screen.dart';
import 'countdown_screen.dart';
import 'plan_templates.dart';
import 'search_screen.dart';
import 'task_actions.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';
import 'task_editor.dart';
import 'tasks_screen.dart';
import 'today_screen.dart';
import 'trash_screen.dart';

/// Khung chính với 4 tab: Hôm nay, Việc, Lịch, Ghi chú. Thói quen, Tập trung,
/// Thống kê, Thùng rác và Cài đặt nằm trong menu phụ (góc trên).
/// Các tab giữ nguyên trạng thái (ô tìm, bộ lọc, vị trí cuộn) khi chuyển qua lại.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  /// 5.3: tab chỉ được dựng khi mở lần đầu (mở app nhanh hơn, và tab chưa xem
  /// không phải vẽ lại mỗi khi dữ liệu đổi).
  final Set<int> _visited = {0};
  static const _titles = ['Hôm nay', 'Việc', 'Lịch', 'Ghi chú'];
  static const _notesTab = 3;
  StreamSubscription<OpenTarget>? _openSub;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _openSub = state.openRequests.stream.listen(_open);
    final pending = state.pendingOpen;
    if (pending != null) {
      state.pendingOpen = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => _open(pending));
    }
  }

  /// Mở đúng nơi khi chạm vào thông báo / widget / nội dung chia sẻ.
  Future<void> _open(OpenTarget target) async {
    if (!mounted) return;
    final state = context.read<AppState>();
    // 5.1: app vẽ trước khi đọc xong dữ liệu; chờ dữ liệu rồi mới mở đúng việc.
    for (var i = 0; i < 200 && state.loading; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    switch (target) {
      case OpenTask(:final id):
        await _openTask(id);
      case OpenWidgetDone(:final id):
        await state.refresh();
        if (!mounted) return;
        nav.popUntil((r) => r.isFirst);
        _setTab(0);
        final t = state.taskById(id);
        if (t == null || t.done) {
          showMessage(messenger, t == null ? 'Việc này không còn nữa.' : 'Việc này đã xong rồi.');
          return;
        }
        if (!mounted) return;
        await TaskActions(context).complete(t);
      case OpenCountdowns():
        nav.popUntil((r) => r.isFirst);
        await openCountdowns(context);
      case OpenAlarm(:final id):
        await state.refresh();
        if (!mounted) return;
        nav.popUntil((r) => r.isFirst);
        await openAlarm(context, id);
      case OpenHabit(:final id, :final log):
        await state.refresh();
        if (!mounted) return;
        final habit = state.habitById(id);
        if (habit == null) {
          showMessage(messenger, 'Thói quen này không còn nữa.');
          return;
        }
        nav.popUntil((r) => r.isFirst);
        if (log) {
          // Chạm thói quen trên widget: hỏi số phút (thói quen tính phút) và
          // luôn có Hoàn tác, thay vì tự ghi đủ mục tiêu.
          if (!mounted) return;
          await quickLogHabit(context, habit);
          return;
        }
        if (!mounted) return;
        await openHabitDetail(context, habit);
      case OpenFocus():
        nav.popUntil((r) => r.isFirst);
        await openFocus(context);
      case OpenCheck(:final fromAlarm):
        nav.popUntil((r) => r.isFirst);
        await openReminderCheck(context, fromTest: true, fromAlarm: fromAlarm);
      case OpenToday():
        nav.popUntil((r) => r.isFirst);
        _setTab(0);
      case OpenQuickAdd(:final voice):
        nav.popUntil((r) => r.isFirst);
        _setTab(0);
        await showQuickAdd(context, voice: voice);
      case OpenNewNote():
        nav.popUntil((r) => r.isFirst);
        _setTab(_notesTab);
        await openNoteEditor(context, null);
      case OpenReview():
        nav.popUntil((r) => r.isFirst);
        await openDayReview(context);
      case OpenShared(:final text):
        nav.popUntil((r) => r.isFirst);
        await openShareSheet(context, text);
      case OpenJoin(:final token):
        final svc = state.online;
        if (svc == null) {
          showMessage(messenger, 'Bản app này chưa bật phần trực tuyến nên chưa tham gia danh sách được.', error: true);
        } else if (!svc.signedIn || !svc.syncOn) {
          showMessage(messenger, 'Đăng nhập và bật đồng bộ, rồi bấm lại link mời.');
          await openOnline(context);
        } else {
          await joinByInvite(context, link: '$invitePrefix$token');
        }
    }
  }

  @override
  void dispose() {
    _openSub?.cancel();
    super.dispose();
  }

  /// Mở đúng việc khi người dùng chạm vào thông báo (app đang mở hoặc đang tắt).
  Future<void> _openTask(int id) async {
    if (!mounted) return;
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await state.refresh();
    var task = state.taskById(id);
    // Việc lặp đã được dồn sang lần mới: mở lần đang mở của chuỗi đó.
    task ??= await AppDatabase.instance.getTask(id);
    if (!mounted) return;
    // Lần này đã xong và đã có lần lặp kế tiếp: mở lần kế tiếp.
    final nextId = task?.nextId;
    if (task != null && task.done && nextId != null) task = state.taskById(nextId) ?? task;
    if (task == null) {
      showMessage(messenger, 'Việc này không còn nữa (có thể đã bị xoá).');
      return;
    }
    nav.popUntil((r) => r.isFirst);
    setState(() => _tab = task!.done ? 1 : 0);
    await openTaskEditor(context, task);
  }

  void _setTab(int i) {
    context.read<AppState>().selection.value = null;
    setState(() => _tab = i);
  }

  static const _pillTabs = [
    PillTab(Icons.wb_sunny_outlined, Icons.wb_sunny_rounded, 'Hôm nay'),
    PillTab(Icons.check_circle_outline_rounded, Icons.check_circle_rounded, 'Việc'),
    PillTab(Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Lịch'),
    PillTab(Icons.sticky_note_2_outlined, Icons.sticky_note_2_rounded, 'Ghi chú'),
  ];

  /// Nhấn giữ nút +: chọn nhanh loại cần thêm. Các nút nằm nửa dưới màn hình
  /// (dễ bấm bằng một tay).
  Future<void> _quickMenu() async {
    final state = context.read<AppState>();
    final v = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Thêm nhanh', style: ctx.text.titleLarge),
            const SizedBox(height: Gap.md),
            GridView.count(
              crossAxisCount: MediaQuery.textScalerOf(ctx).scale(1) > 1.4 ? 2 : 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: Gap.sm,
              crossAxisSpacing: Gap.sm,
              childAspectRatio: MediaQuery.textScalerOf(ctx).scale(1) > 1.4 ? 1.4 : .9,
              children: [
                for (final (key, icon, label) in const [
                  ('task', Icons.add_task_rounded, 'Việc'),
                  ('note', Icons.edit_note_rounded, 'Ghi chú'),
                  ('countdown', Icons.hourglass_bottom_rounded, 'Đếm ngược'),
                  ('voice', Icons.mic_rounded, 'Giọng nói'),
                ])
                  Material(
                    color: ctx.colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(Radii.lg),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      onTap: () => Navigator.pop(ctx, key),
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(icon, color: ctx.colors.primary, size: 28),
                        const SizedBox(height: Gap.xs),
                        Text(label, textAlign: TextAlign.center, style: ctx.text.labelLarge),
                      ]),
                    ),
                  ),
              ],
            ),
          ]),
        ),
      ),
    );
    if (!mounted || v == null) return;
    switch (v) {
      case 'task':
        await showQuickAdd(context, day: state.viewingToday ? null : state.selectedDay);
      case 'note':
        await openNoteEditor(context, null);
      case 'countdown':
        await openCountdowns(context, create: true);
      case 'voice':
        await showQuickAdd(context, voice: true);
    }
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  void _add() {
    final state = context.read<AppState>();
    switch (_tab) {
      case _notesTab:
        openNoteEditor(context, null);
      case 1:
        showQuickAdd(context);
      default:
        // Hôm nay / Lịch: gợi ý ngày đang xem.
        showQuickAdd(context, day: state.viewingToday ? null : state.selectedDay);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    // 5.1: hướng dẫn đầu chiếm trọn màn hình (không thanh tab che nút).
    if (context.select<AppState, bool>((s) => !s.onboarded && !s.loading)) {
      return const Scaffold(body: Onboarding());
    }
    final showFocus = context.select<AppState, bool>((s) => s.showFocus);
    final trashCount = context.select<AppState, int>((s) => s.trash.length);
    final focusRunning = context.select<AppState, bool>((s) => s.focus != null);
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final bigText = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    _visited.add(_tab);
    final pages = IndexedStack(
      index: _tab,
      // Tab đang ẩn không chạy hoạt ảnh.
      children: [
        for (final (i, screen) in const [TodayScreen(), TasksScreen(), CalendarScreen(), NotesScreen()].indexed)
          if (_visited.contains(i) || i == _tab)
            TickerMode(enabled: i == _tab, child: screen)
          else
            const SizedBox.shrink(),
      ],
    );
    return ValueListenableBuilder<Set<int>?>(
      valueListenable: state.selection,
      builder: (context, selected, _) => PopScope(
        canPop: selected == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) state.selection.value = null; // Nút Quay lại thoát chế độ chọn.
        },
        child: Scaffold(
          appBar: AppBar(
            // Tab Hôm nay: thanh trên cùng màu với nền lá tre của đầu trang
            // (ngày dương + âm đã nằm trong đầu trang).
            backgroundColor: _tab == 0 && selected == null
                ? (state.bgImage != null ? context.colors.surface.withValues(alpha: .82) : context.brand.headerTop)
                : null,
            title: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(_titles[_tab]),
            ),
            actions: [
              IconButton(
                tooltip: 'Tìm kiếm',
                icon: const Icon(Icons.search_rounded),
                onPressed: () => openSearch(context),
              ),
              if (showFocus)
                IconButton(
                  tooltip: focusRunning ? 'Tập trung (đang chạy)' : 'Tập trung',
                  icon: Badge(isLabelVisible: focusRunning, smallSize: 8, child: const Icon(Icons.timer_rounded)),
                  onPressed: () => openFocus(context),
                ),
              IconButton(
                tooltip: 'Mở thêm',
                icon: Badge(isLabelVisible: trashCount > 0, smallSize: 8, child: const Icon(Icons.grid_view_rounded)),
                onPressed: () => _openQuickHub(context),
              ),
            ],
          ),
          body: wide && selected == null
              ? Row(
                  children: [
                    NavigationRail(
                      selectedIndex: _tab,
                      onDestinationSelected: _setTab,
                      labelType: bigText ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                      leading: Padding(
                        padding: const EdgeInsets.only(top: Gap.sm, bottom: Gap.md),
                        child: GestureDetector(
                          onLongPress: _quickMenu,
                          child: FloatingActionButton(
                            heroTag: null,
                            tooltip: _tab == _notesTab ? 'Viết ghi chú mới' : 'Thêm việc mới',
                            onPressed: _add,
                            child: Icon(_tab == _notesTab ? Icons.edit_note_rounded : Icons.add_rounded),
                          ),
                        ),
                      ),
                      destinations: [
                        for (final t in _pillTabs)
                          NavigationRailDestination(
                            icon: Icon(t.icon),
                            selectedIcon: Icon(t.selectedIcon),
                            label: Text(t.label),
                          ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: SafeArea(top: false, bottom: false, child: pages),
                    ),
                  ],
                )
              : SafeArea(
                  top: false,
                  bottom: false,
                  child: pages,
                ),
          // 5.1: màn hẹp dùng thanh tab viên thuốc nổi (kính mờ), nút + ở giữa;
          // màn rộng (>= 600px) chuyển sang NavigationRail bên trái.
          extendBody: !wide && selected == null,
          bottomNavigationBar: selected != null
              ? null
              : wide
                  ? (showFocus ? const FocusBanner() : null)
                  : Stack(
                      alignment: Alignment.bottomCenter,
                      children: [
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    context.colors.surface.withValues(alpha: 0),
                                    context.colors.surface.withValues(alpha: .70),
                                    context.colors.surface.withValues(alpha: .94),
                                  ],
                                  stops: const [0.0, 0.55, 1.0],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Column(mainAxisSize: MainAxisSize.min, children: [
                          if (showFocus) const FocusBanner(),
                          PillTabBar(
                            tabs: _pillTabs,
                            selected: _tab,
                            onSelect: _setTab,
                            onAdd: _add,
                            onAddLongPress: _quickMenu,
                            addTooltip: _tab == _notesTab ? 'Viết ghi chú mới' : 'Thêm việc mới',
                            addIcon: _tab == _notesTab ? Icons.edit_note_rounded : Icons.add_rounded,
                          ),
                        ]),
                      ],
                    ),
        ),
      ),
    );
  }

  /// Bảng Lưới Tiện ích Bento (Quick Hub) mở trượt từ dưới lên trong tầm 1 ngón cái.
  void _openQuickHub(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetCtx) => _QuickHubSheet(
        onPick: (route) {
          Navigator.pop(sheetCtx);
          switch (route) {
            case 'habits':
              openHabits(context);
            case 'focus':
              openFocus(context);
            case 'stats':
              _push(const StatsScreen());
            case 'garden':
              openCompanionCorner(context);
            case 'review':
              openDayReview(context);
            case 'week':
              openWeekPlan(context);
            case 'plans':
              openPlanTemplates(context);
            case 'countdowns':
              openCountdowns(context);
            case 'lists':
              openLists(context);
            case 'trash':
              _push(const TrashScreen());
            case 'settings':
              _push(const SettingsScreen());
          }
        },
      ),
    );
  }
}

/// Bảng Lưới Tiện ích Bento thay cho menu chữ phẳng dài 11 mục.
class _QuickHubSheet extends StatelessWidget {
  const _QuickHubSheet({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final c = context.colors;
    final b = context.brand;
    final dark = context.isDark;
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final singleCol = MediaQuery.sizeOf(context).width < 340 || scale > 1.45;

    final habitsToday = state.habitsToday;
    final habitsDone = habitsToday.where((h) => state.statsOf(h).doneToday).length;
    final pet = state.housePet ?? defaultPanda(state.now);
    final upcoming = state.countdowns.where((e) => e.daysLeft(state.now) >= 0).toList()
      ..sort((a, d) => a.daysLeft(state.now).compareTo(d.daysLeft(state.now)));
    final nearest = upcoming.isEmpty ? null : upcoming.first;
    final focusOn = state.focus != null;
    final trashCount = state.trash.length;

    final utilities = <(String, String, String, IconData, Color)>[
      if (state.showFocus)
        ('focus', 'Tập trung', focusOn ? 'Đang chạy' : 'Đồng hồ tập trung', Icons.timer_rounded, c.primary),
      (
        'countdowns',
        'Đếm ngược',
        nearest == null ? 'Ngày quan trọng' : '${nearest.name} · ${nearest.daysLeft(state.now)} ngày',
        Icons.cake_rounded,
        b.accent,
      ),
      ('lists', 'Danh sách', '${state.activeLists.length} dự án', Icons.folder_rounded, const Color(0xFF5B8DEF)),
      ('stats', 'Thống kê', 'Biểu đồ & Story tuần', Icons.insights_rounded, b.mint),
      ('week', 'Kế hoạch tuần', 'Xếp việc cả tuần', Icons.view_week_rounded, c.tertiary),
      ('plans', 'Kế hoạch mẫu', 'Ôn thi, chuẩn bị…', Icons.playlist_add_check_rounded, const Color(0xFFE68A4F)),
      ('review', 'Tổng kết ngày', 'Khép lại ngày êm dịu', Icons.nightlight_round, const Color(0xFF8C7AE6)),
    ];

    Widget hubCard({
      required String id,
      required String title,
      required String subtitle,
      required Widget leading,
      Color? bg,
      Color? border,
    }) =>
        Material(
          color: bg ?? c.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg),
            side: BorderSide(color: border ?? c.outlineVariant.withValues(alpha: dark ? .35 : .5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onPick(id),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 68),
              child: Padding(
                padding: const EdgeInsets.all(Gap.md),
                child: Row(children: [
                  leading,
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                      ],
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );

    Widget iconBadge(IconData icon, Color tint) => Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: tint.withValues(alpha: dark ? .22 : .14),
            borderRadius: BorderRadius.circular(Radii.md),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 21, color: tint),
        );

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .84),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg),
        children: [
          Row(children: [
            Expanded(
              child: Text('Tiện ích & khám phá', style: context.text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            IconButton(
              tooltip: 'Đóng',
              icon: const Icon(Icons.close_rounded),
              onPressed: () => Navigator.pop(context),
            ),
          ]),
          const SizedBox(height: Gap.sm),
          // Hàng nổi bật: Góc đồng hành 3D + Thói quen hôm nay.
          if (state.cornerVisible || state.showHabits) ...[
            LayoutBuilder(builder: (context, box) {
              final heroCards = <Widget>[
                if (state.cornerVisible)
                  hubCard(
                    id: 'garden',
                    title: 'Góc đồng hành',
                    subtitle: '${state.housePet?.name ?? 'Gấu trúc'} · ${state.companion.balance} Hạt nắng',
                    bg: c.primaryContainer.withValues(alpha: dark ? .32 : .42),
                    border: c.primary.withValues(alpha: dark ? .30 : .22),
                    leading: ExcludeSemantics(child: CatView(pet: pet, size: 46, animate: false)),
                  ),
                if (state.showHabits)
                  hubCard(
                    id: 'habits',
                    title: 'Thói quen',
                    subtitle: habitsToday.isEmpty ? 'Tạo thói quen nhỏ' : '$habitsDone/${habitsToday.length} xong hôm nay',
                    bg: b.mintSoft.withValues(alpha: dark ? .32 : .65),
                    border: b.mint.withValues(alpha: dark ? .32 : .28),
                    leading: iconBadge(Icons.spa_rounded, b.mint),
                  ),
              ];
              if (heroCards.length == 1 || singleCol) {
                return Column(children: [
                  for (final (i, w) in heroCards.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : Gap.sm), child: w),
                ]);
              }
              return IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: heroCards[0]),
                  const SizedBox(width: Gap.sm),
                  Expanded(child: heroCards[1]),
                ]),
              );
            }),
            const SizedBox(height: Gap.sm),
          ],
          // Lưới tiện ích 2 cột gọn trong tầm ngón cái.
          LayoutBuilder(builder: (context, box) {
            final cols = singleCol ? 1 : 2;
            final w = (box.maxWidth - Gap.sm * (cols - 1)) / cols;
            return Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                for (final u in utilities)
                  SizedBox(
                    width: w,
                    child: hubCard(
                      id: u.$1,
                      title: u.$2,
                      subtitle: u.$3,
                      leading: iconBadge(u.$4, u.$5),
                    ),
                  ),
              ],
            );
          }),
          const SizedBox(height: Gap.md),
          // Thanh hệ thống dưới cùng sát ngón cái: Thùng rác + Cài đặt.
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => onPick('trash'),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(trashCount == 0 ? 'Thùng rác' : 'Thùng rác ($trashCount)', maxLines: 1),
                ),
              ),
            ),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => onPick('settings'),
                icon: const Icon(Icons.settings_rounded, size: 18),
                label: const FittedBox(fit: BoxFit.scaleDown, child: Text('Cài đặt', maxLines: 1)),
              ),
            ),
          ]),
        ],
      ),
    );
  }
}
