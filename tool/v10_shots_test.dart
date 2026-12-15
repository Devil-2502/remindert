// Ảnh màn hình các phần mới của ReminderT 5.2.
// Chạy: flutter test tool/v10_shots_test.dart --update-goldens
import 'dart:io';

import 'package:app_remind/data/device_calendar.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/device_events.dart';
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
    await t.pumpAndSettle();
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('shots/$name.png'));
  }

  List<Map<Object?, Object?>> rows() => [
        {
          'id': 1,
          'title': 'Họp nhóm đồ án',
          'begin': DateTime(2026, 12, 9, 10).millisecondsSinceEpoch,
          'end': DateTime(2026, 12, 9, 11, 30).millisecondsSinceEpoch,
          'color': 0xFF039BE5,
          'calendar': 'Google',
          'location': 'Phòng B2',
        },
        {
          'id': 2,
          'title': 'Ăn trưa với Minh',
          'begin': DateTime(2026, 12, 9, 12).millisecondsSinceEpoch,
          'end': DateTime(2026, 12, 9, 13).millisecondsSinceEpoch,
          'color': 0xFF33B679,
          'calendar': 'Cá nhân',
        },
        {
          'id': 3,
          'title': 'Sinh nhật Lan',
          'begin': DateTime.utc(2026, 12, 9).millisecondsSinceEpoch,
          'end': DateTime.utc(2026, 12, 10).millisecondsSinceEpoch,
          'allDay': true,
          'color': 0xFFE67C73,
        },
      ];

  testWidgets('97 Lịch ngày có lịch trên máy', (t) async {
    final s = sampleState(now: now)
      ..deviceCalendarOn = true
      ..deviceCalendar = DeviceCalendar((_, _) async => rows());
    await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: phone, dpr: 2);
    await t.pumpAndSettle();
    await shot(t, '97_lich_ngay_lich_may');
    await t.tap(find.byType(DeviceEventBlock).first);
    await shot(t, '98_chi_tiet_su_kien');
  });
}
