// Ảnh màn hình các phần mới của ReminderT 5.1.
// Chạy: flutter test tool/v9_shots_test.dart --update-goldens
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/screens/battery_guide.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/about_screen.dart';
import 'package:app_remind/screens/reminder_behavior.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/week_story.dart';
import 'package:app_remind/screens/reminder_check.dart';
import 'package:app_remind/ui/celebrate.dart';
import 'package:app_remind/ui/palette.dart';
import 'package:app_remind/ui/panda_scenes.dart';
import 'package:app_remind/ui/theme.dart';
import 'package:app_remind/ui/theme_preview.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/helpers.dart';

Future<void> _loadFonts() async {
  Future<ByteData> read(String path) async => ByteData.view((await File(path).readAsBytes()).buffer);
  final app = FontLoader('BeVietnamPro');
  for (final w in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    app.addFont(read('assets/fonts/BeVietnamPro-$w.ttf'));
  }
  await app.load();
  final dir = '${Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter'}/bin/cache/artifacts/material_fonts';
  await (FontLoader('MaterialIcons')..addFont(read('$dir/MaterialIcons-Regular.otf'))).load();
}

void main() {
  setUpAll(_loadFonts);
  final now = DateTime(2026, 12, 9, 9, 40);
  const phone = Size(390, 844);

  Future<void> shot(WidgetTester t, String name) async {
    for (var i = 0; i < 10 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump();
    }
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
  }

  AppState state() {
    final s = sampleState(now: now)..permission = const PermissionInfo(notifications: true, exactAlarms: false);
    s.rescheduleLog = [
      RescheduleLogEntry(now.subtract(const Duration(minutes: 5)), 'update', 6, 0),
      RescheduleLogEntry(now.subtract(const Duration(hours: 9)), 'boot', 6, 0),
      RescheduleLogEntry(now.subtract(const Duration(days: 1, hours: 2)), 'timezone', 5, 1),
    ];
    return s;
  }

  testWidgets('70 Kiểm tra lời nhắc: còn thiếu', (t) async {
    PlatformBridge.instance.debugDiagnostics = const DeviceDiagnostics(
        sdk: 34, manufacturer: 'Xiaomi', model: 'Redmi Note 13', channels: {'reminders': 4}, exact: false);
    await pumpApp(t, const ReminderCheckScreen(), state: state(), size: phone, dpr: 2, settle: false);
    await shot(t, '70_kiem_tra_loi_nhac');
    await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await shot(t, '71_kiem_tra_thu_ngay');
  });

  testWidgets('72 Kiểm tra lời nhắc: mọi thứ ổn, tối', (t) async {
    PlatformBridge.instance.debugDiagnostics = const DeviceDiagnostics(
        sdk: 35, manufacturer: 'samsung', model: 'SM-A556E', channels: {'reminders': 4}, ignoringBattery: true);
    final s = state()..permission = const PermissionInfo(notifications: true, exactAlarms: true);
    await pumpApp(t, const ReminderCheckScreen(fromTest: true), state: s, size: phone, dpr: 2, dark: true, settle: false);
    await shot(t, '72_kiem_tra_on_toi');
  });

  testWidgets('73 Hướng dẫn pin', (t) async {
    await pumpApp(t, const BatteryGuideScreen(initial: BatteryBrand.xiaomi), state: state(), size: phone, dpr: 2);
    await shot(t, '73_pin_xiaomi');
    await pumpApp(t, const BatteryGuideScreen(initial: BatteryBrand.samsung), state: state(), size: phone, dpr: 2, dark: true);
    await shot(t, '74_pin_samsung_toi');
    await pumpApp(t, const BatteryGuideScreen(initial: BatteryBrand.oppo), state: state(), size: const Size(320, 640), dpr: 2, textScale: 2);
    await shot(t, '75_pin_oppo_320_chu_200');
  });

  testWidgets('76 Chủ đề màu', (t) async {
    await pumpApp(
      t,
      Scaffold(
        body: ListView(padding: const EdgeInsets.all(16), children: [
          for (final p in appPalettes) ...[
            Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            ThemePreview(palette: p),
            const SizedBox(height: 14),
          ],
        ]),
      ),
      state: state(),
      size: const Size(390, 900),
      dpr: 2,
    );
    await shot(t, '76_chu_de_mau');
  });

  for (final dark in [false, true]) {
    testWidgets('77 Minh hoạ gấu trúc ${dark ? 'tối' : 'sáng'}', (t) async {
      const names = {
        PandaSceneKind.empty: 'Trống',
        PandaSceneKind.allDone: 'Xong hết việc',
        PandaSceneKind.error: 'Lỗi',
        PandaSceneKind.offline: 'Mất mạng',
        PandaSceneKind.morning: 'Chào sáng',
        PandaSceneKind.evening: 'Chào tối',
      };
      Widget cell(PandaSceneKind k, Season season, String label) => Builder(
            builder: (context) => Theme(
              data: buildTheme(dark ? Brightness.dark : Brightness.light, season: season),
              child: Column(children: [
                PandaScene(kind: k, size: 170),
                Text(label, style: TextStyle(color: dark ? Colors.white : Colors.black87, fontWeight: FontWeight.w600)),
              ]),
            ),
          );
      await pumpApp(
        t,
        Scaffold(
          body: Padding(
            padding: const EdgeInsets.fromLTRB(8, 24, 8, 8),
            child: Wrap(spacing: 4, runSpacing: 12, children: [
              for (final e in names.entries) cell(e.key, Season.none, e.value),
              cell(PandaSceneKind.morning, Season.tet, 'Tết'),
              cell(PandaSceneKind.evening, Season.trungThu, 'Trung thu'),
              cell(PandaSceneKind.allDone, Season.noel, 'Giáng sinh'),
            ]),
          ),
        ),
        state: state()..effects = false,
        size: const Size(540, 760),
        dpr: 2,
        dark: dark,
      );
      await shot(t, '77_minh_hoa_gau_truc_${dark ? 'toi' : 'sang'}');
    });
  }

  // GĐ2: Hôm nay bento, chỉ việc tiếp theo, menu nhanh, chữ lớn.
  testWidgets('80 Hôm nay bento cả trang', (t) async {
    final s = state()..doneGroupOpen = true;
    await pumpApp(t, const HomeShell(), state: s, size: const Size(390, 1900), dpr: 2);
    await shot(t, '80_hom_nay_bento_ca_trang');
    await pumpApp(t, const HomeShell(), state: state()..doneGroupOpen = true, size: const Size(390, 1900), dpr: 2, dark: true);
    await shot(t, '81_hom_nay_bento_ca_trang_toi');
  });

  testWidgets('82 Chỉ việc tiếp theo', (t) async {
    final s = state()..nextOnly = true;
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2);
    await shot(t, '82_chi_viec_tiep_theo');
  });

  testWidgets('83 Menu nhanh khi nhấn giữ nút +', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: phone, dpr: 2);
    await t.longPress(find.bySemanticsLabel('Thêm việc mới'));
    await shot(t, '83_menu_nhanh');
  });

  testWidgets('84 Hôm nay 320dp chữ 200%', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: const Size(320, 640), dpr: 2, textScale: 2);
    await shot(t, '84_hom_nay_320_chu_200');
  });


  // GĐ3: dòng thời gian, gợi ý xếp lịch, cảnh báo trùng khi kéo.
  AppState withFree() {
    final s = state();
    s.tasks = [
      ...s.tasks,
      Task(id: 50, title: 'Viết email cho thầy', durationMin: 20, createdAt: now),
      Task(id: 51, title: 'Dọn bàn học', priority: Priority.high, createdAt: now),
    ];
    return s;
  }

  testWidgets('85 Gợi ý xếp lịch', (t) async {
    await pumpApp(t, const Scaffold(body: CalendarScreen()), state: withFree(), size: phone, dpr: 2);
    await t.tap(find.text('Gợi ý xếp'));
    await shot(t, '85_goi_y_xep_lich');
  });

  testWidgets('86 Kéo vào giờ đã có việc: cảnh báo trùng', (t) async {
    await pumpApp(t, const Scaffold(body: CalendarScreen()), state: withFree(), size: phone, dpr: 2);
    final chip = find.text('Viết email cho thầy');
    final from = t.getCenter(chip);
    final g = await t.startGesture(from);
    await t.pump(const Duration(milliseconds: 600));
    final target = t.getCenter(find.textContaining('Học nhóm ở thư viện').last);
    for (var i = 1; i <= 10; i++) {
      await g.moveTo(Offset.lerp(from, target, i / 10)!);
      await t.pump(const Duration(milliseconds: 30));
    }
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/86_keo_trung_gio.png'));
    await g.up();
    await t.pumpAndSettle();
  });

  testWidgets('87 Lịch ngày tối', (t) async {
    await pumpApp(t, const Scaffold(body: CalendarScreen()), state: withFree(), size: phone, dpr: 2, dark: true);
    await shot(t, '87_lich_ngay_toi');
  });


  // GĐ4: vuốt, mưa lá, kéo để làm mới, khung xương.
  testWidgets('88 Vuốt phải = Xong', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: phone, dpr: 2);
    await t.tap(find.text('Việc').last);
    await t.pumpAndSettle();
    final g = await t.startGesture(t.getCenter(find.text('Gọi khách hàng')));
    for (var i = 0; i < 6; i++) {
      await g.moveBy(const Offset(30, 0));
      await t.pump(const Duration(milliseconds: 16));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/88_vuot_phai_xong.png'));
    await g.cancel();
    await t.pumpAndSettle();
  });

  testWidgets('89 Vuốt trái = bảng Hoãn', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: phone, dpr: 2);
    await t.tap(find.text('Việc').last);
    await t.pumpAndSettle();
    await t.drag(find.text('Gọi khách hàng'), const Offset(-300, 0));
    await shot(t, '89_vuot_trai_hoan');
  });

  testWidgets('90 Mưa lá tre khi xong hết', (t) async {
    final n = DateTime(2026, 12, 9, 21);
    final s = sampleState(now: n, empty: true)
      ..tasks = [Task(id: 1, title: 'Xong rồi', dueAt: DateTime(2026, 12, 9, 9), done: true, completedAt: n, createdAt: n)];
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2);
    final ctx = t.element(find.byType(HomeShell));
    showLeafConfetti(ctx);
    await t.pump();
    await t.pump(const Duration(milliseconds: 750));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/90_mua_la_tre.png'));
    await t.pumpAndSettle();
  });

  testWidgets('91 Kéo để làm mới với gấu trúc', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: phone, dpr: 2);
    final g = await t.startGesture(t.getCenter(find.textContaining('Chào buổi')));
    for (var i = 0; i < 8; i++) {
      await g.moveBy(const Offset(0, 25));
      await t.pump(const Duration(milliseconds: 16));
    }
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/91_keo_lam_moi.png'));
    await g.cancel();
    await t.pumpAndSettle();
  });

  testWidgets('92 Khung xương khi đang tải', (t) async {
    final s = state()..loading = true;
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2, settle: false);
    await t.pump(const Duration(milliseconds: 450));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/92_khung_xuong.png'));
  });


  testWidgets('93 Cách nhắc: nhắc lại + giờ yên tĩnh', (t) async {
    final s = state();
    await t.runAsync(() async {
      await s.setNag(every: 10, count: 3);
      await s.setQuietHours(on: true);
    });
    await pumpApp(t, const Scaffold(body: SingleChildScrollView(child: ReminderBehaviorSection())), state: s, size: phone, dpr: 2);
    await shot(t, '93_cach_nhac');
  });


  for (final (i, name) in [(0, '94_story_tuan'), (1, '95_story_nhip')]) {
    testWidgets('$name Story tuần', (t) async {
      final s = state();
      s.tasks = [
        ...s.tasks,
        for (var k = 0; k < 9; k++)
          Task(id: 500 + k, title: 'Việc $k', done: true, completedAt: DateTime(2026, 12, 7 + (k % 3), 9 + k), createdAt: now),
      ];
      await pumpApp(t, const WeekStoryScreen(), state: s, size: phone, dpr: 2);
      for (var k = 0; k < i; k++) {
        await t.tap(find.byTooltip('Trang sau'));
        await t.pumpAndSettle();
      }
      await shot(t, name);
    });
  }

  testWidgets('96 Giới thiệu', (t) async {
    await pumpApp(t, const AboutScreen(), state: state(), size: phone, dpr: 2);
    await shot(t, '96_gioi_thieu');
  });

  testWidgets('97 Tìm trong cài đặt', (t) async {
    await pumpApp(t, const SettingsScreen(), state: state(), size: phone, dpr: 2);
    await t.enterText(find.byType(TextField).first, 'sao luu');
    await t.pumpAndSettle();
    await shot(t, '97_tim_cai_dat');
  });

  testWidgets('98 Hướng dẫn bước 3', (t) async {
    final s = sampleState(now: now, empty: true)..onboarded = false;
    await pumpApp(t, const HomeShell(), state: s, size: phone, dpr: 2);
    for (var k = 0; k < 2; k++) {
      await t.tap(find.text('Tiếp'));
      await t.pumpAndSettle();
    }
    await shot(t, '98_huong_dan_buoc_3');
  });


  testWidgets('99 Việc 320dp chữ 200%', (t) async {
    await pumpApp(t, const HomeShell(), state: state(), size: const Size(320, 640), textScale: 2, dpr: 2);
    await t.tap(navTab('Việc'));
    await t.pumpAndSettle();
    await shot(t, '99_viec_320_chu_200');
  });

  testWidgets('100 Sao lưu ra thư mục', (t) async {
    final s = state()
      ..backupFolderUri = 'content://demo'
      ..backupFolderName = 'Download'
      ..lastAutoBackupAt = now.subtract(const Duration(days: 2));
    await pumpApp(t, const SettingsScreen(), state: s, size: phone, dpr: 2);
    await t.enterText(find.byType(TextField).first, 'sao luu');
    await t.pumpAndSettle();
    await t.drag(find.byType(Scrollable).first, const Offset(0, -260));
    await shot(t, '100_sao_luu_thu_muc');
  });

  testWidgets('101 Giới thiệu có thời gian mở', (t) async {
    final s = state()..lastStartup = (420, 780);
    await pumpApp(t, const AboutScreen(), state: s, size: phone, dpr: 2);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await shot(t, '101_thoi_gian_mo');
  });
}
