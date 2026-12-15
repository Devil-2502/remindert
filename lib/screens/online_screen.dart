import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../google/google_auth.dart';
import '../data/database.dart';
import '../online/online_service.dart';
import '../online/sharing.dart';
import '../online/sync.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';
import 'format.dart';

/// Mở màn "Tài khoản và đồng bộ". Chỉ gọi khi đã cấu hình máy chủ.
Future<void> openOnline(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const OnlineScreen()));

/// Những gì được gửi đi, nói rõ trước khi bật.
const onlinePrivacyText =
    'Khi bật đồng bộ, app gửi lên máy chủ của bạn (Supabase): việc, việc con, danh sách, ghi chú thường, '
    'thói quen và nhật ký thói quen, ngày đếm ngược, bạn đồng hành (tên, màu, điểm phát triển). Không gửi: '
    'ghi chú bí mật, ảnh trong ghi chú, mã PIN, Hạt nắng, đồ đã mua, cài đặt. Dữ liệu trên máy luôn là bản chính; tắt đồng bộ hay đăng xuất không xoá gì trên máy.';

class OnlineScreen extends StatelessWidget {
  const OnlineScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = context.read<AppState>().online!;
    return ListenableBuilder(
      listenable: svc,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('Tài khoản và đồng bộ')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
          children: svc.signedIn ? _signedIn(context, svc) : [const SizedBox(height: Gap.lg), const _SignInForm()],
        ),
      ),
    );
  }

  List<Widget> _signedIn(BuildContext context, OnlineService svc) {
    final messenger = ScaffoldMessenger.of(context);
    final rep = svc.lastReport;
    final status = svc.syncing
        ? 'Đang đồng bộ…'
        : svc.lastError ??
              (svc.lastSyncAt == null
                  ? 'Chưa đồng bộ lần nào'
                  : 'Lần gần nhất: ${formatDateTimeFull(svc.lastSyncAt!)}'
                        '${rep == null ? '' : ' (nhận ${rep.pulled}, gửi ${rep.pushed})'}');
    return [
      Group(
        title: 'Tài khoản',
        children: [
          ListTile(
            leading: const Icon(Icons.account_circle_rounded),
            title: Text(svc.email, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('Tên hiển thị: ${svc.displayName.isEmpty ? '(chưa đặt)' : svc.displayName}'),
            trailing: const Icon(Icons.edit_rounded),
            onTap: () => _editName(context, svc),
          ),
        ],
      ),
      Group(
        title: 'Đồng bộ giữa các máy',
        children: [
          SwitchListTile(
            secondary: const Icon(Icons.sync_rounded),
            title: const Text('Bật đồng bộ'),
            subtitle: Text(svc.syncOn ? status : 'Đang tắt. Dữ liệu chỉ nằm trên máy này.'),
            value: svc.syncOn,
            onChanged: (v) => svc.setSyncOn(v),
          ),
          if (svc.syncOn) ...[
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.cloud_sync_rounded),
              title: const Text('Đồng bộ ngay'),
              enabled: !svc.syncing,
              onTap: () async {
                final r = await svc.syncNow();
                showMessage(
                  messenger,
                  r == null ? (svc.lastError ?? 'Chưa đồng bộ được') : 'Đã đồng bộ: nhận ${r.pulled}, gửi ${r.pushed}.',
                  error: r == null,
                );
              },
            ),
            if (svc.conflictCount > 0) ...[
              const Divider(indent: 56),
              ListTile(
                leading: Icon(Icons.call_split_rounded, color: context.colors.error),
                title: Text('${svc.conflictCount} mục bị sửa ở hai nơi'),
                subtitle: const Text('Chọn bản muốn giữ. Chưa chọn thì bản trên máy vẫn giữ nguyên.'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ConflictsScreen())),
              ),
            ],
            const Divider(indent: 56),
            ListTile(
              leading: const Icon(Icons.group_add_rounded),
              title: const Text('Tham gia danh sách bằng link mời'),
              onTap: () => joinByInvite(context),
            ),
          ],
        ],
      ),
      const SizedBox(height: Gap.md),
      const InfoBanner(tone: Tone.info, title: 'Những gì được gửi đi', text: onlinePrivacyText),
      if (svc.config.hasAi)
        Group(
          title: 'Chia nhỏ việc bằng AI',
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.auto_awesome_rounded),
              title: const Text('Cho phép dùng AI'),
              subtitle: const Text(
                'Khi bạn bấm "Chia nhỏ", app gửi tên việc (và ghi chú nếu bạn chọn) tới máy chủ '
                'của bạn, máy chủ gửi tiếp tới Claude (Anthropic) để gợi ý các bước. Không gửi gì khác.',
              ),
              value: svc.aiConsent,
              onChanged: svc.setAiConsent,
            ),
          ],
        ),
      Group(
        title: 'Khác',
        children: [
          ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: const Text('Đăng xuất'),
            subtitle: const Text('Dữ liệu trên máy này giữ nguyên.'),
            onTap: () => svc.signOut(),
          ),
          const Divider(indent: 56),
          ListTile(
            leading: Icon(Icons.cloud_off_rounded, color: context.colors.error),
            title: const Text('Xoá dữ liệu của tôi trên máy chủ'),
            subtitle: const Text('Không xoá gì trên điện thoại.'),
            onTap: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Xoá dữ liệu trên máy chủ?'),
                  content: const Text(
                    'Mọi bản ghi của bạn trên máy chủ và các danh sách bạn chia sẻ sẽ bị xoá. '
                    'Các máy khác đang đồng bộ sẽ không nhận thêm thay đổi. Dữ liệu trên điện thoại này giữ nguyên.',
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                    FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá trên máy chủ')),
                  ],
                ),
              );
              if (ok != true) return;
              try {
                await svc.deleteCloudData();
                showMessage(messenger, 'Đã xoá dữ liệu trên máy chủ.');
              } catch (e) {
                showMessage(messenger, onlineErrorText(e), error: true);
              }
            },
          ),
        ],
      ),
    ];
  }

  Future<void> _editName(BuildContext context, OnlineService svc) async {
    final c = TextEditingController(text: svc.displayName);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tên hiển thị'),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(helperText: 'Người cùng danh sách thấy tên này, ví dụ "Xong bởi Lan".'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Lưu')),
        ],
      ),
    );
    if (v != null && v.trim().isNotEmpty) await svc.setDisplayName(v);
  }
}

class _SignInForm extends StatefulWidget {
  const _SignInForm();
  @override
  State<_SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<_SignInForm> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;
  String? _info;

  Future<void> _go(bool create) async {
    final svc = context.read<AppState>().online!;
    if (!_email.text.contains('@') || _pass.text.length < 6) {
      setState(() => _error = 'Nhập email và mật khẩu (ít nhất 6 ký tự).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      if (create) {
        final ok = await svc.signUp(_email.text, _pass.text);
        if (!ok) _info = 'Đã tạo tài khoản. Mở thư xác nhận trong email rồi quay lại đăng nhập.';
      } else {
        await svc.signIn(_email.text, _pass.text);
      }
    } catch (e) {
      _error = onlineErrorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _google() async {
    final state = context.read<AppState>();
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await state.onlineGoogleSignIn();
    } on GoogleAuthError catch (e) {
      if (!e.canceled) _error = e.message;
    } catch (e) {
      _error = onlineErrorText(e);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Đăng nhập để đồng bộ giữa các máy và chia sẻ danh sách.', style: context.text.bodyLarge),
          const SizedBox(height: Gap.sm),
          Text('Không đăng nhập thì app vẫn chạy đầy đủ, chỉ trên máy này.', style: context.text.bodyMedium),
          const SizedBox(height: Gap.lg),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder()),
          ),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _pass,
            obscureText: _hide,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Mật khẩu',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          if (_error != null) ...[const SizedBox(height: Gap.md), InfoBanner(tone: Tone.error, text: _error!)],
          if (_info != null) ...[const SizedBox(height: Gap.md), InfoBanner(tone: Tone.success, text: _info!)],
          const SizedBox(height: Gap.lg),
          FilledButton(onPressed: _busy ? null : () => _go(false), child: Text(_busy ? 'Đang xử lý…' : 'Đăng nhập')),
          const SizedBox(height: Gap.sm),
          OutlinedButton(onPressed: _busy ? null : () => _go(true), child: const Text('Tạo tài khoản mới')),
          // 5.4: chỉ hiện khi bản app được build kèm Web Client ID của Google.
          if (context.read<AppState>().google.configured) ...[
            const SizedBox(height: Gap.md),
            Row(children: [
              const Expanded(child: Divider()),
              Padding(padding: const EdgeInsets.symmetric(horizontal: Gap.sm), child: Text('hoặc', style: context.text.bodySmall)),
              const Expanded(child: Divider()),
            ]),
            const SizedBox(height: Gap.md),
            OutlinedButton.icon(
              onPressed: _busy ? null : _google,
              icon: const Icon(Icons.account_circle_rounded),
              label: const Text('Tiếp tục với Google'),
            ),
          ],
          const SizedBox(height: Gap.xl),
          const InfoBanner(tone: Tone.info, title: 'Những gì được gửi đi', text: onlinePrivacyText),
        ],
      ),
    );
  }
}

// ---------------- Xung đột ----------------

class ConflictsScreen extends StatefulWidget {
  const ConflictsScreen({super.key});
  @override
  State<ConflictsScreen> createState() => _ConflictsScreenState();
}

class _ConflictsScreenState extends State<ConflictsScreen> {
  List<SyncConflict>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await context.read<AppState>().online!.conflicts();
    if (mounted) setState(() => _items = list);
  }

  Future<void> _pick(SyncConflict c, ConflictChoice choice) async {
    await context.read<AppState>().online!.resolve(c, choice);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: const Text('Sửa ở hai nơi')),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
          ? const StateView(
              kind: StateKind.success,
              title: 'Không còn gì cần chọn',
              message: 'Mọi mục đã thống nhất giữa các máy.',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(Gap.page),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: Gap.lg),
              itemBuilder: (context, i) => ConflictCard(conflict: items[i], onPick: (ch) => _pick(items[i], ch)),
            ),
    );
  }
}

/// Hiện hai bản cạnh nhau (xếp chồng khi màn hẹp) và ba lựa chọn.
class ConflictCard extends StatelessWidget {
  const ConflictCard({super.key, required this.conflict, required this.onPick});
  final SyncConflict conflict;
  final ValueChanged<ConflictChoice> onPick;

  String _describe(Map<String, Object?> m) {
    final parts = <String>[
      '${m['title'] ?? ''}',
      if ('${m['description'] ?? m['content'] ?? ''}'.trim().isNotEmpty) '${m['description'] ?? m['content']}'.trim(),
      if (m['due_at'] is int) 'Hạn: ${formatDateTimeFull(DateTime.fromMillisecondsSinceEpoch(m['due_at'] as int))}',
      if (m['done'] == 1) 'Đã xong',
    ];
    return parts.join('\n');
  }

  @override
  Widget build(BuildContext context) {
    Widget side(String label, Map<String, Object?> m) => Container(
      padding: const EdgeInsets.all(Gap.md),
      decoration: BoxDecoration(
        border: Border.all(color: context.colors.outlineVariant),
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: context.text.labelLarge?.copyWith(color: context.colors.primary)),
          const SizedBox(height: Gap.xs),
          Text(_describe(m), maxLines: 8, overflow: TextOverflow.ellipsis),
        ],
      ),
    );
    final local = side('Trên máy này', conflict.local);
    final remote = side('Từ máy khác', conflict.remote);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gap.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(conflict.tbl == 'notes' ? 'Ghi chú' : 'Việc', style: context.text.labelMedium),
            const SizedBox(height: Gap.sm),
            LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 520
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: local),
                          const SizedBox(width: Gap.sm),
                          Expanded(child: remote),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        local,
                        const SizedBox(height: Gap.sm),
                        remote,
                      ],
                    ),
            ),
            const SizedBox(height: Gap.md),
            Wrap(
              spacing: Gap.sm,
              runSpacing: Gap.sm,
              children: [
                FilledButton(onPressed: () => onPick(ConflictChoice.keepBoth), child: const Text('Giữ cả hai')),
                OutlinedButton(
                  onPressed: () => onPick(ConflictChoice.keepLocal),
                  child: const Text('Giữ bản trên máy'),
                ),
                OutlinedButton(
                  onPressed: () => onPick(ConflictChoice.keepRemote),
                  child: const Text('Giữ bản từ máy khác'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- Danh sách chia sẻ ----------------

Future<void> joinByInvite(BuildContext context, {String? link}) async {
  final svc = context.read<AppState>().online!;
  final messenger = ScaffoldMessenger.of(context);
  final c = TextEditingController(text: link);
  if (link == null) {
    final clip = await Clipboard.getData(Clipboard.kTextPlain);
    if (parseInvite(clip?.text ?? '') != null) c.text = clip!.text!.trim();
  }
  if (!context.mounted) return;
  final text = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Tham gia danh sách'),
      content: TextField(
        controller: c,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Dán link mời',
          helperText: 'Dạng remindert://join/…',
          helperMaxLines: 2,
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Tham gia')),
      ],
    ),
  );
  if (text == null) return;
  try {
    final role = await svc.join(text);
    showMessage(messenger, 'Đã tham gia với quyền "${shareRoleLabels[role]}".');
  } catch (e) {
    showMessage(messenger, onlineErrorText(e), error: true);
  }
}

/// Bảng chia sẻ của một danh sách: thành viên, quyền, link mời, rời danh sách.
Future<void> openShareSheet(BuildContext context, {required int listId, required String listName}) =>
    showModalBottomSheet(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ShareSheet(listId: listId, listName: listName),
    );

class ShareSheet extends StatefulWidget {
  const ShareSheet({super.key, required this.listId, required this.listName});
  final int listId;
  final String listName;
  @override
  State<ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<ShareSheet> {
  List<ListMember>? _members;
  String? _error;
  String? _link;
  bool _busy = false;

  SharedInfo? get _info => context.read<AppState>().sharedLists[widget.listId];

  @override
  void initState() {
    super.initState();
    _loadMembers();
  }

  Future<void> _loadMembers() async {
    final info = _info;
    if (info == null) return setState(() => _members = const []);
    try {
      final m = await context.read<AppState>().online!.members(info.listUid);
      if (mounted) setState(() => _members = m);
    } catch (e) {
      if (mounted) setState(() => _error = onlineErrorText(e));
    }
  }

  Future<String?> _listUid() async {
    final db = await AppDatabase.instance.db;
    final r = await db.query('lists', columns: ['uid'], where: 'id = ?', whereArgs: [widget.listId]);
    return r.isEmpty ? null : r.first['uid'] as String?;
  }

  Future<void> _invite(ShareRole role) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final uid = await _listUid();
      if (uid == null || !mounted) return;
      final link = await context.read<AppState>().online!.invite(uid, role);
      await Clipboard.setData(ClipboardData(text: link));
      _link = link;
      await _loadMembers();
    } catch (e) {
      _error = onlineErrorText(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final info = _info!;
    final owner = info.role == ShareRole.owner;
    final nav = Navigator.of(context);
    final svc = context.read<AppState>().online!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(owner ? 'Ngừng chia sẻ?' : 'Rời danh sách?'),
        content: Text(
          owner
              ? 'Mọi người khác mất quyền vào danh sách này. Họ vẫn giữ một bản sao trên máy của họ. Dữ liệu của bạn giữ nguyên.'
              : 'Bạn giữ một bản sao riêng trên máy này. Dữ liệu của mọi người trong danh sách không bị ảnh hưởng.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(owner ? 'Ngừng chia sẻ' : 'Rời')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await svc.leave(info.listUid, owner: owner);
      nav.pop();
    } catch (e) {
      setState(() => _error = onlineErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final svc = state.online!;
    final info = state.sharedLists[widget.listId];
    final isOwner = info == null || info.role == ShareRole.owner;
    final ready = svc.signedIn && svc.syncOn;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Chia sẻ "${widget.listName}"', style: context.text.titleLarge),
            const SizedBox(height: Gap.md),
            if (!ready)
              InfoBanner(
                tone: Tone.info,
                text: 'Cần đăng nhập và bật đồng bộ để chia sẻ danh sách.',
                action: TextButton(onPressed: () => openOnline(context), child: const Text('Mở tài khoản')),
              )
            else ...[
              if (info != null && !isOwner)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.md),
                  child: InfoBanner(
                    tone: Tone.info,
                    text:
                        'Danh sách của ${info.ownerName.isEmpty ? 'người khác' : info.ownerName}. '
                        'Quyền của bạn: ${shareRoleLabels[info.role]}.',
                  ),
                ),
              if (_members != null && _members!.isNotEmpty) ...[
                Text('Thành viên', style: context.text.titleSmall),
                for (final m in _members!)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_rounded),
                    title: Text(m.name.isEmpty ? '(chưa đặt tên)' : m.name),
                    trailing: isOwner && m.role != ShareRole.owner
                        ? DropdownButton<String>(
                            value: m.role.name,
                            underline: const SizedBox.shrink(),
                            items: const [
                              DropdownMenuItem(value: 'editor', child: Text('Được sửa')),
                              DropdownMenuItem(value: 'viewer', child: Text('Chỉ xem')),
                              DropdownMenuItem(value: 'remove', child: Text('Gỡ khỏi danh sách')),
                            ],
                            onChanged: (v) async {
                              try {
                                if (v == 'remove') {
                                  await svc.removeMember(info!.listUid, m.userId);
                                } else {
                                  await svc.setRole(info!.listUid, m.userId, roleFrom(v));
                                }
                                await _loadMembers();
                              } catch (e) {
                                setState(() => _error = onlineErrorText(e));
                              }
                            },
                          )
                        : Text(shareRoleLabels[m.role]!),
                  ),
                const SizedBox(height: Gap.md),
              ],
              if (isOwner) ...[
                Text('Mời thêm người', style: context.text.titleSmall),
                const SizedBox(height: Gap.sm),
                Wrap(
                  spacing: Gap.sm,
                  runSpacing: Gap.sm,
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : () => _invite(ShareRole.editor),
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('Link mời: Được sửa'),
                    ),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _invite(ShareRole.viewer),
                      icon: const Icon(Icons.link_rounded),
                      label: const Text('Link mời: Chỉ xem'),
                    ),
                  ],
                ),
                if (_link != null) ...[
                  const SizedBox(height: Gap.md),
                  InfoBanner(
                    tone: Tone.success,
                    title: 'Đã chép link vào bộ nhớ tạm',
                    text:
                        '$_link\nGửi link này cho người cần mời. Họ mở app, vào Tài khoản và đồng bộ, '
                        'chọn "Tham gia danh sách bằng link mời". Link dùng được 7 ngày.',
                  ),
                ],
              ],
              if (info != null) ...[
                const SizedBox(height: Gap.md),
                TextButton.icon(
                  onPressed: _leave,
                  icon: const Icon(Icons.exit_to_app_rounded),
                  label: Text(isOwner ? 'Ngừng chia sẻ' : 'Rời danh sách'),
                ),
              ],
            ],
            if (_error != null) ...[const SizedBox(height: Gap.md), InfoBanner(tone: Tone.error, text: _error!)],
          ],
        ),
      ),
    );
  }
}
