import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_state.dart';
import 'data/database.dart';
import 'data/notifications.dart';
import 'data/platform_bridge.dart';

/// 5.1: các việc chạy khi app đang tắt, do phần Android (BackgroundRunner)
/// khởi động một Flutter engine không giao diện rồi gọi vào đây.
const backgroundChannel = MethodChannel('remindert/background');

/// Khởi động lại máy, cập nhật app, đổi giờ / múi giờ, quyền báo thức chính
/// xác thay đổi: dồn việc lặp bị lỡ rồi đặt lại toàn bộ lời nhắc.
@pragma('vm:entry-point')
Future<void> backgroundReschedule() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final reason = await backgroundChannel.invokeMethod<String>('arg') ?? 'boot';
    final state = await openHeadlessState();
    await rescheduleInBackground(state, reason);
    await _pushWidgets(state);
  } catch (e) {
    debugPrint('Không đặt lại được lời nhắc ở nền: $e');
  } finally {
    await _done();
  }
}

/// 5.1: tích Xong ngay trên widget khi app đang tắt. Đánh dấu xong trong cơ
/// sở dữ liệu (một giao dịch, giống nút Xong trên thông báo), tạo lần lặp kế
/// tiếp, đặt lại nhắc, rồi gửi dữ liệu mới cho widget.
@pragma('vm:entry-point')
Future<void> backgroundComplete() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final id = int.tryParse(await backgroundChannel.invokeMethod<String>('arg') ?? '');
    final state = await openHeadlessState();
    if (id != null) await completeFromWidget(state, id);
    await _pushWidgets(state);
  } catch (e) {
    debugPrint('Không đánh dấu xong từ widget: $e');
  } finally {
    await _done();
  }
}

/// 5.1: nút "Hoàn tác" trên widget sau khi tích Xong.
@pragma('vm:entry-point')
Future<void> backgroundReopen() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final id = int.tryParse(await backgroundChannel.invokeMethod<String>('arg') ?? '');
    final state = await openHeadlessState();
    if (id != null) await reopenFromWidget(state, id);
    await _pushWidgets(state);
  } catch (e) {
    debugPrint('Không hoàn tác từ widget: $e');
  } finally {
    await _done();
  }
}

/// 5.4: vừa cắm sạc / vừa nối Bluetooth: nhắc các việc đang chờ ngữ cảnh đó.
@pragma('vm:entry-point')
Future<void> backgroundContext() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final event = await backgroundChannel.invokeMethod<String>('arg') ?? '';
    final state = await openHeadlessState();
    if (event.isNotEmpty) await state.handleContextEvent(event);
  } catch (e) {
    debugPrint('Không nhắc được theo ngữ cảnh: $e');
  } finally {
    await _done();
  }
}

/// Phần chung (kiểm thử được): bỏ qua nếu việc đã xong / đã xoá ở nơi khác.
/// Trả về true nếu đã đánh dấu xong.
Future<bool> completeFromWidget(AppState state, int id) async {
  final t = state.taskById(id);
  if (t == null || t.done || t.deletedAt != null) return false;
  final r = await state.complete(t);
  return r != null && !r.result.alreadyDone;
}

Future<bool> reopenFromWidget(AppState state, int id) async {
  final t = state.taskById(id);
  if (t == null || !t.done) return false;
  await state.reopen(t);
  return true;
}

/// Tạo AppState không có giao diện: đọc dữ liệu, khởi tạo thông báo.
Future<AppState> openHeadlessState() async {
  await NotificationService.instance.init();
  final state = AppState();
  await state.load();
  return state;
}

/// Phần chung, tách ra để kiểm thử: dồn việc lặp rồi đặt lại mọi lời nhắc.
Future<void> rescheduleInBackground(AppState state, String reason) async {
  try {
    final rolled = await AppDatabase.instance.rollForward(state.now);
    if (rolled.isNotEmpty) await state.load();
  } catch (e) {
    debugPrint('Không dồn được việc lặp ở nền: $e');
  }
  final tzId = await state.timezoneProbe();
  if (tzId != null) await AppDatabase.instance.setSetting('last_tz', tzId);
  await state.rescheduleAll(reason: reason);
}

Future<void> _pushWidgets(AppState state) async {
  try {
    await backgroundChannel.invokeMethod('updateWidgets', widgetPayload(state));
  } catch (_) {}
}

Future<void> _done() async {
  try {
    await backgroundChannel.invokeMethod('done');
  } catch (_) {}
}
