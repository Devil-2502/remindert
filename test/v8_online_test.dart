import 'dart:io';

import 'package:app_remind/data/database.dart';
import 'package:app_remind/online/auth.dart';
import 'package:app_remind/online/config.dart';
import 'package:app_remind/online/http.dart';
import 'package:app_remind/online/online_service.dart';
import 'package:app_remind/online/remote.dart';
import 'package:app_remind/online/sync.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'online_fakes.dart';

/// GĐ7: lớp đồng bộ (dùng máy chủ giả trong bộ nhớ, hai "thiết bị").
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory dir;
  late Database a, b;
  late MemoryRemote server;
  var tick = DateTime.now().millisecondsSinceEpoch + 100000000;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('online_test');
    AppDatabase.pathOverride = '${dir.path}/blank.db';
    await AppDatabase.instance.db;
    await AppDatabase.instance.close();
    await File('${dir.path}/blank.db').copy('${dir.path}/a.db');
    await File('${dir.path}/blank.db').copy('${dir.path}/b.db');
    a = await databaseFactoryFfi.openDatabase('${dir.path}/a.db');
    b = await databaseFactoryFfi.openDatabase('${dir.path}/b.db');
    server = MemoryRemote();
  });

  tearDown(() async {
    await a.close();
    await b.close();
    await dir.delete(recursive: true);
  });

  /// Đặt changed_at rõ ràng, tăng dần, để không phụ thuộc đồng hồ thật.
  int next() => tick += 1000;

  Future<int> addTask(Database d, String title, {int? listId}) =>
      d.insert('tasks', {'title': title, 'created_at': 1, 'list_id': listId, 'changed_at': next()});

  Future<void> edit(Database d, String tbl, int id, Map<String, Object?> v) =>
      d.update(tbl, {...v, 'changed_at': next()}, where: 'id = ?', whereArgs: [id]);

  Future<List<Map<String, Object?>>> tasks(Database d) => d.query('tasks', orderBy: 'title');

  test('hai máy: việc, danh sách, việc con đi qua máy chủ, khóa ngoại đổi đúng', () async {
    final list = await a.insert('lists', {'name': 'Nhà', 'color': 1, 'created_at': 1, 'changed_at': next()});
    final t = await addTask(a, 'Mua gạo', listId: list);
    await a.insert('subtasks', {'task_id': t, 'title': 'Gạo nếp', 'changed_at': next()});
    final repA = await SyncEngine(a, server).sync();
    expect(repA.pushed, 3);

    final repB = await SyncEngine(b, server).sync();
    expect(repB.pulled, 3);
    final bt = (await tasks(b)).single;
    final bl = (await b.query('lists')).single;
    expect(bt['title'], 'Mua gạo');
    expect(bt['list_id'], bl['id']);
    final bs = (await b.query('subtasks')).single;
    expect(bs['task_id'], bt['id']);
    // Không gửi ngược lại những gì vừa kéo về.
    expect(repB.pushed, 0);
    expect((await SyncEngine(b, server).sync()).pushed, 0);
  });

  test('xóa ở một máy thì máy kia cũng xóa, không để lại bia mộ thừa', () async {
    final t = await addTask(a, 'Tạm');
    await SyncEngine(a, server).sync();
    await SyncEngine(b, server).sync();
    await a.delete('tasks', where: 'id = ?', whereArgs: [t]);
    expect((await SyncEngine(a, server).sync()).pushed, 1);
    await SyncEngine(b, server).sync();
    expect(await tasks(b), isEmpty);
    expect(await b.query('tombstones'), isEmpty);
  });

  test('sửa ở cả hai máy: giữ cả hai bản để chọn, không ghi đè', () async {
    final t = await addTask(a, 'Gọi mẹ');
    await SyncEngine(a, server).sync();
    await SyncEngine(b, server).sync();
    final bid = (await tasks(b)).single['id'] as int;
    await edit(a, 'tasks', t, {'title': 'Gọi mẹ lúc 8 giờ'});
    await edit(b, 'tasks', bid, {'title': 'Gọi mẹ hỏi thăm'});
    await SyncEngine(a, server).sync();
    final eb = SyncEngine(b, server);
    final rep = await eb.sync();
    expect(rep.conflicts, 1);
    expect((await tasks(b)).single['title'], 'Gọi mẹ hỏi thăm');
    final c = (await eb.conflicts()).single;
    expect(c.local['title'], 'Gọi mẹ hỏi thăm');
    expect(c.remote['title'], 'Gọi mẹ lúc 8 giờ');

    await eb.resolve(c, ConflictChoice.keepBoth);
    final titles = (await tasks(b)).map((r) => r['title']).toList();
    expect(titles, ['Gọi mẹ hỏi thăm (bản trên máy này)', 'Gọi mẹ lúc 8 giờ']);
    await eb.sync();
    await SyncEngine(a, server).sync();
    expect((await tasks(a)).length, 2);
  });

  test('giữ bản trên máy thì bản đó thắng ở mọi máy', () async {
    final t = await addTask(a, 'A');
    await SyncEngine(a, server).sync();
    await SyncEngine(b, server).sync();
    final bid = (await tasks(b)).single['id'] as int;
    await edit(a, 'tasks', t, {'title': 'A từ máy 1'});
    await edit(b, 'tasks', bid, {'title': 'A từ máy 2'});
    await SyncEngine(a, server).sync();
    final eb = SyncEngine(b, server, clock: () => DateTime.fromMillisecondsSinceEpoch(tick + 50000));
    await eb.sync();
    await eb.resolve((await eb.conflicts()).single, ConflictChoice.keepLocal);
    await eb.sync();
    await SyncEngine(a, server).sync();
    expect((await tasks(a)).single['title'], 'A từ máy 2');
  });

  test('mất mạng: thay đổi nằm chờ và được gửi khi có mạng lại', () async {
    await addTask(a, 'Chờ mạng');
    server.offline = true;
    await expectLater(SyncEngine(a, server).sync(), throwsA(isA<OfflineException>()));
    server.offline = false;
    expect((await SyncEngine(a, server).sync()).pushed, 1);
  });

  test('ghi chú bí mật không bao giờ được gửi; đổi sang bí mật thì xóa trên máy chủ', () async {
    await a.insert('notes', {'title': 'Mật', 'content': 'x', 'updated_at': 1, 'secret': 1, 'changed_at': next()});
    final n = await a.insert('notes', {'title': 'Thường', 'content': 'y', 'updated_at': 1, 'changed_at': next()});
    await SyncEngine(a, server).sync();
    expect(server.rows.values.map((r) => r.data?['title']), ['Thường']);
    await edit(a, 'notes', n, {'secret': 1, 'content': ''});
    await SyncEngine(a, server).sync();
    expect(server.rows.values.single.deleted, isTrue);
  });

  test('việc con đến trước việc cha (khác đợt) vẫn được ghép đúng', () async {
    server.put(RemoteRecord(tbl: 'subtasks', uid: 's1', changedAt: 5, data: {'task_id': 't1', 'title': 'Con', 'done': 0, 'position': 0}));
    final e = SyncEngine(b, server);
    final r1 = await e.sync();
    expect(r1.deferred, 1);
    expect(await b.query('subtasks'), isEmpty);
    server.put(RemoteRecord(tbl: 'tasks', uid: 't1', changedAt: 6, data: {'title': 'Cha', 'created_at': 1}));
    await e.sync();
    final task = (await tasks(b)).single;
    expect((await b.query('subtasks')).single['task_id'], task['id']);
  });

  test('ví Hạt nắng, thưởng, đồ đã mua không bao giờ đồng bộ', () async {
    expect(syncOrder.contains('wallet'), isFalse);
    expect(syncOrder.contains('reward_tx'), isFalse);
    expect(syncOrder.contains('owned_items'), isFalse);
  });

  test('hai máy cùng nuôi gấu trúc: gộp làm một, điểm lấy lớn hơn, không cộng dồn, Hạt nắng giữ riêng', () async {
    Future<void> adopt(Database d, int growth) => d.insert('pets',
        {'species': 'panda', 'name': 'Bông', 'coat': 'p_classic', 'adopted_at': 1, 'growth': growth, 'changed_at': next()});
    await adopt(a, 30);
    await adopt(b, 50);
    final walletA = await a.query('wallet');
    for (var i = 0; i < 3; i++) {
      await SyncEngine(a, server).sync();
      await SyncEngine(b, server).sync();
    }
    final pa = await a.query('pets'), pb = await b.query('pets');
    expect(pa.length, 1);
    expect(pb.length, 1);
    expect(pa.single['growth'], 50);
    expect(pb.single['growth'], 50);
    expect(pa.single['uid'], pb.single['uid']);
    expect(await a.query('wallet'), walletA);

    // Máy A có thêm điểm sau khi máy B đổi tên: điểm cao nhất được giữ ở cả hai máy.
    await edit(b, 'pets', pb.single['id'] as int, {'name': 'Bông Tre'});
    await SyncEngine(b, server).sync();
    await edit(a, 'pets', pa.single['id'] as int, {'growth': 70});
    for (var i = 0; i < 2; i++) {
      await SyncEngine(a, server).sync();
      await SyncEngine(b, server).sync();
    }
    expect((await b.query('pets')).single['growth'], 70);
    expect((await a.query('pets')).single['growth'], 70);

    // Xoá trên máy chủ không bao giờ làm mất thú.
    server.put(RemoteRecord(tbl: 'pets', uid: pa.single['uid'] as String, changedAt: next(), deleted: true));
    await SyncEngine(a, server).sync();
    expect(await a.query('pets'), hasLength(1));
  });

  test('danh sách chia sẻ: người chỉ xem không gửi được, "Xong bởi" hiện tên', () async {
    final l = await a.insert('lists', {'name': 'Nhà chung', 'color': 1, 'created_at': 1, 'changed_at': next()});
    final luid = (await a.query('lists')).single['uid'] as String;
    await ensureSyncTables(a);
    await a.insert('shared_lists', {'list_uid': luid, 'role': 'owner'});
    server.roles[luid] = 'owner';
    final t = await addTask(a, 'Đổ rác', listId: l);
    await SyncEngine(a, server).sync();
    expect(server.rows.values.where((r) => r.scope == luid).length, 2);

    // Máy B là người khác, chỉ được xem.
    server.roles[luid] = 'viewer';
    final eb = SyncEngine(b, server);
    await ensureSyncTables(b);
    await b.insert('shared_lists', {'list_uid': luid, 'role': 'viewer'});
    await eb.pullScope(luid);
    final bt = (await tasks(b)).single;
    await edit(b, 'tasks', bt['id'] as int, {'title': 'Sửa lén'});
    await eb.sync();
    expect(server.rows.values.firstWhere((r) => r.tbl == 'tasks').data?['title'], 'Đổ rác');

    // Chủ đánh dấu xong, B thấy tên người làm.
    server.roles[luid] = 'owner';
    server.userName = 'Lan';
    await edit(a, 'tasks', t, {'done': 1});
    await SyncEngine(a, server).sync();
    await SyncEngine(b, server).pull(SyncReport());
    expect((await b.query('shared_done')).single['name'], 'Lan');
  });

  test('dịch vụ: chưa bật đồng bộ thì không gửi gì; bật thì gửi, máy kia nhận và báo giao diện', () async {
    final store = MemorySessionStore()..value = '{"a":"t","r":"r","e":4102444800000,"u":"u1","m":"a@b.vn"}';
    OnlineService make(Database d) =>
        OnlineService(testConfig, http: FakeOnlineHttp(), store: MemorySessionStore()..value = store.value, remote: server, openDb: () async => d);
    final sa = make(a);
    await sa.init();
    await addTask(a, 'Đi chợ');
    expect(await sa.syncNow(), isNull);
    expect(server.rows, isEmpty);
    await sa.setSyncOn(true);
    expect(server.rows.length, 1);
    expect(sa.lastError, isNull);

    final sb = make(b);
    var changed = 0;
    sb.onDataChanged = () async => changed++;
    await sb.init();
    await sb.setSyncOn(true);
    expect(changed, 1);
    expect((await tasks(b)).single['title'], 'Đi chợ');

    server.offline = true;
    await addTask(b, 'Mất mạng');
    await sb.syncNow();
    expect(sb.lastError, contains('Không có mạng'));
    await sb.signOut();
    expect((await tasks(b)).length, 2, reason: 'đăng xuất không xoá dữ liệu trên máy');
  });

  test('cấu hình trống thì mọi phần trực tuyến bị ẩn', () {
    expect(OnlineConfig.none.any, isFalse);
    expect(OnlineConfig.none.hasAi, isFalse);
    expect(const OnlineConfig(supabaseUrl: 'https://x.supabase.co', anonKey: 'k').hasAi, isFalse);
    expect(const OnlineConfig(supabaseUrl: 'https://x.supabase.co', anonKey: 'k', aiProxyUrl: 'https://x.supabase.co/functions/v1/ai-breakdown').hasAi, isTrue);
    expect(const OnlineConfig(supabaseUrl: 'http://x', anonKey: 'k').hasSupabase, isFalse);
  });

  test('đăng nhập, tự làm mới mã, đăng xuất xóa phiên', () async {
    final http = _FakeHttp();
    var now = DateTime(2026, 12, 9, 10);
    final store = MemorySessionStore();
    final auth = OnlineAuth(const OnlineConfig(supabaseUrl: 'https://x.supabase.co', anonKey: 'anon'),
        http: http, store: store, clock: () => now);
    await auth.signIn('a@b.vn', 'matkhau');
    expect(auth.session!.email, 'a@b.vn');
    expect(await auth.accessToken(), 'tok1');
    now = now.add(const Duration(hours: 2));
    expect(await auth.accessToken(), 'tok2');
    expect(http.calls.last, contains('refresh_token'));
    await auth.signOut();
    expect(store.value, isNull);
    expect(auth.signedIn, isFalse);
  });
}

class _FakeHttp implements JsonHttp {
  final calls = <String>[];
  var n = 0;
  @override
  Future<HttpReply> send(String method, Uri url, {Map<String, String> headers = const {}, Object? body}) async {
    calls.add('$method ${url.path}?${url.query}');
    expect(headers['apikey'], 'anon');
    if (url.path.endsWith('/token')) {
      n++;
      return HttpReply(200,
          '{"access_token":"tok$n","refresh_token":"r$n","expires_in":3600,"user":{"id":"u1","email":"a@b.vn"}}');
    }
    return const HttpReply(204, '');
  }
}
