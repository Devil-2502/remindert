import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/global_search.dart';
import '../data/models.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'format.dart';
import 'habits_screen.dart';
import 'lists_screen.dart';
import 'note_editor.dart';
import 'task_editor.dart';

Future<void> openSearch(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SearchScreen()));

/// Tìm kiếm toàn app: việc, ghi chú, thói quen, danh sách.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _ctrl = TextEditingController();
  final _focus = FocusNode();
  String _q = '';
  SearchFilter _f = const SearchFilter();

  static const _kindLabels = {
    SearchKind.task: 'Việc',
    SearchKind.note: 'Ghi chú',
    SearchKind.habit: 'Thói quen',
    SearchKind.list: 'Danh sách',
  };
  static const _rangeLabels = {
    SearchRange.all: 'Mọi lúc',
    SearchRange.today: 'Hôm nay',
    SearchRange.week: '7 ngày',
    SearchRange.month: '30 ngày',
  };
  static const _statusLabels = {
    SearchStatus.any: 'Mọi trạng thái',
    SearchStatus.open: 'Chưa xong',
    SearchStatus.done: 'Đã xong',
  };

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _remember() => context.read<AppState>().addRecentSearch(_q);

  void _use(String q) {
    _ctrl.text = q;
    _ctrl.selection = TextSelection.collapsed(offset: q.length);
    setState(() => _q = q);
  }

  void _toggleKind(SearchKind k) {
    final s = {..._f.kinds};
    s.contains(k) ? s.remove(k) : s.add(k);
    setState(() => _f = SearchFilter(kinds: s, tag: _f.tag, range: _f.range, status: _f.status));
  }

  Future<T?> _pick<T>(String title, Map<T, String> options, T current) => showModalBottomSheet<T>(
        context: context,
        sheetAnimationStyle: context.sheetMotion,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.sm, Gap.xl, Gap.sm),
                  child: Text(title, style: ctx.text.titleLarge),
                ),
                for (final e in options.entries)
                  ListTile(
                    title: Text(e.value),
                    trailing: e.key == current ? const Icon(Icons.check_rounded) : null,
                    selected: e.key == current,
                    onTap: () => Navigator.pop(ctx, e.key),
                  ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final res = globalSearch(
      query: _q,
      filter: _f,
      now: state.now,
      tasks: state.tasks,
      notes: state.notes,
      habits: state.habits,
      lists: state.lists,
      // 5.4.1: tìm cả theo checklist và tên tệp đính kèm.
      subtaskTitles: (t) => [
        ...state.subtasksOf(t).map((s) => s.title),
        ...state.attachmentsOf(t.id).map((a) => a.name),
      ],
    );
    final searching = _q.trim().isNotEmpty || !_f.isDefault;
    final canPop = Navigator.canPop(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: canPop ? 0 : Gap.page,
        title: Padding(
          padding: const EdgeInsets.only(right: Gap.page),
          child: TextField(
            controller: _ctrl,
            focusNode: _focus,
            autofocus: true,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Tìm việc, ghi chú, thói quen…',
              prefixIcon: const Icon(Icons.search_rounded),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
              suffixIcon: _q.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Xoá từ khoá',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => _use(''),
                    ),
            ),
            onChanged: (v) => setState(() => _q = v),
            onSubmitted: (_) => _remember(),
          ),
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: Gap.xl),
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, 0),
            child: Row(
              children: [
                for (final k in SearchKind.values)
                  Padding(
                    padding: const EdgeInsets.only(right: Gap.sm),
                    child: FilterChip(
                      label: Text(_kindLabels[k]!),
                      selected: _f.kinds.contains(k),
                      onSelected: (_) => _toggleKind(k),
                    ),
                  ),
              ],
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.sm),
            child: Row(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: Gap.sm),
                  child: ActionChip(
                    avatar: const Icon(Icons.sell_outlined, size: 18),
                    label: Text(_f.tag.isEmpty ? 'Mọi nhãn' : _f.tag),
                    onPressed: () async {
                      final v = await _pick<String>('Lọc theo nhãn', {'': 'Mọi nhãn', for (final t in state.tags) t: t}, _f.tag);
                      if (v != null) setState(() => _f = SearchFilter(kinds: _f.kinds, tag: v, range: _f.range, status: _f.status));
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: Gap.sm),
                  child: ActionChip(
                    avatar: const Icon(Icons.event_outlined, size: 18),
                    label: Text(_rangeLabels[_f.range]!),
                    onPressed: () async {
                      final v = await _pick('Lọc theo ngày', _rangeLabels, _f.range);
                      if (v != null) setState(() => _f = SearchFilter(kinds: _f.kinds, tag: _f.tag, range: v, status: _f.status));
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: Gap.sm),
                  child: ActionChip(
                    avatar: const Icon(Icons.task_alt_rounded, size: 18),
                    label: Text(_statusLabels[_f.status]!),
                    onPressed: () async {
                      final v = await _pick('Lọc theo trạng thái', _statusLabels, _f.status);
                      if (v != null) setState(() => _f = SearchFilter(kinds: _f.kinds, tag: _f.tag, range: _f.range, status: v));
                    },
                  ),
                ),
                if (!_f.isDefault)
                  ActionChip(
                    avatar: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text('Bỏ lọc'),
                    onPressed: () => setState(() => _f = const SearchFilter()),
                  ),
              ],
            ),
          ),
          if (!searching) ..._recent(state) else if (res.total == 0)
            const StateView(
              kind: StateKind.noResults,
              title: 'Không tìm thấy',
              message: 'Thử từ khoá ngắn hơn hoặc bỏ bớt bộ lọc. Ghi chú bí mật không hiện trong tìm kiếm.',
            )
          else ...[
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xs),
                child: Text('${res.total} kết quả', style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              ),
            ),
            if (res.tasks.isNotEmpty) ...[
              _pad(SectionHeader('Việc', count: res.tasks.length)),
              for (final t in res.tasks)
                ListTile(
                  leading: Icon(t.done ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      color: t.done ? context.status.done : null),
                  title: Text(t.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                      style: t.done ? TextStyle(decoration: TextDecoration.lineThrough, color: context.status.subtle) : null),
                  subtitle: _sub([
                    if (t.dueAt != null) formatDue(t.dueAt, now: state.now),
                    if (t.tag.isNotEmpty) t.tag,
                    if (t.done) 'Đã xong',
                  ]),
                  onTap: () {
                    _remember();
                    openTaskEditor(context, t);
                  },
                ),
            ],
            if (res.notes.isNotEmpty) ...[
              _pad(SectionHeader('Ghi chú', count: res.notes.length)),
              for (final n in res.notes)
                ListTile(
                  leading: Icon(n.pinned ? Icons.push_pin_rounded : Icons.sticky_note_2_outlined),
                  title: Text(n.title.isEmpty ? _firstLine(n) : n.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: _sub([formatShortDate(n.updatedAt), if (n.notebook.isNotEmpty) n.notebook, if (n.tag.isNotEmpty) n.tag]),
                  onTap: () {
                    _remember();
                    openNoteEditor(context, n);
                  },
                ),
            ],
            if (res.habits.isNotEmpty) ...[
              _pad(SectionHeader('Thói quen', count: res.habits.length)),
              for (final h in res.habits)
                ListTile(
                  leading: Icon(iconNamed(h.icon), color: Color(h.color)),
                  title: Text(h.name),
                  subtitle: h.paused ? const Text('Đang tạm dừng') : null,
                  onTap: () {
                    _remember();
                    openHabitDetail(context, h);
                  },
                ),
            ],
            if (res.lists.isNotEmpty) ...[
              _pad(SectionHeader('Danh sách', count: res.lists.length)),
              for (final l in res.lists)
                ListTile(
                  leading: Icon(iconNamed(l.icon), color: Color(l.color)),
                  title: Text(l.name),
                  subtitle: _sub(['${state.tasksInList(l.id).where((t) => !t.done).length} việc chưa xong', if (l.archived) 'Đã lưu trữ']),
                  onTap: () {
                    _remember();
                    openListDetail(context, l.id);
                  },
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _pad(Widget w) => Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.page), child: w);

  String _firstLine(Note n) {
    final l = n.content.trim().split('\n').first;
    return l.isEmpty ? 'Ghi chú không tên' : l;
  }

  Widget? _sub(List<String> parts) => parts.isEmpty ? null : Text(parts.join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis);

  List<Widget> _recent(AppState state) {
    if (state.recentSearches.isEmpty) {
      return [
        const StateView(
          kind: StateKind.empty,
          icon: Icons.search_rounded,
          title: 'Tìm mọi thứ ở một chỗ',
          message: 'Gõ không dấu cũng được, ví dụ "hop nhom". Ghi chú bí mật không hiện trong tìm kiếm.',
        ),
      ];
    }
    return [
      _pad(SectionHeader(
        'Tìm gần đây',
        trailing: TextButton(onPressed: state.clearRecentSearches, child: const Text('Xoá')),
      )),
      for (final r in state.recentSearches)
        ListTile(
          leading: const Icon(Icons.history_rounded),
          title: Text(r),
          onTap: () => _use(r),
        ),
    ];
  }
}
