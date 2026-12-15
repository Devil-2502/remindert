import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../ui/theme.dart' show AppThemeX;

import '../app_state.dart';
import '../data/auto_backup.dart';
import '../data/backup_crypto.dart';
import '../data/backup_format.dart';
import '../data/database.dart';
import 'feedback.dart';
import 'format.dart';

/// Ghi toàn bộ dữ liệu ra một file .json do người dùng chọn chỗ lưu.
Future<void> exportBackup(BuildContext context) async {
  final state = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  try {
    final data = await state.exportData();
    final out = await state.sealForOutside(data);
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}_${two(now.hour)}${two(now.minute)}';
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Lưu file sao lưu',
      fileName: 'ReminderT_$stamp.json',
      mimeType: 'application/json',
      bytes: utf8.encode(state.backupPasswordOn ? jsonEncode(out) : const JsonEncoder.withIndent('  ').convert(out)),
    );
    if (uri != null) {
      await state.markBackedUp();
      final skipped = (data['task_attachment_skipped'] as int?) ?? 0;
      showMessage(
          messenger,
          'Đã sao lưu ${state.tasks.length} việc và ${state.notes.length} ghi chú'
          '${state.backupPasswordOn ? ' (đã khoá bằng mật khẩu).' : '.'}'
          '${skipped > 0 ? ' $skipped tệp đính kèm lớn không nằm trong file (giới hạn 50 MB), tệp vẫn còn trên máy.' : ''}');
    } else {
      showMessage(messenger, 'Chưa sao lưu vì bạn đã đóng hộp chọn nơi lưu.');
    }
  } catch (e) {
    showMessage(messenger, friendlyError('sao lưu', e), error: true);
  }
}

/// Đọc và kiểm tra nội dung file sao lưu. Trả về dữ liệu và tóm tắt, hoặc
/// ném [BackupFormatException] với lời giải thích.
(Map<String, dynamic>, BackupSummary) parseBackup(List<int> bytes) => checkBackup(decodeBackupBytes(bytes));

/// Đọc JSON từ file (bản thường, bản mã hoá, hoặc bản nén gzip từ Drive).
Object? decodeBackupBytes(List<int> bytes) {
  try {
    final raw = bytes.length > 2 && bytes[0] == 0x1f && bytes[1] == 0x8b ? gzip.decode(bytes) : bytes;
    return jsonDecode(utf8.decode(raw));
  } catch (_) {
    throw const BackupFormatException('File không đọc được hoặc không phải định dạng JSON.');
  }
}

(Map<String, dynamic>, BackupSummary) checkBackup(Object? decoded) {
  final summary = validateBackup(decoded, currentVersion: AppDatabase.version);
  return (decoded as Map<String, dynamic>, summary);
}

/// Luồng khôi phục: chọn file → kiểm tra → xem ngày sao lưu và số lượng →
/// xác nhận thay thế → tạo bản dự phòng → khôi phục → đặt lại lời nhắc.
Future<void> importBackup(BuildContext context, {List<int>? fromBytes}) async {
  final state = context.read<AppState>();
  final List<int> bytes;
  try {
    if (fromBytes != null) {
      bytes = fromBytes;
    } else {
      final files = await FilePicker.pickFiles(dialogTitle: 'Chọn file sao lưu ReminderT');
      if (files.isEmpty) return;
      bytes = await files.first.readAsBytes();
    }
  } catch (e) {
    if (context.mounted) await _result(context, ok: false, title: 'Không mở được file', body: friendlyError('mở file', e));
    return;
  }
  if (!context.mounted) return;

  final Map<String, dynamic> data;
  final BackupSummary s;
  try {
    var decoded = decodeBackupBytes(bytes);
    if (BackupCrypto.isEncrypted(decoded)) {
      decoded = await unlockBackup(context, decoded as Map);
      if (decoded == null || !context.mounted) return;
    }
    (data, s) = checkBackup(decoded);
  } on BackupFormatException catch (e) {
    await _result(context,
        ok: false, title: 'File sao lưu không hợp lệ', body: '${e.message}\n\nDữ liệu hiện tại không bị thay đổi.');
    return;
  }
  if (!context.mounted) return;

  final confirm = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: const Icon(Icons.restore_rounded),
      title: const Text('Thay thế bằng bản sao lưu này?'),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('Ngày sao lưu: ${s.exportedAt == null ? 'không rõ' : formatDateTimeFull(s.exportedAt!.toLocal())}'),
          const SizedBox(height: 8),
          Text('Trong file: ${s.tasks} việc (${s.openTasks} chưa xong), ${s.subtasks} mục checklist, '
              '${s.notes} ghi chú, ${s.tags} nhãn, ${s.habits} thói quen (${s.habitLogs} ngày đã ghi), '
              '${s.focusSessions} phiên tập trung, ${s.templates} mẫu việc.'),
          if (s.version < 5) ...[
            const SizedBox(height: 8),
            const Text('File này từ phiên bản cũ nên chưa có thói quen, lịch sử tập trung và mẫu việc; '
                'các dữ liệu đó hiện có trên máy sẽ được thay bằng trống.'),
          ],
          const SizedBox(height: 12),
          Text(
            'Toàn bộ ${state.tasks.length + state.trash.length} việc (kể cả thùng rác), ${state.notes.length} ghi chú, '
            '${state.habits.length} thói quen và lịch sử tập trung hiện có sẽ bị thay thế. '
            'Trước khi thay, app tạo một bản dự phòng trong máy; nếu không tạo được, app sẽ dừng.',
            style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontWeight: FontWeight.w600),
          ),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Thay thế dữ liệu'),
        ),
      ],
    ),
  );
  if (confirm != true || !context.mounted) return;

  // Chặn thao tác khác trong lúc khôi phục.
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 20),
          Expanded(child: Text('Đang khôi phục…')),
        ]),
      ),
    ),
  );
  final nav = Navigator.of(context, rootNavigator: true);
  try {
    final r = await state.restore(data);
    nav.pop();
    if (!context.mounted) return;
    final remind = r.reminderFailed == 0
        ? 'Đã đặt lại lời nhắc cho các việc chưa xong.'
        : 'Dữ liệu đã khôi phục xong, nhưng ${r.reminderFailed} việc chưa đặt lại được lời nhắc. '
            'Kiểm tra quyền thông báo rồi bấm "Đặt lại tất cả lời nhắc".';
    await _result(context,
        ok: r.reminderFailed == 0,
        title: 'Đã khôi phục dữ liệu',
        body: 'Đã khôi phục ${r.tasks} việc, ${r.notes} ghi chú và ${r.habits} thói quen.\n\n$remind\n\n'
            'Bản dự phòng dữ liệu cũ được lưu trong máy.');
  } on SafetyBackupException catch (e) {
    nav.pop();
    debugPrint('Không tạo được bản dự phòng: ${e.cause}');
    if (context.mounted) {
      await _result(context,
          ok: false,
          title: 'Chưa khôi phục',
          body: 'Không tạo được bản dự phòng cho dữ liệu hiện tại (có thể bộ nhớ máy đã đầy), nên app dừng lại '
              'để tránh mất dữ liệu. Dữ liệu hiện tại không bị thay đổi.');
    }
  } catch (e) {
    nav.pop();
    if (context.mounted) {
      await _result(context,
          ok: false,
          title: 'Khôi phục không thành công',
          body: '${friendlyError('khôi phục dữ liệu', e)}\n\nDữ liệu hiện tại không bị thay đổi.');
    }
  }
}

Future<void> _result(BuildContext context, {required bool ok, required String title, required String body}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      icon: Icon(ok ? Icons.check_circle_outline_rounded : Icons.error_outline_rounded,
          color: ok ? null : Theme.of(ctx).colorScheme.error),
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
    ),
  );
}


/// Xuất CSV (mở bằng Excel / Google Sheets).
Future<void> exportCsv(BuildContext context) async {
  final state = context.read<AppState>();
  final messenger = ScaffoldMessenger.of(context);
  final kind = await showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        const ListTile(title: Text('Xuất CSV'), subtitle: Text('Ghi chú bí mật không được xuất.')),
        ListTile(
          leading: const Icon(Icons.task_alt_rounded),
          title: Text('Việc (${state.tasks.length + state.trash.length})'),
          onTap: () => Navigator.pop(ctx, 'tasks'),
        ),
        ListTile(
          leading: const Icon(Icons.sticky_note_2_outlined),
          title: Text('Ghi chú (${state.notes.where((n) => !n.secret).length})'),
          onTap: () => Navigator.pop(ctx, 'notes'),
        ),
      ]),
    ),
  );
  if (kind == null) return;
  try {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${now.year}${two(now.month)}${two(now.day)}';
    final csv = kind == 'tasks' ? tasksCsv([...state.tasks, ...state.trash], state.lists) : notesCsv(state.notes);
    final uri = await FilePicker.saveFile(
      dialogTitle: 'Lưu file CSV',
      fileName: 'ReminderT_${kind == 'tasks' ? 'viec' : 'ghi_chu'}_$stamp.csv',
      mimeType: 'text/csv',
      bytes: utf8.encode(csv),
    );
    showMessage(messenger, uri == null ? 'Chưa xuất vì bạn đã đóng hộp chọn nơi lưu.' : 'Đã xuất file CSV.');
  } catch (e) {
    showMessage(messenger, friendlyError('xuất CSV', e), error: true);
  }
}

/// Danh sách bản sao lưu tự động: khôi phục, lưu ra ngoài, sao lưu ngay.
Future<void> showAutoBackups(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AutoBackupSheet(),
    );

class _AutoBackupSheet extends StatefulWidget {
  const _AutoBackupSheet();
  @override
  State<_AutoBackupSheet> createState() => _AutoBackupSheetState();
}

class _AutoBackupSheetState extends State<_AutoBackupSheet> {
  late Future<List<AutoBackupFile>> _files = context.read<AppState>().autoBackups();
  bool _busy = false;

  Future<void> _now() async {
    setState(() => _busy = true);
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final ok = await state.maybeAutoBackup(force: true);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _files = state.autoBackups();
    });
    showMessage(messenger, ok ? 'Đã sao lưu.' : (state.autoBackupError ?? 'Sao lưu không thành công.'), error: !ok);
  }

  Future<void> _saveOut(AutoBackupFile f) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uri = await FilePicker.saveFile(
        dialogTitle: 'Lưu bản sao lưu ra ngoài',
        fileName: f.path.split(Platform.pathSeparator).last,
        mimeType: 'application/json',
        bytes: await _outsideBytes(f),
      );
      if (uri != null) showMessage(messenger, 'Đã lưu bản sao lưu ra ngoài.');
    } catch (e) {
      showMessage(messenger, friendlyError('lưu file', e), error: true);
    }
  }

  Future<Uint8List> _outsideBytes(AutoBackupFile f) async {
    final state = context.read<AppState>();
    final bytes = await File(f.path).readAsBytes();
    if (!state.backupPasswordOn) return bytes;
    final plain = (jsonDecode(utf8.decode(bytes)) as Map).cast<String, Object?>();
    return Uint8List.fromList(utf8.encode(jsonEncode(await state.sealForOutside(plain))));
  }

  Future<void> _restore(AutoBackupFile f) async {
    final nav = Navigator.of(context);
    final root = nav.context;
    List<int> bytes;
    try {
      bytes = await File(f.path).readAsBytes();
    } catch (e) {
      if (mounted) showMessage(ScaffoldMessenger.of(context), friendlyError('mở bản sao lưu', e), error: true);
      return;
    }
    nav.pop();
    if (root.mounted) await importBackup(root, fromBytes: bytes);
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Bản sao lưu tự động', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text('Giữ $autoBackupKeep bản gần nhất trong bộ nhớ riêng của app. Gỡ app sẽ mất các bản này, '
              'nên thỉnh thoảng hãy lưu một bản ra ngoài (Google Drive, máy tính…).'),
          const SizedBox(height: 8),
          FutureBuilder<List<AutoBackupFile>>(
            future: _files,
            builder: (context, snap) {
              if (snap.hasError) return Text(friendlyError('đọc danh sách sao lưu', snap.error!));
              if (!snap.hasData) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
              final files = snap.data!;
              if (files.isEmpty) return const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text('Chưa có bản nào.'));
              return Column(children: [
                for (final f in files)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.inventory_2_outlined),
                    title: Text(formatDateTimeFull(f.at)),
                    subtitle: Text('${(f.bytes / 1024).ceil()} KB'),
                    trailing: PopupMenuButton<String>(
                      tooltip: 'Thao tác với bản ${formatDateTimeFull(f.at)}',
                      onSelected: (v) => v == 'restore' ? _restore(f) : _saveOut(f),
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'restore', child: Text('Khôi phục bản này…')),
                        PopupMenuItem(value: 'save', child: Text('Lưu ra ngoài…')),
                      ],
                    ),
                  ),
              ]);
            },
          ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _busy ? null : _now,
            icon: const Icon(Icons.backup_outlined),
            label: Text(_busy ? 'Đang sao lưu…' : 'Sao lưu ngay'),
          ),
        ]),
      ),
    );
  }
}


// ---- 5.5: Mật khẩu cho file sao lưu ----

/// Mở bản sao lưu mã hoá: thử khoá đang cất trên máy, không được thì hỏi mật
/// khẩu (cho thử lại khi sai). Trả về null nếu người dùng huỷ.
Future<Map<String, dynamic>?> unlockBackup(BuildContext context, Map wrapper) async {
  final saved = await context.read<AppState>().openWithSavedKey(wrapper);
  if (saved != null) return saved;
  var wrong = false;
  while (true) {
    if (!context.mounted) return null;
    final pw = await askBackupPassword(context, wrong: wrong);
    if (pw == null) return null;
    try {
      return await BackupCrypto.open(wrapper, pw);
    } on WrongBackupPassword {
      wrong = true;
    }
  }
}

/// Hộp nhập mật khẩu để mở một file sao lưu.
Future<String?> askBackupPassword(BuildContext context, {bool wrong = false}) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) {
      var hide = true;
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          icon: const Icon(Icons.lock_rounded),
          title: const Text('File sao lưu có mật khẩu'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Nhập mật khẩu đã đặt lúc sao lưu để mở file này.'),
            const SizedBox(height: 12),
            TextField(
              controller: ctl,
              autofocus: true,
              obscureText: hide,
              decoration: InputDecoration(
                labelText: 'Mật khẩu',
                errorText: wrong ? 'Mật khẩu không đúng. Thử lại.' : null,
                suffixIcon: IconButton(
                  tooltip: hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                  icon: Icon(hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => hide = !hide),
                ),
              ),
              onSubmitted: (v) => Navigator.pop(ctx, v),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
            FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Mở file')),
          ],
        ),
      );
    },
  );
}

/// Đặt, đổi hoặc bỏ mật khẩu cho bản sao lưu ra ngoài máy.
Future<void> showBackupPasswordSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _BackupPasswordSheet(),
    );

class _BackupPasswordSheet extends StatefulWidget {
  const _BackupPasswordSheet();
  @override
  State<_BackupPasswordSheet> createState() => _BackupPasswordSheetState();
}

class _BackupPasswordSheetState extends State<_BackupPasswordSheet> {
  final _pw = TextEditingController();
  final _again = TextEditingController();
  bool _hide = true;
  bool _busy = false;
  bool _understood = false;
  String? _error;

  @override
  void dispose() {
    _pw.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final err = BackupCrypto.checkPassword(_pw.text) ?? (_pw.text != _again.text ? 'Hai lần nhập chưa giống nhau.' : null);
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    try {
      await state.setBackupPassword(_pw.text);
      nav.pop();
      showMessage(messenger, 'Đã đặt mật khẩu. Các bản sao lưu ra ngoài máy từ giờ sẽ được khoá.');
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError('lưu mật khẩu', e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _remove() async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await state.clearBackupPassword();
    nav.pop();
    showMessage(messenger, 'Đã bỏ mật khẩu. Các file đã khoá trước đây vẫn cần mật khẩu cũ để mở.');
  }

  @override
  Widget build(BuildContext context) {
    final on = context.watch<AppState>().backupPasswordOn;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          Text(on ? 'Đổi mật khẩu sao lưu' : 'Đặt mật khẩu cho bản sao lưu', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text('File sao lưu bạn lưu ra ngoài, bản chép ra thư mục và bản trên Google Drive sẽ được mã hoá. '
              'Ai lấy được file cũng không đọc được nếu không có mật khẩu. Trên máy này app tự mở, không phải gõ lại.'),
          const SizedBox(height: 12),
          TextField(
            controller: _pw,
            obscureText: _hide,
            decoration: InputDecoration(
              labelText: on ? 'Mật khẩu mới' : 'Mật khẩu',
              helperText: 'Ít nhất $backupPasswordMin ký tự',
              suffixIcon: IconButton(
                tooltip: _hide ? 'Hiện mật khẩu' : 'Ẩn mật khẩu',
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: () => setState(() => _hide = !_hide),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _again,
            obscureText: _hide,
            decoration: InputDecoration(labelText: 'Nhập lại', errorText: _error),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _understood,
            onChanged: (v) => setState(() => _understood = v ?? false),
            title: Text('Mình hiểu: quên mật khẩu thì không mở được các file đã khoá, kể cả nhà phát triển cũng không mở được.',
                style: TextStyle(color: scheme.error)),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy || !_understood ? null : _save,
            child: Text(_busy ? 'Đang lưu…' : (on ? 'Đổi mật khẩu' : 'Đặt mật khẩu')),
          ),
          if (on) ...[
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _busy ? null : _remove, child: const Text('Bỏ mật khẩu')),
          ],
        ]),
      ),
    );
  }
}
