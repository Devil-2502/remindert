import 'package:app_remind/data/device_calendar.dart';
import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/screens/calendar_screen.dart';
import 'package:app_remind/screens/device_events.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// 5.2 nhóm 2–4: gộp nhóm "Nhắc nhở", mở lại app nhanh, lịch trên máy, lối tắt.
void main() {
  final day = DateTime(2026, 12, 9, 9, 40);

  /// Lịch giả: một sự kiện có giờ, một sự kiện cả ngày (lưu theo UTC như Android).
  List<Map<Object?, Object?>> rows() => [
        {
          'id': 1,
          'title': 'Họp nhóm đồ án',
          'begin': DateTime(2026, 12, 9, 14).millisecondsSinceEpoch,
          'end': DateTime(2026, 12, 9, 15, 30).millisecondsSinceEpoch,
          'allDay': false,
          'color': 0xFF039BE5,
          'calendar': 'Google',
          'location': 'Phòng B2',
        },
        {
          'id': 2,
          'title': 'Sinh nhật Lan',
          'begin': DateTime.utc(2026, 12, 9).millisecondsSinceEpoch,
          'end': DateTime.utc(2026, 12, 10).millisecondsSinceEpoch,
          'allDay': true,
        },
      ];

  group('Lịch trên máy: dữ liệu', () {
    test('sự kiện cả ngày theo UTC rơi đúng ngày, không lệch múi giờ', () {
      final e = DeviceEvent.fromMap(rows()[1])!;
      expect(e.allDay, isTrue);
      expect(e.start, DateTime(2026, 12, 9));
      expect(e.end, DateTime(2026, 12, 10));
      expect(e.onDay(DateTime(2026, 12, 9)), isTrue);
      expect(e.onDay(DateTime(2026, 12, 10)), isFalse);
      expect(DeviceEvent.fromMap({'title': 'thiếu giờ'}), isNull);
      expect(DeviceEvent.fromMap({'begin': 0, 'end': 0, 'title': ' '})!.title, '(Không có tiêu đề)');
    });

    test('sắp xếp: cả ngày trước, rồi theo giờ; sự kiện qua đêm hiện ở cả hai ngày', () {
      final night = DeviceEvent(
          id: 'n', title: 'Trực đêm', start: DateTime(2026, 12, 9, 22), end: DateTime(2026, 12, 10, 6));
      final list = eventsOnDay([...rows().map((r) => DeviceEvent.fromMap(r)!), night], DateTime(2026, 12, 9));
      expect([for (final e in list) e.title], ['Sinh nhật Lan', 'Họp nhóm đồ án', 'Trực đêm']);
      expect(eventsOnDay([night], DateTime(2026, 12, 10)).single.title, 'Trực đêm');
      expect(eventTimeText(night, DateTime(2026, 12, 10)), 'Từ hôm trước–06:00');
    });

    test('đọc theo tháng, chỉ đọc một lần; không có quyền thì báo lỗi', () async {
      var calls = 0;
      final cal = DeviceCalendar((from, to) async {
        calls++;
        expect(from.isBefore(DateTime(2026, 12, 1)), isTrue);
        expect(to.isAfter(DateTime(2027, 1, 1)), isTrue);
        return rows();
      });
      expect(cal.eventsOn(DateTime(2026, 12, 9)), isEmpty); // Đang đọc.
      await Future<void>.delayed(Duration.zero);
      expect(cal.eventsOn(DateTime(2026, 12, 9)).length, 2);
      expect(cal.eventsOn(DateTime(2026, 12, 20)), isEmpty);
      expect(calls, 1);
      final denied = DeviceCalendar((_, _) async => null);
      denied.eventsOn(day);
      await Future<void>.delayed(Duration.zero);
      expect(denied.failed, isTrue);
    });

    test('tạo việc từ sự kiện: có giờ thành khung giờ, cả ngày thành hạn 9:00', () {
      final timed = taskFromEvent(DeviceEvent.fromMap(rows()[0])!, day);
      expect(timed.title, 'Họp nhóm đồ án');
      expect(timed.durationMin, 90);
      expect(timed.startAt, DateTime(2026, 12, 9, 14));
      expect(timed.description, 'Phòng B2');
      final allDay = taskFromEvent(DeviceEvent.fromMap(rows()[1])!, day);
      expect(allDay.durationMin, 0);
      expect(allDay.dueAt, DateTime(2026, 12, 9, 9));
    });
  });

  group('Lịch trên máy: giao diện', () {
    testWidgets('lịch ngày: chip cả ngày, khối sự kiện ở làn phải, chạm để xem và tạo việc', (t) async {
      final s = sampleState(now: day)
        ..deviceCalendarOn = true
        ..deviceCalendar = DeviceCalendar((_, _) async => rows());
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(390, 1400));
      await t.pumpAndSettle();
      // Lịch ngày tự cuộn tới giờ hiện tại: kéo lên đầu để thấy chip cả ngày.
      expect(find.byType(DeviceEventBlock), findsOneWidget);
      await t.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await t.pumpAndSettle();
      expect(find.byType(DeviceEventChip), findsOneWidget);
      expect(find.text('Làn phải = sự kiện lịch máy'), findsOneWidget);
      await t.ensureVisible(find.byType(DeviceEventBlock));
      await t.tap(find.byType(DeviceEventBlock));
      await t.pumpAndSettle();
      expect(find.text('Lịch: Google'), findsOneWidget);
      expect(find.text('Tạo việc từ sự kiện'), findsOneWidget);
      await t.tap(find.text('Đóng'));
      await t.pumpAndSettle();
    });

    testWidgets('đang tắt thì không đọc lịch và không hiện gì', (t) async {
      var calls = 0;
      final s = sampleState(now: day)
        ..deviceCalendar = DeviceCalendar((_, _) async {
          calls++;
          return rows();
        });
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(390, 1400));
      await t.pumpAndSettle();
      expect(find.byType(DeviceEventBlock), findsNothing);
      expect(calls, 0);
    });

    testWidgets('lịch tuần và tháng hiện dòng sự kiện, chữ 200% không tràn', (t) async {
      final s = sampleState(now: day)
        ..deviceCalendarOn = true
        ..deviceCalendar = DeviceCalendar((_, _) async => rows());
      await pumpApp(t, const Scaffold(body: CalendarScreen()), state: s, size: const Size(320, 900), textScale: 2);
      await t.tap(find.text('Tuần'));
      await t.pumpAndSettle();
      expect(find.byType(DeviceEventRow), findsWidgets);
      await t.tap(find.text('Tháng'));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.byType(DeviceEventRow).first, 300, scrollable: find.byType(Scrollable).last);
      expect(find.byType(DeviceEventRow), findsWidgets);
      expect(t.takeException(), isNull);
    });
  });

  group('Cài đặt gộp nhóm Nhắc nhở', () {
    testWidgets('nhóm Nhắc nhở đứng đầu, chứa Cách nhắc và Báo thức; tìm "yen tinh" ra nhóm này', (t) async {
      await pumpApp(t, const SettingsScreen(), state: sampleState(), size: const Size(390, 2400));
      expect(find.text('Nhắc nhở'), findsOneWidget);
      expect(find.text('Giao diện'), findsNothing, reason: 'Nhắc nhở đứng trước, dài hơn một màn');
      expect(find.text('Cách nhắc'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Nhắc khác'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Báo thức'), findsWidgets);
      await t.scrollUntilVisible(find.text('Giao diện'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('Thông báo'), findsNothing, reason: 'Nhóm cũ đã gộp');
      await pumpApp(t, const SettingsScreen(), state: sampleState(), size: const Size(390, 2400));
      await t.enterText(find.byType(TextField).first, 'yen tinh');
      await t.pumpAndSettle();
      expect(find.text('Nhắc nhở'), findsOneWidget);
      expect(find.text('Giao diện'), findsNothing);
      await t.enterText(find.byType(TextField).first, 'google calendar');
      await t.pumpAndSettle();
      expect(find.text('Hiện lịch trên máy'), findsOneWidget);
    });
  });

  group('Lối tắt biểu tượng app và Cài đặt nhanh', () {
    test('các đích của lối tắt mở đúng nơi', () {
      expect(parseLaunch('quickadd'), isA<OpenQuickAdd>().having((o) => o.voice, 'voice', isFalse));
      expect(parseLaunch('voice'), isA<OpenQuickAdd>().having((o) => o.voice, 'voice', isTrue));
      expect(parseLaunch('newnote'), isA<OpenNewNote>());
      expect(parseLaunch('focus'), isA<OpenFocus>());
    });
  });

  group('Quay lại app nhanh', () {
    test('trong 10 phút: không làm mới đầy đủ; qua 10 phút hoặc sang ngày mới thì có', () async {
      var clock = day;
      final s = sampleState(now: day)..clock = (() => clock);
      s.lastFullRefresh = day;
      clock = day.add(const Duration(minutes: 5));
      await s.onResume().catchError((_) {});
      expect(s.lastFullRefresh, day, reason: 'Chỉ đọc lại dữ liệu');
      clock = day.add(const Duration(minutes: 11));
      await s.onResume().catchError((_) {});
      expect(s.lastFullRefresh, clock);
    });
  });
}
