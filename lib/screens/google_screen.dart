import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/backup_crypto.dart';
import '../data/platform_bridge.dart';
import '../google/drive_backup.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'backup.dart' show unlockBackup;
import 'feedback.dart';
import 'format.dart';

Future<void> openGoogleScreen(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const GoogleScreen()));

/// 5.4: Tài khoản Google: đăng nhập, sao lưu / khôi phục qua Google Drive, và
/// đưa việc sang lịch trên máy (tự đồng bộ lên Google Calendar).
class GoogleScreen extends StatefulWidget {
  const GoogleScreen({super.key});

  @override
  State<GoogleScreen> createState() => _GoogleScreenState();
}

class _GoogleScreenState extends State<GoogleScreen> {
  bool _busy = false;
  List<DriveFile>? _files;
  String? _listError;

  Future<void> _run(Future<void> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) showMessage(ScaffoldMessenger.of(context), '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn() => _run(() async {
        await context.read<AppState>().googleSignIn();
        if (mounted) showMessage(ScaffoldMessenger.of(context), 'Đã liên kết tài khoản Google.');
      });

  Future<void> _backupNow() => _run(() async {
        final state = context.read<AppState>();
        final ok = await state.maybeDriveBackup(force: true);
        if (!mounted) return;
        showMessage(ScaffoldMessenger.of(context), ok ? 'Đã sao lưu lên Google Drive.' : (state.driveError ?? 'Sao lưu không thành công.'),
            error: !ok);
        if (ok && _files != null) await _loadList();
      });

  Future<void> _loadList() async {
    try {
      final f = await context.read<AppState>().driveBackups();
      if (mounted) setState(() => (_files = f, _listError = null));
    } catch (e) {
      if (mounted) setState(() => _listError = '$e');
    }
  }

  Future<void> _restore(DriveFile f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Khôi phục bản này?'),
        content: Text(
          'Dữ liệu trên máy sẽ được thay bằng bản sao lưu lúc ${formatDateTimeFull(f.modified)}. '
          'App lưu một bản dự phòng dữ liệu hiện tại trong máy trước khi thay.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Khôi phục')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() async {
      final state = context.read<AppState>();
      var data = await state.downloadDrive(f);
      if (BackupCrypto.isEncrypted(data)) {
        if (!mounted) return;
        final opened = await unlockBackup(context, data);
        if (opened == null) return;
        data = opened;
      }
      final r = await state.restore(data);
      if (mounted) {
        showMessage(ScaffoldMessenger.of(context), 'Đã khôi phục ${r.tasks} việc, ${r.notes} ghi chú, ${r.habits} thói quen.');
      }
    });
  }

  Future<void> _signOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Bỏ liên kết Google?'),
        content: const Text('App dừng sao lưu lên Drive. Các bản đã sao lưu vẫn nằm trên Drive của bạn, liên kết lại là thấy.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Huỷ')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Bỏ liên kết')),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _run(() => context.read<AppState>().googleSignOut());
      setState(() => _files = null);
    }
  }

  Future<void> _toggleCalendar(bool on) => _run(() async {
        final state = context.read<AppState>();
        if (!on) {
          await state.disableCalendarExport();
          return;
        }
        final bridge = PlatformBridge.instance;
        if (!await bridge.requestCalendarWrite()) {
          if (mounted) showMessage(ScaffoldMessenger.of(context), 'Cần quyền Lịch để ghi việc vào lịch.', error: true);
          return;
        }
        final cals = await bridge.calendarList() ?? const [];
        if (!mounted) return;
        if (cals.isEmpty) {
          showMessage(ScaffoldMessenger.of(context), 'Máy chưa có lịch nào ghi được. Thêm tài khoản Google vào máy trước.', error: true);
          return;
        }
        final pick = cals.length == 1 ? cals.first : await _pickCalendar(cals);
        if (pick == null) return;
        await state.enableCalendarExport(pick);
        if (mounted) showMessage(ScaffoldMessenger.of(context), 'Việc có hạn sẽ hiện trong lịch "${pick.name}".');
      });

  Future<WritableCalendar?> _pickCalendar(List<WritableCalendar> cals) => showModalBottomSheet<WritableCalendar>(
        context: context,
        sheetAnimationStyle: context.sheetMotion,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(shrinkWrap: true, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
              child: Text('Ghi việc vào lịch nào?', style: c.text.titleLarge),
            ),
            for (final cal in cals)
              ListTile(
                leading: CircleAvatar(radius: 10, backgroundColor: cal.color == null ? c.colors.primary : Color(cal.color!)),
                title: Text(cal.name),
                subtitle: Text(cal.google ? 'Google · ${cal.account}' : cal.account),
                onTap: () => Navigator.pop(c, cal),
              ),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.googleUser;
    final subtle = context.text.bodySmall?.copyWith(color: context.status.subtle);
    return Scaffold(
      appBar: AppBar(title: const Text('Google')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.fabClearance),
        children: [
          Group(title: 'Tài khoản Google', icon: Icons.account_circle_rounded, color: const Color(0xFF1A73E8), children: [
            if (!state.googleAvailable)
              const Padding(
                padding: EdgeInsets.all(Gap.md),
                child: InfoBanner(
                  tone: Tone.info,
                  icon: Icons.info_outline_rounded,
                  text: 'Bản app này chưa được cấu hình đăng nhập Google (cần mã Client ID khi build, xem docs/GOOGLE.md). '
                      'Phần "Đưa việc sang lịch" bên dưới vẫn dùng được.',
                ),
              )
            else if (user == null)
              Padding(
                padding: const EdgeInsets.all(Gap.md),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Liên kết để tự sao lưu lên Google Drive và lấy lại dữ liệu khi đổi máy.', style: context.text.bodyMedium),
                  const SizedBox(height: Gap.xs),
                  Text('App chỉ xin quyền thư mục riêng của app trên Drive: không thấy và không đọc được tệp khác của bạn.',
                      style: subtle),
                  const SizedBox(height: Gap.md),
                  FilledButton.icon(
                    onPressed: _busy ? null : _signIn,
                    icon: const Icon(Icons.login_rounded),
                    label: const Text('Đăng nhập bằng Google'),
                  ),
                ]),
              )
            else ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, Gap.xs),
                child: Row(children: [
                  CircleAvatar(child: Text(user.email.substring(0, 1).toUpperCase())),
                  const SizedBox(width: Gap.md),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (user.name != null) Text(user.name!, style: context.text.titleMedium),
                      Text(user.email, style: subtle),
                    ]),
                  ),
                ]),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsets.only(right: Gap.sm, bottom: Gap.xs),
                  child: TextButton(onPressed: _busy ? null : _signOut, child: const Text('Bỏ liên kết')),
                ),
              ),
            ],
          ]),
          if (user != null)
            Group(title: 'Sao lưu Google Drive', icon: Icons.cloud_upload_rounded, color: const Color(0xFF188038), children: [
              // 5.4.1: đã liên kết nhưng chưa cho phép Drive: nói rõ và cho một nút bấm.
              if (state.driveNeedsConsent)
                Padding(
                  padding: const EdgeInsets.fromLTRB(Gap.md, Gap.md, Gap.md, 0),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    InfoBanner(
                      tone: Tone.warning,
                      icon: Icons.lock_open_rounded,
                      text: 'Sao lưu Drive đang tạm dừng vì Google chưa cho phép app lưu vào Drive của bạn.',
                    ),
                    const SizedBox(height: Gap.sm),
                    FilledButton.icon(
                      onPressed: _busy || state.driveBusy ? null : _backupNow,
                      icon: const Icon(Icons.cloud_done_rounded),
                      label: const Text('Cho phép lưu vào Drive'),
                    ),
                  ]),
                ),
              SwitchListTile(
                title: const Text('Tự sao lưu mỗi ngày'),
                subtitle: Text('Khi mở app, nếu đã hơn một ngày. Giữ 7 bản gần nhất.', style: subtle),
                value: state.driveAuto,
                onChanged: state.setDriveAuto,
              ),
              const Divider(indent: 16),
              ListTile(
                leading: state.driveBusy
                    ? const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Icon(Icons.backup_rounded),
                title: const Text('Sao lưu ngay'),
                subtitle: Text(
                  state.driveError ??
                      (state.driveLastAt == null
                          ? 'Chưa sao lưu lần nào'
                          : 'Lần gần nhất: ${formatDateTimeFull(state.driveLastAt!)}'
                              '${state.driveSkipped > 0 ? '. ${state.driveSkipped} tệp đính kèm lớn không được tải lên (giới hạn 50 MB)' : ''}'),
                  style: state.driveError == null ? subtle : subtle?.copyWith(color: context.colors.error),
                ),
                onTap: _busy || state.driveBusy ? null : _backupNow,
              ),
              const Divider(indent: 16),
              ListTile(
                leading: const Icon(Icons.restore_rounded),
                title: const Text('Khôi phục từ Drive'),
                subtitle: Text(_files == null ? 'Xem các bản đã sao lưu' : '${_files!.length} bản', style: subtle),
                onTap: _busy ? null : () => _run(_loadList),
              ),
              if (_listError != null)
                Padding(
                  padding: const EdgeInsets.all(Gap.md),
                  child: InfoBanner(tone: Tone.error, icon: Icons.error_outline_rounded, text: _listError!),
                ),
              if (_files != null && _files!.isEmpty)
                Padding(padding: const EdgeInsets.all(Gap.md), child: Text('Chưa có bản nào trên Drive.', style: subtle)),
              for (final f in _files ?? const <DriveFile>[])
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: Text(formatDateTimeFull(f.modified)),
                  subtitle: Text('${(f.size / 1024).ceil()} KB · chạm để khôi phục', style: subtle),
                  onTap: _busy ? null : () => _restore(f),
                ),
            ]),
          Group(title: 'Đưa việc sang lịch', icon: Icons.event_available_rounded, color: const Color(0xFF1A73E8), children: [
            SwitchListTile(
              title: const Text('Hiện việc trong Google Calendar'),
              subtitle: Text(
                state.calendarExportOn
                    ? 'Đang ghi vào "${state.calendarExportName}" · ${state.calendarExportCount} việc'
                    : 'Việc có hạn trong 60 ngày tới được ghi vào lịch của máy, lịch này tự đồng bộ lên Google Calendar. '
                        'Xong hoặc xoá việc thì sự kiện cũng mất.',
                style: subtle,
              ),
              value: state.calendarExportOn,
              onChanged: _busy ? null : _toggleCalendar,
            ),
            if (state.calendarExportError != null)
              Padding(
                padding: const EdgeInsets.all(Gap.md),
                child: InfoBanner(tone: Tone.warning, icon: Icons.warning_amber_rounded, text: state.calendarExportError!),
              ),
            if (state.calendarExportOn)
              ListTile(
                leading: const Icon(Icons.sync_rounded),
                title: const Text('Ghi lại ngay'),
                onTap: _busy ? null : () => _run(state.syncCalendarExport),
              ),
          ]),
        ],
      ),
    );
  }
}
