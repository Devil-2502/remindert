import 'package:app_remind/screens/home_shell.dart';
import 'package:app_remind/screens/pickers.dart';
import 'package:app_remind/screens/task_tile.dart';
import 'package:app_remind/ui/celebrate.dart';
import 'package:app_remind/ui/companion.dart';
import 'package:app_remind/ui/panda.dart';
import 'package:app_remind/ui/panda_refresh.dart';
import 'package:app_remind/ui/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

/// GĐ4 (5.1): vuốt Xong / Hoãn, phản hồi, hoạt ảnh tắt được.
void main() {
  group('Vuốt thẻ việc', () {
    test('Mốc hoãn nhanh: +1 giờ, tối nay, mai', () {
      final a = swipePostponeTimes(DateTime(2026, 12, 9, 9, 40));
      expect(a.map((e) => e.$1), ['+1 giờ', 'Tối nay 20:00', 'Mai 08:00']);
      expect(a.first.$2, DateTime(2026, 12, 9, 10, 40));
      final late = swipePostponeTimes(DateTime(2026, 12, 9, 21));
      expect(late.map((e) => e.$1), ['+1 giờ', 'Mai 08:00']);
    });

    testWidgets('Vuốt trái mở bảng Hoãn; thẻ vẫn ở lại (không xoá)', (t) async {
      final s = sampleState();
      await pumpApp(t, Scaffold(body: ListView(children: [TaskTile(task: s.tasks.firstWhere((x) => x.id == 3))])), state: s);
      await t.drag(find.text('Họp nhóm đồ án'), const Offset(-300, 0));
      await t.pumpAndSettle();
      expect(find.text('Hoãn việc này đến'), findsOneWidget);
      for (final l in ['+1 giờ', 'Mai 08:00', 'Giờ khác…']) {
        expect(find.text(l), findsOneWidget);
      }
      await t.tapAt(const Offset(10, 10)); // Đóng bảng: không đổi gì.
      await t.pumpAndSettle();
      expect(find.text('Họp nhóm đồ án'), findsOneWidget);
    });

    testWidgets('Đang vuốt phải hiện nền "Xong", trái hiện "Hoãn"', (t) async {
      final s = sampleState();
      await pumpApp(t, Scaffold(body: ListView(children: [TaskTile(task: s.tasks.firstWhere((x) => x.id == 3))])), state: s);
      final g = await t.startGesture(t.getCenter(find.text('Họp nhóm đồ án')));
      await g.moveBy(const Offset(60, 0));
      await g.moveBy(const Offset(60, 0));
      await t.pump();
      expect(find.text('Xong'), findsOneWidget);
      await g.moveBy(const Offset(-240, 0));
      await t.pump();
      expect(find.text('Hoãn'), findsOneWidget);
      await g.cancel();
      await t.pumpAndSettle();
    });
  });

  group('Hiệu ứng', () {
    testWidgets('Mưa lá tự gỡ sau khoảng 1,4 giây', (t) async {
      var done = false;
      await t.pumpWidget(MaterialApp(home: LeafConfetti(colors: const [Colors.green], onDone: () => done = true)));
      await t.pump(const Duration(milliseconds: 700));
      expect(done, isFalse);
      await t.pump(const Duration(milliseconds: 800));
      expect(done, isTrue);
    });

    testWidgets('Giảm chuyển động: không có mưa lá, số hiện ngay', (t) async {
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(builder: (ctx) {
            return Scaffold(
              body: Column(children: [
                const CountUp(42),
                TextButton(onPressed: () => showLeafConfetti(ctx), child: const Text('mưa')),
              ]),
            );
          }),
        ),
      ));
      await t.pump();
      expect(find.text('42'), findsOneWidget);
      await t.tap(find.text('mưa'));
      await t.pump();
      expect(find.byType(LeafConfetti), findsNothing);
    });

    testWidgets('Số đếm tăng dần tới đúng giá trị', (t) async {
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: CountUp(12))));
      await t.pump(const Duration(milliseconds: 100));
      expect(find.text('12'), findsNothing);
      await t.pumpAndSettle();
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('Kéo để làm mới: bé gấu trúc hiện ra thay cho vòng quay', (t) async {
      var refreshed = 0;
      await pumpApp(
        t,
        Scaffold(
          body: PandaRefresh(
            onRefresh: () async => refreshed++,
            child: ListView(children: [for (var i = 0; i < 30; i++) ListTile(title: Text('Dòng $i'))]),
          ),
        ),
      );
      final g = await t.startGesture(t.getCenter(find.text('Dòng 1')));
      await g.moveBy(const Offset(0, 80));
      await g.moveBy(const Offset(0, 80));
      await t.pump();
      final panda = find.descendant(of: find.byType(PandaRefresh), matching: find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PandaPainter));
      expect(panda, findsOneWidget);
      await g.up();
      await t.pumpAndSettle();
      expect(refreshed, 1);
    });

    testWidgets('Đang tải: khung xương có nhãn "Đang tải"', (t) async {
      final handle = t.ensureSemantics();
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: SkeletonList())));
      expect(find.bySemanticsLabel('Đang tải'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Sáng sớm: Mầm vẫy chào một lần trong ngày', (t) async {
      final s = sampleState(now: DateTime(2026, 12, 9, 7, 30));
      await pumpApp(t, const HomeShell(), state: s, settle: false);
      await t.pump();
      expect(t.widget<Mam>(find.byType(Mam).first).mood, Mood.wave);
      await t.pump(const Duration(seconds: 3));
      await t.pumpAndSettle();
      expect(t.widget<Mam>(find.byType(Mam).first).mood, isNot(Mood.wave));
      expect(s.wavedDay, 20261209);
    });
  });
}
