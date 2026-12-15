import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/companion_models.dart';
import '../data/lock.dart';
import '../ui/cat.dart' show CatMood, petPainter;
import '../ui/panda.dart' show defaultPanda;
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';

/// Bàn phím số nhập PIN. Mỗi phím ≥ 56 × 56, có nhãn cho trình đọc màn hình.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.onSubmit, this.title = 'Nhập mã PIN', this.subtitle, this.error, this.busy = false, this.extra});
  final Future<void> Function(String pin) onSubmit;
  final String title;
  final String? subtitle;
  final String? error;
  final bool busy;
  final Widget? extra; // Ví dụ nút vân tay.

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';

  void _tap(String d) {
    if (widget.busy || _pin.length >= 6) return;
    setState(() => _pin += d);
  }

  Future<void> _ok() async {
    if (_pin.length < 4 || widget.busy) return;
    final p = _pin;
    setState(() => _pin = '');
    await widget.onSubmit(p);
  }

  @override
  Widget build(BuildContext context) {
    Widget key(String label, {VoidCallback? onTap, Widget? child, String? semantics}) => Padding(
          padding: const EdgeInsets.all(6),
          child: Semantics(
            button: true,
            label: semantics ?? label,
            excludeSemantics: true,
            child: SizedBox(
              width: 72,
              height: 60,
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(padding: EdgeInsets.zero, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg))),
                onPressed: onTap,
                child: child ?? Text(label, style: context.text.titleLarge),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Text(widget.title, style: context.text.titleLarge, textAlign: TextAlign.center),
      if (widget.subtitle != null)
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs),
          child: Text(widget.subtitle!, textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
        ),
      const SizedBox(height: Gap.md),
      Semantics(
        label: 'Đã nhập ${_pin.length} chữ số',
        liveRegion: true,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < 6; i++)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 6),
              width: 14,
              height: 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < _pin.length ? context.colors.primary : Colors.transparent,
                border: Border.all(color: i < 4 || i < _pin.length ? context.colors.primary : context.colors.outlineVariant, width: 2),
              ),
            ),
        ]),
      ),
      SizedBox(
        height: 44,
        child: Center(
          child: widget.busy
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
              : Text(widget.error ?? '', textAlign: TextAlign.center, style: context.text.bodyMedium?.copyWith(color: context.colors.error)),
        ),
      ),
      for (final row in const [['1', '2', '3'], ['4', '5', '6'], ['7', '8', '9']])
        Row(mainAxisSize: MainAxisSize.min, children: [for (final d in row) key(d, onTap: () => _tap(d))]),
      Row(mainAxisSize: MainAxisSize.min, children: [
        key('xoá', semantics: 'Xoá chữ số cuối', onTap: _pin.isEmpty ? null : () => setState(() => _pin = _pin.substring(0, _pin.length - 1)),
            child: const Icon(Icons.backspace_outlined)),
        key('0', onTap: () => _tap('0')),
        key('ok', semantics: 'Xác nhận', onTap: _pin.length >= 4 ? _ok : null, child: const Icon(Icons.check_rounded)),
      ]),
      if (widget.extra != null) Padding(padding: const EdgeInsets.only(top: Gap.sm), child: widget.extra!),
    ]);
  }
}

/// Màn khoá che toàn app khi bật "Khoá app".
class LockGate extends StatefulWidget {
  const LockGate({super.key, required this.child});
  final Widget child;
  @override
  State<LockGate> createState() => _LockGateState();
}

class _LockGateState extends State<LockGate> {
  late final AppLifecycleListener _life;
  bool _triedBio = false;

  @override
  void initState() {
    super.initState();
    final lock = context.read<AppState>().lock;
    _life = AppLifecycleListener(
      onHide: lock.onPaused,
      onShow: () {
        lock.onResumed();
        _triedBio = false;
      },
    );
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppState>().lock;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) {
        if (!lock.showLockScreen) return widget.child;
        if (!_triedBio && lock.biometric && lock.biometricAvailable) {
          _triedBio = true;
          WidgetsBinding.instance.addPostFrameCallback((_) => lock.unlockWithBiometric());
        }
        // Nội dung app giữ nguyên trạng thái nhưng bị ẩn hẳn (không vẽ, không
        // đọc được bằng trình đọc màn hình) cho tới khi mở khoá.
        return Stack(children: [
          Offstage(child: TickerMode(enabled: false, child: widget.child)),
          Navigator(onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => const UnlockScreen())),
        ]);
      },
    );
  }
}

class UnlockScreen extends StatefulWidget {
  const UnlockScreen({super.key, this.popOnSuccess = false});
  final bool popOnSuccess;
  @override
  State<UnlockScreen> createState() => _UnlockScreenState();
}

class _UnlockScreenState extends State<UnlockScreen> {
  String? _error;
  bool _busy = false;
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _submit(String pin) async {
    final lock = context.read<AppState>().lock;
    final nav = Navigator.of(context);
    setState(() => _busy = true);
    final ok = await lock.unlockWithPin(pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = ok ? null : _wrongText(lock);
    });
    if (!ok && lock.waitLeft != null) {
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        if (lock.waitLeft == null) {
          t.cancel();
          setState(() => _error = null);
        } else {
          setState(() => _error = _wrongText(lock));
        }
      });
    }
    if (ok && widget.popOnSuccess) nav.pop(true);
  }

  String _wrongText(LockController lock) {
    final w = lock.waitLeft;
    if (w != null) return 'Sai nhiều lần. Thử lại sau ${w.inSeconds + 1} giây.';
    return 'Mã PIN chưa đúng (${lock.fails} lần).';
  }

  @override
  Widget build(BuildContext context) {
    final lock = context.watch<AppState>().lock;
    final pet = context.select<AppState, Pet?>((s) => s.pet);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(Gap.page),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 96,
                  child: CustomPaint(
                    painter: petPainter(pet ?? defaultPanda(DateTime(2026)), CatMood.sleep),
                  ),
                ),
              ),
              const SizedBox(height: Gap.sm),
              PinPad(
                title: 'ReminderT đang khoá',
                subtitle: 'Nhập mã PIN để mở',
                error: _error,
                busy: _busy || lock.waitLeft != null,
                onSubmit: _submit,
                extra: lock.biometric && lock.biometricAvailable
                    ? TextButton.icon(
                        onPressed: () async {
                          final ok = await lock.unlockWithBiometric();
                          if (ok && widget.popOnSuccess && context.mounted) Navigator.pop(context, true);
                        },
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Dùng vân tay hoặc khuôn mặt'),
                      )
                    : null,
              ),
              const SizedBox(height: Gap.md),
              TextButton(onPressed: () => forgotPin(context), child: const Text('Quên mã PIN?')),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Mở khoá (nếu cần) trước khi xem ghi chú bí mật. Trả về true nếu đã mở.
Future<bool> ensureUnlocked(BuildContext context) async {
  final lock = context.read<AppState>().lock;
  if (lock.unlocked) return true;
  if (!lock.hasPin) return false;
  if (lock.biometric && lock.biometricAvailable && await lock.unlockWithBiometric()) return true;
  if (!context.mounted) return false;
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => const UnlockScreen(popOnSuccess: true)),
  );
  return ok == true;
}

/// Quên PIN: giải thích hậu quả, không có cửa hậu.
Future<void> forgotPin(BuildContext context) async {
  final state = context.read<AppState>();
  final secrets = state.notes.where((n) => n.secret).length;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final go = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Quên mã PIN'),
      content: Text(
        'ReminderT không lưu mã PIN và không có cách nào mở ghi chú bí mật khi thiếu PIN. '
        'Bạn có thể đặt lại khoá, nhưng ${secrets == 0 ? 'mọi ghi chú bí mật' : '$secrets ghi chú bí mật'} sẽ bị xoá vĩnh viễn. '
        'Việc, ghi chú thường, thú cưng và Hạt nắng không bị ảnh hưởng.\n\n'
        'Nếu bạn có file sao lưu, các ghi chú bí mật trong đó vẫn cần đúng PIN cũ.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Thử nhớ lại')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ctx.colors.error, foregroundColor: ctx.colors.onError),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Xoá khoá và ghi chú bí mật'),
        ),
      ],
    ),
  );
  if (go != true) return;
  try {
    final n = await state.lock.resetForgotPin();
    await state.load();
    if (messenger != null) showMessage(messenger, 'Đã đặt lại khoá. Đã xoá $n ghi chú bí mật.');
  } catch (e) {
    if (messenger != null) showMessage(messenger, friendlyError('đặt lại khoá', e), error: true);
  }
}

/// Đặt hoặc đổi PIN (nhập hai lần). Trả về true nếu đã lưu.
Future<bool> setPinFlow(BuildContext context) async {
  final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _SetPinScreen()));
  return ok == true;
}

class _SetPinScreen extends StatefulWidget {
  const _SetPinScreen();
  @override
  State<_SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<_SetPinScreen> {
  String? _first;
  String? _error;
  bool _busy = false;

  Future<void> _submit(String pin) async {
    if (_first == null) {
      setState(() {
        _first = pin;
        _error = null;
      });
      return;
    }
    if (pin != _first) {
      setState(() {
        _first = null;
        _error = 'Hai lần nhập chưa khớp. Nhập lại từ đầu nhé.';
      });
      return;
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy = true);
    try {
      await context.read<AppState>().lock.setPin(pin);
      nav.pop(true);
      showMessage(messenger, 'Đã lưu mã PIN.');
    } catch (e) {
      setState(() {
        _busy = false;
        _error = 'Chưa lưu được mã PIN. Thử lại nhé.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Mã PIN')),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Gap.page),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                PinPad(
                  key: ValueKey(_first == null),
                  title: _first == null ? 'Chọn mã PIN 4–6 số' : 'Nhập lại để xác nhận',
                  subtitle: 'Hãy nhớ kỹ: quên PIN thì ghi chú bí mật không mở lại được.',
                  error: _error,
                  busy: _busy,
                  onSubmit: _submit,
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Phần cài đặt "Khoá app và ghi chú bí mật".
class LockSettingsSection extends StatelessWidget {
  const LockSettingsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final lock = state.lock;
    return ListenableBuilder(
      listenable: lock,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          leading: const Icon(Icons.pin_rounded),
          title: Text(lock.hasPin ? 'Đổi mã PIN' : 'Đặt mã PIN'),
          subtitle: const Text('Dùng cho khoá app và ghi chú bí mật'),
          onTap: () async {
            if (lock.hasPin && !await ensureUnlocked(context)) return;
            if (context.mounted) await setPinFlow(context);
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.lock_rounded),
          title: const Text('Khoá app khi mở'),
          subtitle: Text(lock.hasPin ? 'Cần PIN hoặc vân tay để vào app' : 'Đặt mã PIN trước'),
          value: lock.appLock,
          onChanged: !lock.hasPin
              ? null
              : (v) async {
                  if (!v && !await ensureUnlocked(context)) return;
                  await lock.setAppLock(v);
                },
        ),
        if (lock.hasPin)
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Khoá lại'),
            subtitle: Text(lockTimeoutLabel(lock.timeoutSec)),
            onTap: () async {
              final v = await showModalBottomSheet<int>(
                context: context,
                sheetAnimationStyle: context.sheetMotion,
                showDragHandle: true,
                builder: (ctx) => SafeArea(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    for (final t in lockTimeouts)
                      ListTile(
                        title: Text(lockTimeoutLabel(t)),
                        trailing: t == lock.timeoutSec ? const Icon(Icons.check_rounded) : null,
                        onTap: () => Navigator.pop(ctx, t),
                      ),
                  ]),
                ),
              );
              if (v != null) await lock.setTimeout(v);
            },
          ),
        if (lock.hasPin && lock.biometricAvailable)
          SwitchListTile(
            secondary: const Icon(Icons.fingerprint_rounded),
            title: const Text('Mở bằng vân tay / khuôn mặt'),
            value: lock.biometric,
            onChanged: (v) async {
              if (v && !await ensureUnlocked(context)) return;
              await lock.setBiometric(v);
            },
          ),
        if (lock.hasPin)
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, Gap.sm),
            child: InfoBanner(
              tone: Tone.info,
              icon: Icons.shield_outlined,
              text: 'Ghi chú bí mật được mã hoá ngay trên máy, ẩn khỏi tìm kiếm, widget và thông báo. '
                  'Sao lưu giữ chúng ở dạng mã hoá. Quên PIN thì không có cách mở lại.',
            ),
          ),
      ]),
    );
  }
}
