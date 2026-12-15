import 'package:app_remind/data/notifications.dart';
import 'package:app_remind/data/planner_extra.dart';
import 'package:app_remind/data/platform_bridge.dart';
import 'package:app_remind/online/ai.dart';
import 'package:app_remind/online/sharing.dart';
import 'package:app_remind/online/sync.dart';
import 'package:app_remind/screens/ai_breakdown.dart';
import 'package:app_remind/screens/lists_screen.dart';
import 'package:app_remind/screens/online_screen.dart';
import 'package:app_remind/screens/settings_screen.dart';
import 'package:app_remind/screens/task_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';
import 'online_fakes.dart';

/// GĐ7: giao diện trực tuyến ẩn khi chưa cấu hình, hiện đúng khi đã cấu hình.
void main() {
  const narrow = Size(320, 640);

  testWidgets('chưa cấu hình: Cài đặt không có mục Trực tuyến, việc không có nút AI', (t) async {
    final s = sampleState();
    await pumpApp(t, const SettingsScreen(), state: s);
    await t.scrollUntilVisible(find.text('Báo thức'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.text('Trực tuyến'), findsNothing);
    expect(find.text('Tài khoản và đồng bộ'), findsNothing);
    await pumpApp(t, TaskEditor(task: s.tasks.first), state: s);
    expect(find.text('Chia nhỏ bằng AI'), findsNothing);
  });

  testWidgets('đã cấu hình: Cài đặt có mục Trực tuyến', (t) async {
    final s = sampleState();
    await attachOnline(s);
    await pumpApp(t, const SettingsScreen(), state: s);
    await t.scrollUntilVisible(find.text('Tài khoản và đồng bộ'), 300, scrollable: find.byType(Scrollable).first);
    expect(find.textContaining('Chưa đăng nhập'), findsOneWidget);
  });

  testWidgets('đăng nhập ở 320px, chữ 200%, không tràn', (t) async {
    final s = sampleState();
    await attachOnline(s);
    await pumpApp(t, const OnlineScreen(), state: s, size: narrow, textScale: 2);
    expect(t.takeException(), isNull);
    expect(find.text('Đăng nhập'), findsOneWidget);
    await t.ensureVisible(find.text('Đăng nhập'));
    await t.pumpAndSettle();
    await t.tap(find.text('Đăng nhập'));
    await t.pump();
    expect(find.textContaining('ít nhất 6 ký tự'), findsOneWidget);
  });

  testWidgets('đăng nhập thành công thì hiện bật đồng bộ và chỗ ghi những gì được gửi', (t) async {
    final s = sampleState();
    final svc = await attachOnline(s);
    await pumpApp(t, const OnlineScreen(), state: s, dark: true);
    await t.enterText(find.byType(TextField).at(0), 'lan@example.com');
    await t.enterText(find.byType(TextField).at(1), 'matkhau1');
    await t.tap(find.text('Đăng nhập'));
    await t.pumpAndSettle();
    expect(svc.signedIn, isTrue);
    expect(find.text('Bật đồng bộ'), findsOneWidget);
    expect(find.text('Những gì được gửi đi'), findsOneWidget);
  });

  testWidgets('xung đột: ba lựa chọn, 320px chữ 200% không tràn', (t) async {
    const c = SyncConflict(
      tbl: 'tasks',
      uid: 'x',
      local: {'title': 'Gọi mẹ hỏi thăm', 'description': 'Nhớ hỏi chuyện đi khám'},
      remote: {'title': 'Gọi mẹ lúc 8 giờ', 'done': 1},
      remoteChangedAt: 1,
    );
    ConflictChoice? picked;
    await pumpApp(t, Scaffold(body: ListView(children: [ConflictCard(conflict: c, onPick: (v) => picked = v)])),
        size: narrow, textScale: 2);
    expect(t.takeException(), isNull);
    await t.ensureVisible(find.text('Giữ cả hai'));
    await t.pumpAndSettle();
    await t.tap(find.text('Giữ cả hai'));
    expect(picked, ConflictChoice.keepBoth);
  });

  testWidgets('chia sẻ: chủ thấy thành viên và nút tạo link', (t) async {
    final s = sampleState()..lists = [TaskList(id: 1, name: 'Nhà chung', color: 0xFF4FB59A, createdAt: DateTime(2026))];
    await attachOnline(s, signedIn: true);
    s.sharedLists = {1: sharedInfo(ShareRole.owner)};
    await pumpApp(t, const Scaffold(body: ShareSheet(listId: 1, listName: 'Nhà chung')), state: s);
    expect(find.text('Minh'), findsOneWidget);
    expect(find.text('Link mời: Chỉ xem'), findsOneWidget);
    expect(find.text('Ngừng chia sẻ'), findsOneWidget);
  });

  testWidgets('danh sách chỉ xem có biển báo; việc xong hiện "Xong bởi"', (t) async {
    final s = sampleState();
    final done = s.tasks.firstWhere((x) => x.done);
    s
      ..lists = [TaskList(id: 1, name: 'Nhà ngoại', color: 0xFF4FB59A, createdAt: DateTime(2026))]
      ..tasks = [for (final x in s.tasks) x.id == done.id ? x.copyWith(listId: 1) : x];
    await attachOnline(s, signedIn: true);
    s
      ..sharedLists = {1: sharedInfo(ShareRole.viewer, owner: 'Minh')}
      ..sharedDoneBy = {done.id!: 'Minh'};
    await pumpApp(t, const ListDetail(listId: 1), state: s);
    expect(find.textContaining('bạn chỉ được xem'), findsOneWidget);
    await t.tap(find.textContaining('Đã xong'));
    await t.pumpAndSettle();
    expect(find.text('Xong bởi Minh'), findsOneWidget);
  });

  testWidgets('AI: hỏi đồng ý, chỉ gửi tên việc, cho sửa rồi thêm vào', (t) async {
    final s = sampleState();
    final http = FakeOnlineHttp();
    final svc = await attachOnline(s, signedIn: true, http: http);
    List<String>? got;
    await pumpApp(
      t,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async => got = await openAiBreakdown(context, svc, title: 'Dọn phòng', notes: 'riêng tư'),
              child: const Text('mở'),
            ),
          ),
        ),
      ),
      state: s,
    );
    await t.tap(find.text('mở'));
    await t.pumpAndSettle();
    expect(find.text('Gửi kèm phần ghi chú của việc này'), findsOneWidget);
    await t.tap(find.text('Gửi và chia nhỏ'));
    await t.pumpAndSettle();
    expect(http.lastBody, {'title': 'Dọn phòng'});
    await t.tap(find.byType(Checkbox).first);
    await t.tap(find.text('Thêm vào việc'));
    await t.pumpAndSettle();
    expect(got, ['Dọn bàn học']);
  });

  testWidgets('AI mất mạng: báo lỗi rõ và có nút thử lại', (t) async {
    await pumpApp(t, Scaffold(body: AiStepsSheet(load: () async => throw Exception('x'))));
    expect(find.text('Thử lại'), findsOneWidget);
    await pumpApp(t, Scaffold(body: AiStepsSheet(load: () async => [StepDraft('Bước 1', 5)])), size: narrow, textScale: 2);
    expect(t.takeException(), isNull);
  });

  test('link mời: nhận cả link lẫn mã, bỏ rác', () {
    expect(parseInvite('remindert://join/abcdefghijklmnop1234'), 'abcdefghijklmnop1234');
    expect(parseInvite('Mời bạn: remindert://join/abcdefghijklmnop1234 nhé'), 'abcdefghijklmnop1234');
    expect(parseInvite('abc'), isNull);
    expect(parseInvite('remindert://join/<script>'), isNull);
    final t = parseLaunch('join:abcdefghijklmnop1234');
    expect(t, isA<OpenJoin>());
    expect(parseInvite('$invitePrefix${(t as OpenJoin).token}'), 'abcdefghijklmnop1234');
  });
}
