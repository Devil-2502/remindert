import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/planner_extra.dart';
import '../online/sharing.dart';
import '../ui/icons.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'list_widgets.dart';
import 'online_screen.dart';
import 'quick_add.dart';
import 'task_tile.dart';

Future<void> openLists(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ListsScreen()));

Future<void> openListDetail(BuildContext context, int? listId) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListDetail(listId: listId)));

/// Danh sách / dự án: mỗi việc thuộc một danh sách (khác với nhãn: nhãn đánh
/// dấu chéo, một việc có thể mang nhãn bất kỳ trong bất kỳ danh sách nào).
class ListsScreen extends StatefulWidget {
  const ListsScreen({super.key});
  @override
  State<ListsScreen> createState() => _ListsScreenState();
}

class _ListsScreenState extends State<ListsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final active = state.activeLists;
    final archived = state.archivedLists;
    final inbox = state.tasksInList(null);
    return Scaffold(
      appBar: AppBar(title: const Text('Danh sách / dự án')),
      floatingActionButton: FloatingActionButton.extended(
        isExtended: MediaQuery.textScalerOf(context).scale(1) < 1.4,
        tooltip: 'Tạo danh sách mới',
        onPressed: () => editList(context, null),
        icon: const Icon(Icons.create_new_folder_rounded),
        label: const Text('Danh sách mới'),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
          children: [
            Text('Danh sách gom việc theo dự án hoặc mảng (Học tập, Công việc…). Nhãn vẫn dùng để đánh dấu chéo.',
                style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            const SizedBox(height: Gap.md),
            _ListCard(
              icon: Icons.inbox_rounded,
              color: context.colors.primary,
              name: inboxName,
              subtitle: '${inbox.where((t) => !t.done).length} việc chưa xong',
              onTap: () => openListDetail(context, null),
            ),
            for (final l in active) _card(state, l),
            if (active.isEmpty)
              StateView(
                kind: StateKind.empty,
                compact: true,
                icon: Icons.folder_open_rounded,
                title: 'Chưa có danh sách nào',
                message: 'Thử tạo "Học tập", "Cá nhân" hoặc "Công việc".',
                actionLabel: 'Tạo danh sách',
                onAction: () => editList(context, null),
              ),
            if (archived.isNotEmpty) ...[
              SectionHeader(
                'Đã lưu trữ',
                count: archived.length,
                icon: Icons.archive_rounded,
                collapsed: !_showArchived,
                onToggle: () => setState(() => _showArchived = !_showArchived),
              ),
              Collapsible(open: _showArchived, child: Column(children: [for (final l in archived) _card(state, l)])),
            ],
          ],
        ),
      ),
    );
  }

  Widget _card(AppState state, TaskList l) {
    final p = state.listProgress(l.id!);
    return _ListCard(
      icon: iconNamed(l.icon),
      color: Color(l.color),
      name: l.name,
      subtitle: p.total == 0 ? 'Chưa có việc' : '${p.done}/${p.total} việc xong${l.archived ? ' · đã lưu trữ' : ''}',
      progress: p.total == 0 ? null : p.done / p.total,
      onTap: () => openListDetail(context, l.id),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard({required this.icon, required this.color, required this.name, required this.subtitle, this.progress, required this.onTap});
  final IconData icon;
  final Color color;
  final String name;
  final String subtitle;
  final double? progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Gap.sm),
      child: Material(
        color: context.colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.lg),
          side: BorderSide(color: context.colors.outlineVariant.withValues(alpha: context.isDark ? .45 : .5)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(Gap.md),
            child: Row(children: [
              CircleAvatar(radius: 22, backgroundColor: color.withValues(alpha: .16), child: Icon(icon, color: color)),
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: context.text.titleMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
                  Text(subtitle, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                  if (progress != null) ...[
                    const SizedBox(height: Gap.xs),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 6,
                        color: color,
                        backgroundColor: color.withValues(alpha: .15),
                        semanticsLabel: 'Tiến độ $name',
                      ),
                    ),
                  ],
                ]),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Chi tiết một danh sách: việc chưa xong, đã xong, sửa / lưu trữ / xoá.
class ListDetail extends StatefulWidget {
  const ListDetail({super.key, required this.listId});
  final int? listId; // null = Hộp thư chung.
  @override
  State<ListDetail> createState() => _ListDetailState();
}

class _ListDetailState extends State<ListDetail> {
  bool _showDone = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final list = state.listById(widget.listId);
    if (widget.listId != null && list == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: StateView(kind: StateKind.noResults, title: 'Danh sách này không còn nữa')),
      );
    }
    final items = state.tasksInList(widget.listId);
    final open = items.where((t) => !t.done).toList()
      ..sort((a, b) => (a.startAt ?? a.dueAt ?? DateTime(9999)).compareTo(b.startAt ?? b.dueAt ?? DateTime(9999)));
    final done = items.where((t) => t.done).toList();
    final color = list == null ? context.colors.primary : Color(list.color);
    final shared = state.sharedLists[widget.listId];
    return Scaffold(
      appBar: AppBar(
        title: Text(list?.name ?? inboxName, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (list != null)
            PopupMenuButton<String>(
              tooltip: 'Thao tác danh sách',
              onSelected: (v) async {
                switch (v) {
                  case 'edit':
                    await editList(context, list);
                  case 'archive':
                    await state.setListArchived(list, !list.archived);
                  case 'delete':
                    await _confirmDelete(state, list, items.length);
                  case 'share':
                    await openShareSheet(context, listId: list.id!, listName: list.name);
                }
              },
              itemBuilder: (_) => [
                if (state.online != null)
                  PopupMenuItem(
                    value: 'share',
                    child: ListTile(
                        leading: const Icon(Icons.group_rounded),
                        title: Text(shared == null ? 'Chia sẻ…' : 'Người cùng danh sách…')),
                  ),
                const PopupMenuItem(value: 'edit', child: ListTile(leading: Icon(Icons.edit_rounded), title: Text('Sửa'))),
                PopupMenuItem(
                  value: 'archive',
                  child: ListTile(
                    leading: Icon(list.archived ? Icons.unarchive_rounded : Icons.archive_rounded),
                    title: Text(list.archived ? 'Bỏ lưu trữ' : 'Lưu trữ'),
                  ),
                ),
                const PopupMenuItem(value: 'delete', child: ListTile(leading: Icon(Icons.delete_rounded), title: Text('Xoá danh sách'))),
              ],
            ),
        ],
      ),
      floatingActionButton: list?.archived == true
          ? null
          : FloatingActionButton.extended(
              isExtended: MediaQuery.textScalerOf(context).scale(1) < 1.4,
              tooltip: 'Thêm việc',
              onPressed: () => showQuickAdd(context, listId: widget.listId),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Thêm việc'),
            ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.fabClearance),
          children: [
            if (list != null && list.description.isNotEmpty)
              Text(list.description, style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            if (list != null && items.isNotEmpty) ...[
              const SizedBox(height: Gap.sm),
              Row(children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: done.length / items.length,
                      minHeight: 8,
                      color: color,
                      backgroundColor: color.withValues(alpha: .15),
                      semanticsLabel: 'Tiến độ danh sách',
                    ),
                  ),
                ),
                const SizedBox(width: Gap.md),
                Text('${done.length}/${items.length}', style: context.text.labelLarge),
              ]),
            ],
            if (shared != null)
              Padding(
                padding: const EdgeInsets.only(top: Gap.md),
                child: InfoBanner(
                  tone: Tone.info,
                  icon: Icons.group_rounded,
                  text: shared.role == ShareRole.owner
                      ? 'Bạn đang chia sẻ danh sách này.'
                      : shared.readOnly
                          ? 'Danh sách của ${shared.ownerName.isEmpty ? 'người khác' : shared.ownerName}, bạn chỉ được xem. '
                              'Thay đổi bạn làm ở đây chỉ nằm trên máy này và không gửi cho ai.'
                          : 'Danh sách của ${shared.ownerName.isEmpty ? 'người khác' : shared.ownerName}, bạn được sửa.',
                ),
              ),
            if (list?.archived == true)
              const Padding(
                padding: EdgeInsets.only(top: Gap.md),
                child: InfoBanner(tone: Tone.info, icon: Icons.archive_rounded, text: 'Danh sách đã lưu trữ: chỉ xem, không thêm việc mới.'),
              ),
            if (open.isEmpty && done.isEmpty)
              StateView(
                kind: StateKind.empty,
                title: 'Danh sách còn trống',
                message: 'Thêm việc vào đây, hoặc chọn danh sách khi sửa một việc.',
                actionLabel: list?.archived == true ? null : 'Thêm việc',
                onAction: () => showQuickAdd(context, listId: widget.listId),
              ),
            if (open.isNotEmpty) ...[
              SectionHeader('Chưa xong', count: open.length, icon: Icons.radio_button_unchecked_rounded),
              for (final t in open) TaskTile(task: t, showList: false),
            ],
            if (done.isNotEmpty) ...[
              SectionHeader(
                'Đã xong',
                count: done.length,
                icon: Icons.check_circle_rounded,
                collapsed: !_showDone,
                onToggle: () => setState(() => _showDone = !_showDone),
              ),
              Collapsible(open: _showDone, child: Column(children: [for (final t in done) TaskTile(task: t, showList: false)])),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDelete(AppState state, TaskList list, int count) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Xoá danh sách "${list.name}"?'),
        content: Text(count == 0
            ? 'Danh sách đang trống.'
            : '$count việc trong danh sách sẽ được giữ lại và chuyển về $inboxName.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá danh sách')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await state.deleteList(list);
      nav.pop();
      showMessage(messenger, 'Đã xoá danh sách. Việc được chuyển về $inboxName.');
    } catch (e) {
      showMessage(messenger, friendlyError('xoá danh sách', e), error: true);
    }
  }
}
