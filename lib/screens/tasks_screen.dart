import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/models.dart';
import '../data/vi_text.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';
import 'pickers.dart';
import 'tag_widgets.dart';
import 'list_widgets.dart';
import 'lists_screen.dart';
import 'quick_add.dart';
import 'task_tile.dart';

enum TaskSort { due, priority, created }

enum StatusFilter { all, open, overdue, done }

enum DateFilter { any, today, week, noDate }

const _dateLabels = {
  DateFilter.any: 'Mọi ngày',
  DateFilter.today: 'Hôm nay',
  DateFilter.week: '7 ngày tới',
  DateFilter.noDate: 'Chưa đặt lịch',
};

const _sortLabels = {
  TaskSort.due: 'Theo hạn gần nhất',
  TaskSort.priority: 'Theo mức ưu tiên',
  TaskSort.created: 'Mới tạo trước',
};
const _statusLabels = {
  StatusFilter.all: 'Tất cả',
  StatusFilter.open: 'Chưa xong',
  StatusFilter.overdue: 'Quá hạn',
  StatusFilter.done: 'Đã xong',
};

/// Bộ lọc của màn Việc.
class TaskFilter {
  final String query;
  final TaskSort sort;
  final Set<Priority> priorities;
  final Set<String> tags;
  final StatusFilter status;
  final DateFilter date;
  final int? list; // null = mọi danh sách, 0 = Hộp thư chung, khác = id danh sách.

  const TaskFilter({
    this.list,
    this.date = DateFilter.any,
    this.query = '',
    this.sort = TaskSort.due,
    this.priorities = const {},
    this.tags = const {},
    this.status = StatusFilter.all,
  });

  int get activeCount =>
      priorities.length +
      tags.length +
      (status == StatusFilter.all ? 0 : 1) +
      (date == DateFilter.any ? 0 : 1) +
      (list == null ? 0 : 1);
  bool get isActive => activeCount > 0 || query.trim().isNotEmpty;

  TaskFilter copyWith(
          {String? query,
          TaskSort? sort,
          Set<Priority>? priorities,
          Set<String>? tags,
          StatusFilter? status,
          DateFilter? date,
          int? list,
          bool clearList = false}) =>
      TaskFilter(
        list: clearList ? null : (list ?? this.list),
        date: date ?? this.date,
        query: query ?? this.query,
        sort: sort ?? this.sort,
        priorities: priorities ?? this.priorities,
        tags: tags ?? this.tags,
        status: status ?? this.status,
      );

  /// [extra]: nội dung khác để tìm (checklist). Tìm không phân biệt dấu.
  bool matches(Task t, DateTime now, {Iterable<String> extra = const []}) {
    if (query.trim().isNotEmpty && !matchesQuery(query, [t.title, t.description, t.tag, ...extra])) return false;
    final d = t.startAt ?? t.dueAt;
    final today = DateTime(now.year, now.month, now.day);
    switch (date) {
      case DateFilter.any:
        break;
      case DateFilter.today:
        if (d == null || !isSameDay(d, now)) return false;
      case DateFilter.week:
        if (d == null || d.isBefore(today) || !d.isBefore(today.add(const Duration(days: 8)))) return false;
      case DateFilter.noDate:
        if (d != null) return false;
    }
    if (priorities.isNotEmpty && !priorities.contains(t.priority)) return false;
    if (tags.isNotEmpty && !tags.contains(t.tag)) return false;
    if (list != null && (t.listId ?? 0) != list) return false;
    return switch (status) {
      StatusFilter.all => true,
      StatusFilter.open => !t.done,
      StatusFilter.overdue => t.overdueAt(now),
      StatusFilter.done => t.done,
    };
  }

  int compare(Task a, Task b) {
    switch (sort) {
      case TaskSort.due:
        break;
      case TaskSort.priority:
        final c = b.priority.index.compareTo(a.priority.index);
        if (c != 0) return c;
      case TaskSort.created:
        return b.createdAt.compareTo(a.createdAt);
    }
    // Khung giờ xếp theo giờ bắt đầu, hạn chót xếp theo hạn.
    final ad = a.startAt ?? a.dueAt, bd = b.startAt ?? b.dueAt;
    if (ad == null || bd == null) return ad == null ? (bd == null ? 0 : 1) : -1;
    return ad.compareTo(bd);
  }
}

/// Màn Việc: tìm kiếm, lọc, sắp xếp, các nhóm và chế độ chọn nhiều.
class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final _search = TextEditingController();
  TaskFilter _filter = const TaskFilter();
  final Set<String> _collapsed = {'done'};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _clearFilters() {
    _search.clear();
    setState(() => _filter = TaskFilter(sort: _filter.sort));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (state.loading) return const Center(child: CircularProgressIndicator(semanticsLabel: 'Đang tải'));
    final now = state.now;
    final list = state.tasks
        .where((t) => _filter.matches(t, now, extra: state.subtasksOf(t).map((s) => s.title)))
        .toList()
      ..sort(_filter.compare);
    final groups = <(String, String, List<Task>, Color?, IconData)>[
      ('overdue', 'Quá hạn', list.where((t) => t.overdueAt(now)).toList(), context.colors.error, Icons.error_outline_rounded),
      ('today', 'Hôm nay',
          list.where((t) => !t.done && !t.overdueAt(now) && t.dueAt != null && isSameDay(t.dueAt!, now)).toList(),
          null, Icons.today_rounded),
      ('upcoming', 'Sắp tới',
          list.where((t) => !t.done && t.dueAt != null && !t.overdueAt(now) && !isSameDay(t.dueAt!, now)).toList(),
          null, Icons.upcoming_rounded),
      ('unscheduled', 'Chưa đặt lịch', list.where((t) => !t.done && t.dueAt == null).toList(), null,
          Icons.event_busy_rounded),
      ('done', 'Đã xong', list.where((t) => t.done).toList()
        ..sort((a, b) => (b.completedAt ?? b.createdAt).compareTo(a.completedAt ?? a.createdAt)),
          context.status.done, Icons.task_alt_rounded),
    ];

    return ValueListenableBuilder<Set<int>?>(
      valueListenable: state.selection,
      builder: (context, selected, _) {
        final selecting = selected != null;
        Widget body;
        if (state.tasks.isEmpty) {
          body = StateView(
            kind: StateKind.empty,
            icon: Icons.add_task_rounded,
            title: 'Chưa có việc nào',
            message: 'Bấm "Thêm việc" để ghi việc đầu tiên.',
            actionLabel: 'Thêm việc',
            onAction: () => showQuickAdd(context),
          );
        } else if (list.isEmpty) {
          body = StateView(
            kind: StateKind.noResults,
            title: 'Không có việc nào khớp',
            message: _filter.query.trim().isEmpty
                ? 'Không có việc nào khớp bộ lọc đang chọn.'
                : 'Không tìm thấy "${_filter.query.trim()}" với bộ lọc hiện tại.',
            actionLabel: 'Bỏ lọc',
            onAction: _clearFilters,
          );
        } else {
          // 5.1: danh sách dựng dần (sliver) để 1000+ việc vẫn cuộn mượt; chỉ
          // các thẻ đang thấy mới được dựng.
          body = CustomScrollView(slivers: [
            for (final (key, title, items, color, icon) in groups)
              if (items.isNotEmpty) ...[
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                  sliver: SliverToBoxAdapter(
                    child: SectionHeader(
                      title,
                      count: items.length,
                      color: color,
                      icon: icon,
                      collapsed: _collapsed.contains(key),
                      onToggle: () => setState(() => _collapsed.contains(key) ? _collapsed.remove(key) : _collapsed.add(key)),
                    ),
                  ),
                ),
                if (!_collapsed.contains(key))
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                    sliver: SliverList.builder(
                      itemCount: items.length,
                      findChildIndexCallback: (k) {
                        final i = items.indexWhere((t) => ValueKey('tile-${t.id}') == k);
                        return i < 0 ? null : i;
                      },
                      itemBuilder: (_, i) => TaskTile(key: ValueKey('tile-${items[i].id}'), task: items[i], showDate: key != 'today'),
                    ),
                  ),
              ],
            SliverPadding(padding: EdgeInsets.only(bottom: selecting ? Gap.lg : Gap.fabClearance)),
          ]);
        }

        return Column(children: [
          if (selecting) _selectionHeader(state, selected, list) else _searchHeader(state),
          Expanded(child: body),
          if (selecting) _selectionBar(state, selected),
        ]);
      },
    );
  }

  Widget _searchHeader(AppState state) {
    final f = _filter;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.sm, 0),
      child: Column(children: [
        Row(children: [
          Expanded(
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onChanged: (v) => setState(() => _filter = _filter.copyWith(query: v)),
              decoration: InputDecoration(
                hintText: 'Tìm (không cần dấu)',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Xoá nội dung tìm',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          setState(() => _filter = _filter.copyWith(query: ''));
                        },
                      ),
              ),
            ),
          ),
          const SizedBox(width: Gap.xs),
          IconButton(
            tooltip: f.activeCount == 0 ? 'Lọc và sắp xếp' : 'Lọc và sắp xếp, đang bật ${f.activeCount} bộ lọc',
            icon: Badge(
              isLabelVisible: f.activeCount > 0,
              label: Text('${f.activeCount}'),
              child: const Icon(Icons.tune_rounded),
            ),
            onPressed: () => _openFilters(state),
          ),
          IconButton(
            tooltip: 'Chọn nhiều việc',
            icon: const Icon(Icons.checklist_rtl_rounded),
            onPressed: state.tasks.isEmpty ? null : () => state.selection.value = {},
          ),
        ]),
        if (state.activeLists.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(vertical: Gap.xs),
              child: Row(children: [
                for (final (id, name, icon, color) in [
                  (null, 'Tất cả', Icons.all_inbox_rounded, null),
                  (0, inboxName, Icons.inbox_rounded, null),
                  for (final l in state.activeLists) (l.id, l.name, iconNamed(l.icon), Color(l.color)),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: ChoiceChip(
                      avatar: Icon(icon, size: 18, color: color),
                      label: Text(name),
                      selected: f.list == id,
                      onSelected: (_) => setState(() => _filter = id == null ? f.copyWith(clearList: true) : f.copyWith(list: id)),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.folder_rounded, size: 18),
                  label: const Text('Quản lý'),
                  onPressed: () => openLists(context),
                ),
              ]),
            ),
          ),
        if (f.activeCount - (f.list == null ? 0 : 1) > 0 || f.sort != TaskSort.due)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: Gap.xs),
              child: Row(
                children: [
                  if (f.sort != TaskSort.due)
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.sm),
                      child: Chip(avatar: const Icon(Icons.sort_rounded, size: 18), label: Text(_sortLabels[f.sort]!)),
                    ),
                  if (f.date != DateFilter.any)
                    _activeChip(_dateLabels[f.date]!, () => setState(() => _filter = f.copyWith(date: DateFilter.any))),
                  if (f.status != StatusFilter.all)
                    _activeChip(_statusLabels[f.status]!, () => setState(() => _filter = f.copyWith(status: StatusFilter.all))),
                  for (final p in f.priorities)
                    _activeChip('Ưu tiên ${priorityLabels[p]!.toLowerCase()}',
                        () => setState(() => _filter = f.copyWith(priorities: {...f.priorities}..remove(p)))),
                  for (final t in f.tags)
                    _activeChip(t.isEmpty ? 'Không nhãn' : t,
                        () => setState(() => _filter = f.copyWith(tags: {...f.tags}..remove(t)))),
                  if (f.activeCount > 0)
                    TextButton(onPressed: _clearFilters, child: const Text('Bỏ lọc')),
                ],
              ),
            ),
          ),
      ]),
    );
  }

  Widget _activeChip(String label, VoidCallback onRemove) => Padding(
        padding: const EdgeInsets.only(right: Gap.sm),
        child: InputChip(
          label: Text(label),
          selected: true,
          showCheckmark: false,
          onDeleted: onRemove,
          deleteButtonTooltipMessage: 'Bỏ lọc "$label"',
        ),
      );

  Future<void> _openFilters(AppState state) async {
    final result = await showModalBottomSheet<TaskFilter>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _FilterSheet(initial: _filter, tags: state.tags),
    );
    if (result != null) setState(() => _filter = result);
  }

  Widget _selectionHeader(AppState state, Set<int> selected, List<Task> visible) {
    final allIds = visible.map((t) => t.id!).toSet();
    final all = allIds.isNotEmpty && selected.containsAll(allIds);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Gap.xs, Gap.sm, Gap.sm, 0),
      child: Row(children: [
        IconButton(
          tooltip: 'Thoát chế độ chọn',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => state.selection.value = null,
        ),
        Expanded(
          child: Semantics(
            liveRegion: true,
            child: Text('Đã chọn ${selected.length} việc', style: context.text.titleMedium),
          ),
        ),
        TextButton(
          onPressed: () => state.selection.value = all ? {} : allIds,
          child: Text(all ? 'Bỏ chọn hết' : 'Chọn tất cả'),
        ),
      ]),
    );
  }

  Widget _selectionBar(AppState state, Set<int> selected) {
    final enabled = selected.isNotEmpty;
    Widget action(IconData icon, String label, Future<void> Function() onTap, {Color? color}) => Expanded(
          child: Semantics(
            button: true,
            enabled: enabled,
            label: label,
            excludeSemantics: true,
            child: InkWell(
              onTap: enabled ? onTap : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Gap.sm),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, color: enabled ? color : context.colors.outline),
                    const SizedBox(height: 2),
                    Text(label,
                        textAlign: TextAlign.center,
                        style: context.text.labelMedium?.copyWith(color: enabled ? color : context.colors.outline)),
                  ]),
                ),
              ),
            ),
          ),
        );
    final messenger = ScaffoldMessenger.of(context);
    return Material(
      color: context.colors.surfaceContainerHigh,
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        action(Icons.check_circle_outline_rounded, 'Xong', () async {
          final r = await state.completeMany(selected);
          state.selection.value = null;
          showMessage(messenger, _bulkText('Đã đánh dấu xong', r), error: r.failed + r.reminderFailed > 0);
        }),
        action(Icons.event_repeat_rounded, 'Dời', () async {
          final due = await showPostponeSheet(context, title: 'Dời ${selected.length} việc sang');
          if (due == null) return;
          final r = await state.postponeMany(selected, due);
          state.selection.value = null;
          showMessage(messenger, _bulkText('Đã dời sang ${formatDue(due).toLowerCase()}', r),
              error: r.failed + r.reminderFailed > 0);
        }),
        action(Icons.label_outline_rounded, 'Gắn nhãn', () async {
          final tag = await showTagChooser(context);
          if (tag == null) return;
          final r = await state.tagMany(selected, tag);
          state.selection.value = null;
          showMessage(messenger, _bulkText(tag.isEmpty ? 'Đã bỏ nhãn' : 'Đã gắn nhãn "$tag" cho', r),
              error: r.failed > 0);
        }),
        action(Icons.drive_file_move_rounded, 'Danh sách', () async {
          final picked = await pickList(context, null);
          if (picked == null) return;
          final r = await state.moveManyToList(selected, picked == 0 ? null : picked);
          state.selection.value = null;
          showMessage(messenger, _bulkText('Đã chuyển danh sách cho', r), error: r.failed > 0);
        }),
        action(Icons.delete_outline_rounded, 'Xoá', () async {
          final removed = await state.deleteMany(selected);
          state.selection.value = null;
          showMessage(messenger, 'Đã chuyển ${removed.length} việc vào thùng rác.',
              action: SnackBarAction(label: 'Hoàn tác', onPressed: () => state.restoreMany(removed)));
        }, color: context.colors.error),
      ]),
    );
  }

  String _bulkText(String head, BulkResult r) {
    final parts = ['$head ${r.changed} việc.'];
    if (r.failed > 0) parts.add('${r.failed} việc không lưu được.');
    if (r.reminderFailed > 0) parts.add('${r.reminderFailed} việc chưa đặt được lời nhắc.');
    return parts.join(' ');
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.tags});
  final TaskFilter initial;
  final List<String> tags;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late TaskFilter _f = widget.initial;

  @override
  Widget build(BuildContext context) {
    Widget title(String t) => Padding(
          padding: const EdgeInsets.only(top: Gap.lg, bottom: Gap.sm),
          child: Text(t, style: context.text.titleSmall),
        );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gap.xl, 0, Gap.xl, Gap.lg),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text('Lọc và sắp xếp', style: context.text.titleLarge),
        title('Sắp xếp'),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          for (final s in TaskSort.values)
            ChoiceChip(label: Text(_sortLabels[s]!), selected: _f.sort == s, onSelected: (_) => setState(() => _f = _f.copyWith(sort: s))),
        ]),
        title('Trạng thái'),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          for (final s in StatusFilter.values)
            ChoiceChip(label: Text(_statusLabels[s]!), selected: _f.status == s, onSelected: (_) => setState(() => _f = _f.copyWith(status: s))),
        ]),
        title('Thời gian'),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          for (final d in DateFilter.values)
            ChoiceChip(label: Text(_dateLabels[d]!), selected: _f.date == d, onSelected: (_) => setState(() => _f = _f.copyWith(date: d))),
        ]),
        title('Mức ưu tiên'),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          for (final p in Priority.values.reversed)
            FilterChip(
              label: Text(priorityLabels[p]!),
              selected: _f.priorities.contains(p),
              onSelected: (on) => setState(() => _f = _f.copyWith(
                  priorities: on ? {..._f.priorities, p} : ({..._f.priorities}..remove(p)))),
            ),
        ]),
        title('Nhãn'),
        Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
          for (final t in ['', ...widget.tags])
            FilterChip(
              avatar: t.isEmpty ? null : TagDot(t),
              label: Text(t.isEmpty ? 'Không nhãn' : t),
              selected: _f.tags.contains(t),
              onSelected: (on) => setState(() => _f = _f.copyWith(tags: on ? {..._f.tags, t} : ({..._f.tags}..remove(t)))),
            ),
        ]),
        const SizedBox(height: Gap.xl),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => setState(() => _f = TaskFilter(query: _f.query)),
              child: const Text('Đặt lại'),
            ),
          ),
          const SizedBox(width: Gap.md),
          Expanded(child: FilledButton(onPressed: () => Navigator.pop(context, _f), child: const Text('Áp dụng'))),
        ]),
      ]),
    );
  }
}
