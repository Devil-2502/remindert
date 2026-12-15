import 'dart:async';
import 'dart:io';

import 'package:app_remind/app_state.dart';
import 'package:app_remind/data/database.dart';
import 'package:app_remind/data/models.dart';
import 'package:app_remind/data/period_stats.dart';
import 'package:app_remind/data/sample_data.dart';
import 'package:app_remind/screens/about_screen.dart';
import 'package:app_remind/screens/feedback.dart';
import 'package:app_remind/screens/notes_screen.dart';
import 'package:app_remind/screens/onboarding.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/week_story.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'helpers.dart';

/// GĐ6 (5.1): cài đặt tìm được, hướng dẫn 3 bước, dữ liệu mẫu, story tuần, ghi chú.
void main() {
  group('Cài đặt', () {
    testWidgets('Tìm "yen tinh" (không dấu) chỉ còn nhóm Cách nhắc', (t) async {
      await pumpApp(t, const SettingsScreen(), state: sampleState());
      await t.enterText(find.byType(TextField).first, 'yen tinh');
      await t.pumpAndSettle();
      expect(find.text('Cách nhắc'), findsOneWidget);
      expect(find.text('Giao diện'), findsNothing);
      expect(find.text('Dữ liệu'), findsNothing);
    });

    testWidgets('Không khớp: báo rõ và có nút xoá tìm kiếm', (t) async {
      await pumpApp(t, const SettingsScreen(), state: sampleState());
      await t.enterText(find.byType(TextField).first, 'zzzz');
      await t.pumpAndSettle();
      expect(find.text('Không có cài đặt nào khớp'), findsOneWidget);
      await t.tap(find.text('Xoá tìm kiếm'));
      await t.pumpAndSettle();
      expect(find.text('Nhắc nhở'), findsOneWidget);
    });

    testWidgets('Trang Giới thiệu: phiên bản, cam kết, giấy phép', (t) async {
      await pumpApp(t, const AboutScreen(), state: sampleState());
      expect(find.textContaining('Phiên bản 1.0.0'), findsOneWidget);
      await t.scrollUntilVisible(find.text('Giấy phép mã nguồn mở'), 300);
      expect(find.textContaining('Không quảng cáo'), findsOneWidget);
    });
  });

  group('Hướng dẫn đầu', () {
    testWidgets('3 bước, có Bỏ qua; bỏ qua thì xong ngay', (t) async {
      final s = sampleState(empty: true)..onboarded = false;
      var done = false;
      await pumpApp(t, Scaffold(body: Onboarding(onDone: () => done = true)), state: s);
      expect(find.text('Chào bạn!'), findsOneWidget);
      expect(find.bySemanticsLabel('Bước 1 trên 3'), findsOneWidget);
      await t.tap(find.text('Tiếp'));
      await t.pumpAndSettle();
      expect(find.text('Gõ như nói chuyện'), findsOneWidget);
      await t.tap(find.text('Bỏ qua'));
      await t.pumpAndSettle();
      expect(done, isTrue);
      expect(s.onboarded, isTrue);
    });

    testWidgets('Bước cuối: không có Bỏ qua, có công tắc dữ liệu mẫu (mặc định tắt)', (t) async {
      final s = sampleState(empty: true)..onboarded = false;
      await pumpApp(t, const Scaffold(body: Onboarding()), state: s, size: const Size(320, 640), textScale: 2);
      await t.tap(find.text('Tiếp'));
      await t.pumpAndSettle();
      await t.tap(find.text('Tiếp'));
      await t.pumpAndSettle();
      expect(find.text('Bỏ qua'), findsNothing);
      await t.scrollUntilVisible(find.text('Thêm dữ liệu mẫu để xem thử'), 200, scrollable: find.byType(Scrollable).last);
      final sw = t.widget<SwitchListTile>(find.byType(SwitchListTile));
      expect(sw.value, isFalse);
      expect(t.takeException(), isNull);
    });
  });

  group('Dữ liệu mẫu (cơ sở dữ liệu thật)', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    late Directory dir;
    final db = AppDatabase.instance;
    setUp(() async {
      await db.close();
      dir = await Directory.systemTemp.createTemp('sample');
      AppDatabase.pathOverride = '${dir.path}/test.db';
    });
    tearDown(() async {
      await db.close();
      await dir.delete(recursive: true);
    });

    test('Thêm rồi xoá bằng một chạm: dữ liệu của bạn giữ nguyên', () async {
      final mine = await db.insertTask(Task(title: 'Việc của tôi', createdAt: DateTime.now()));
      final s = AppState();
      await s.load();
      await s.addSampleData();
      expect(s.tasks.length, 1 + sampleTasks(DateTime.now()).length);
      expect(s.notes.length, 2);
      expect(s.habits.length, 1);
      expect(s.sampleIds.isEmpty, isFalse);
      // Sửa một việc mẫu vẫn xoá được; mở lại app vẫn nhớ đâu là mẫu.
      final again = AppState();
      await again.load();
      expect(again.sampleIds.tasks.length, 5);
      final removed = await again.removeSampleData();
      expect(removed, 8);
      expect(again.tasks.map((x) => x.id), [mine.id]);
      expect(again.notes, isEmpty);
      expect(again.habits, isEmpty);
      expect(again.sampleIds.isEmpty, isTrue);
      expect(await again.removeSampleData(), 0);
    });
  });

  test('Mã mục mẫu: ghi / đọc', () {
    const ids = SampleIds([1, 2], [3], [4]);
    final back = SampleIds.parse(ids.encode());
    expect(back.tasks, [1, 2]);
    expect(back.notes, [3]);
    expect(back.habits, [4]);
    expect(SampleIds.parse('').isEmpty, isTrue);
    expect(SampleIds.parse('rác').isEmpty, isTrue);
  });

  group('Tổng kết tuần', () {
    PeriodStats st({int done = 0, List<int>? perDay, int focus = 0, int active = 0}) => PeriodStats(
          start: DateTime(2026, 11, 30),
          end: DateTime(2026, 12, 7),
          donePerDay: perDay ?? List.filled(7, 0),
          tasksDone: done,
          focusMin: focus,
          habitScheduled: 0,
          habitDoneScheduled: 0,
          habitExtra: 0,
          bestHour: null,
          activeDays: active,
        );

    test('Tuần trống: lời nhẹ nhàng, không chuỗi ngày, không trách', () {
      final p = weekStoryPages(st());
      expect(p.length, 4);
      final all = p.map((e) => '${e.big} ${e.caption} ${e.note ?? ''}').join(' ').toLowerCase();
      expect(all, isNot(contains('chuỗi')));
      expect(all, isNot(contains('thất bại')));
      expect(p.first.caption, contains('không sao'));
    });

    test('Ngày bận nhất là ngày có nhiều việc xong nhất', () {
      final p = weekStoryPages(st(done: 6, perDay: [1, 0, 4, 1, 0, 0, 0], active: 3));
      expect(p.first.big, '6');
      expect(p[1].big, 'thứ Tư');
      expect(p[3].big, '3 ngày');
    });

    testWidgets('Story: chạm để chuyển trang, có Chia sẻ và Lưu ảnh', (t) async {
      await pumpApp(t, const WeekStoryScreen(), state: sampleState());
      expect(find.text('Chia sẻ'), findsOneWidget);
      expect(find.text('Lưu ảnh'), findsOneWidget);
      await t.tap(find.byTooltip('Trang sau'));
      await t.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('Nhịp của tuần')), findsOneWidget);
    });
  });

  group('Ghi chú', () {
    test('Ước lượng chiều cao: ảnh bìa và nội dung dài làm thẻ cao hơn', () {
      final now = DateTime(2026, 12, 9);
      final short = Note(title: 'A', updatedAt: now);
      final long = Note(title: 'A', content: List.filled(10, 'dòng').join('\n'), updatedAt: now);
      expect(estimateNoteHeight(long), greaterThan(estimateNoteHeight(short)));
      expect(estimateNoteHeight(short, hasCover: true), greaterThan(estimateNoteHeight(short)));
      expect(estimateNoteHeight(long, compact: true), lessThan(estimateNoteHeight(long)));
    });

    testWidgets('600 ghi chú: chỉ dựng phần đang thấy, cuộn không lỗi', (t) async {
      final s = sampleState();
      final now = DateTime(2026, 12, 9);
      s.notes = [for (var i = 0; i < 600; i++) Note(id: 1000 + i, title: 'Ghi chú $i', content: 'Nội dung ${'x' * (i % 40)}', updatedAt: now)];
      await pumpApp(t, const Scaffold(body: NotesScreen()), state: s);
      expect(find.text('Ghi chú 0'), findsOneWidget);
      expect(find.text('Ghi chú 599', skipOffstage: false), findsNothing);
      await t.fling(find.byType(Scrollable).last, const Offset(0, -6000), 3000);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  });

  test('Lời báo lỗi nói điều gì xảy ra và nên bấm gì', () {
    expect(friendlyError('lưu ảnh', const FileSystemException('write failed', '/x', OSError('No space left on device', 28))),
        contains('bộ nhớ máy đã đầy'));
    expect(friendlyError('khôi phục', const FormatException('bad')), contains('Chọn file sao lưu'));
    expect(friendlyError('đồng bộ', TimeoutException('t')), contains('bấm lại khi có mạng'));
    expect(friendlyError('lưu', Exception('x')), contains('Bấm lại'));
  });
}
