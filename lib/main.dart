import 'package:flutter/foundation.dart' show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'package:flutter/services.dart' show rootBundle;
import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app_state.dart';
// Giữ các hàm chạy nền (khởi động lại máy, widget) trong bản dựng.
export 'background.dart' show backgroundReschedule, backgroundComplete, backgroundReopen;
import 'data/crash_log.dart';
import 'data/notifications.dart';
import 'data/platform_bridge.dart';
import 'online/config.dart';
import 'online/online_service.dart';
import 'screens/crash_screen.dart';
import 'screens/home_shell.dart';
import 'screens/lock_screen.dart';
import 'ui/app_background.dart';
import 'ui/feature_tips.dart';
import 'ui/fonts.dart';
import 'ui/theme.dart';
import 'ui/widget_colors.dart';

Future<void> main() async {
  final startup = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();
  // 5.5: ghi lỗi vào nhật ký trong máy (xem data/crash_log.dart).
  await CrashLog.instance.init();
  FlutterError.onError = (d) {
    FlutterError.presentError(d);
    CrashLog.instance.recordFlutter(d);
  };
  PlatformDispatcher.instance.onError = (e, st) {
    CrashLog.instance.record(e, st);
    return true;
  };
  final state = AppState();
  final notif = NotificationService.instance;
  // Nếu app được mở bằng cách chạm vào thông báo: ghi nhớ việc cần mở.
  state.pendingOpen = await notif.init();
  notif.onChanged = state.refresh;
  notif.taps.listen(state.openRequests.add);
  // Widget màn hình chính và menu Chia sẻ (Android).
  final platform = PlatformBridge.instance;
  state.pendingOpen ??= await platform.initialTarget();
  platform.targets.listen(state.openRequests.add);
  state.onDataChanged = platform.pushWidgetData;
  // 5.5: đổi bảng màu khi widget đang dùng màu app thì vẽ lại widget.
  String? widgetColors;
  state.addListener(() {
    if (!state.widgetAppColors || state.loading) return;
    final key = widgetTheme(state.palette).toString();
    if (key == widgetColors) return;
    widgetColors = key;
    unawaited(platform.pushWidgetData(state));
  });
  await state.lock.load();
  await state.loadBackupKey();
  // Phần trực tuyến chỉ tồn tại khi đã cấu hình (env/online.json).
  if (OnlineConfig.fromEnv.any) {
    state.online = OnlineService(OnlineConfig.fromEnv)..onDataChanged = state.refresh;
  }
  // Không xin quyền lúc mở app: app hỏi khi người dùng đặt lời nhắc đầu tiên.
  // Giấy phép phông chữ hiện trong Giới thiệu > Giấy phép mã nguồn mở.
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Be Vietnam Pro'], await rootBundle.loadString('assets/fonts/OFL.txt'));
    for (final f in appFonts) {
      if (f.license == null) continue;
      yield LicenseEntryWithLineBreaks([f.name], await rootBundle.loadString('assets/fonts/licenses/${f.license}.txt'));
    }
  });
  // 5.1: vẽ khung đầu tiên ngay (khung xương), đọc dữ liệu song song, để
  // màn chờ của hệ thống biến mất sớm hơn. Ghi lại thời gian mở để đo trên máy thật.
  runApp(ChangeNotifierProvider.value(value: state, child: const RemindApp()));
  var firstFrameMs = 0;
  WidgetsBinding.instance.addPostFrameCallback((_) => firstFrameMs = startup.elapsedMilliseconds);
  await state.refresh();
  await WidgetsBinding.instance.endOfFrame;
  unawaited(state.recordStartup(firstFrameMs, startup.elapsedMilliseconds));
  unawaited(state.loadSystemColors());
  state.startAutoRefresh();
  unawaited(state.online?.init());
  unawaited(state.initGoogle());
  unawaited(_crashNotice(state));
}

/// Chìa khoá để báo và mở màn hình từ ngoài cây giao diện.
final appMessengerKey = GlobalKey<ScaffoldMessengerState>();
final appNavigatorKey = GlobalKey<NavigatorState>();

/// 5.5: mỗi ngày một mẹo dùng app (tắt được trong Cài đặt > Trải nghiệm).
Future<void> _dailyTip(AppState state) async {
  final tip = await state.takeDailyTip();
  if (tip == null) return;
  appMessengerKey.currentState?.showSnackBar(SnackBar(
    content: Row(children: [
      Icon(tip.icon, color: Colors.white, size: 22),
      const SizedBox(width: 12),
      Expanded(child: Text('Mẹo: ${tip.body}')),
    ]),
    duration: const Duration(seconds: 9),
    action: SnackBarAction(
      label: 'Mẹo khác',
      onPressed: () => appNavigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => const TipsScreen())),
    ),
  ));
}

/// 5.5: lần trước app gặp lỗi thì báo nhẹ một lần, người dùng tự chọn gửi.
Future<void> _crashNotice(AppState state) async {
  final n = await state.takeNewCrashes(CrashLog.instance);
  if (n == 0) return _dailyTip(state);
  appMessengerKey.currentState?.showSnackBar(SnackBar(
    content: Text(n == 1 ? 'Lần trước app gặp một lỗi. Gửi báo lỗi giúp mình sửa nhanh hơn nhé?' : 'Lần trước app gặp $n lỗi. Gửi báo lỗi giúp mình sửa nhanh hơn nhé?'),
    duration: const Duration(seconds: 10),
    action: SnackBarAction(
      label: 'Xem',
      onPressed: () => appNavigatorKey.currentState?.push(MaterialPageRoute<void>(builder: (_) => const CrashScreen())),
    ),
  ));
}

class RemindApp extends StatelessWidget {
  const RemindApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeMode = context.select<AppState, ThemeMode>((s) => s.effectiveThemeMode);
    final seed = context.select<AppState, int>((s) => s.themeSeed);
    final palette = context.select<AppState, AppPalette>((s) => s.palette);
    final season = context.select<AppState, Season>((s) => s.season);
    final glass = context.select<AppState, bool>((s) => s.glass);
    final font = context.select<AppState, AppFont>((s) => s.font);
    final compact = context.select<AppState, bool>((s) => s.compact);
    final effects = context.select<AppState, bool>((s) => s.effects);
    final companion = context.select<AppState, bool>((s) => s.showCompanion);
    final imageAll = context.select<AppState, bool>((s) => s.bgImage != null && s.bgAll);
    return MaterialApp(
      scaffoldMessengerKey: appMessengerKey,
      navigatorKey: appNavigatorKey,
      themeMode: themeMode,
      title: 'ReminderT',
      debugShowCheckedModeBanner: false,
      // Lịch, đồng hồ chọn giờ và các nút hệ thống hiện bằng tiếng Việt.
      locale: const Locale('vi'),
      supportedLocales: const [Locale('vi'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: buildTheme(Brightness.light,
          seed: seed, palette: palette, season: season, compact: compact, effects: effects, companion: companion, glass: glass, imageBackground: imageAll, fontFamily: font.family, tabularFigures: font.tabular),
      darkTheme: buildTheme(Brightness.dark,
          seed: seed, palette: palette, season: season, compact: compact, effects: effects, companion: companion, glass: glass, imageBackground: imageAll, fontFamily: font.family, tabularFigures: font.tabular),
      // Khoá app (nếu bật) che mọi màn hình, kể cả màn đang mở dở.
      builder: (context, child) {
        final body = LockGate(child: child ?? const SizedBox.shrink());
        // 5.4: ảnh nền cho mọi màn nằm dưới cùng.
        return imageAll ? Stack(children: [const Positioned.fill(child: AppBackground()), body]) : body;
      },
      home: const HomeShell(),
    );
  }
}
