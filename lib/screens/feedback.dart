import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/notifications.dart';
import 'format.dart';

/// Hiện thông báo ngắn ở cuối màn hình. Lỗi hiện lâu hơn và có nút đóng.
void showMessage(ScaffoldMessengerState messenger, String text, {bool error = false, SnackBarAction? action}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(children: [
        if (error) ...[const Icon(Icons.error_outline_rounded, color: Colors.white, size: 20), const SizedBox(width: 12)],
        Expanded(child: Text(text)),
      ]),
      action: action,
      duration: Duration(seconds: error ? 8 : (action != null ? 6 : 4)),
      backgroundColor: error ? const Color(0xFFB3261E) : null,
    ));
}

/// Câu báo sau khi lưu / dời / hoãn một việc, dựa trên kết quả đặt thông báo
/// thực tế và quyền thông báo. Không báo "sẽ nhắc" nếu chưa đặt được.
({String text, bool error}) describeSchedule(ScheduleResult r, PermissionInfo p, {String prefix = 'Đã lưu.'}) {
  final off = p.notifications == false;
  switch (r.status) {
    case ScheduleStatus.scheduled:
      if (off) {
        return (text: '$prefix Thông báo của app đang tắt nên sẽ không nhắc. Bật lại trong Cài đặt.', error: true);
      }
      final inexact = p.exactAlarms == false ? ' (có thể lệch vài phút vì chưa bật nhắc chính xác)' : '';
      return (text: '$prefix Sẽ nhắc lúc ${formatDue(r.at!)}$inexact.', error: false);
    case ScheduleStatus.shownNow:
      if (off) return (text: '$prefix Thông báo đang tắt nên không hiện được lời nhắc.', error: true);
      return (text: '$prefix Đã gửi lời nhắc ngay.', error: false);
    case ScheduleStatus.noReminder:
      return (text: prefix, error: false);
    case ScheduleStatus.reminderPassed:
      return (text: '$prefix Giờ nhắc đã qua nên không đặt lời nhắc.', error: false);
    case ScheduleStatus.failed:
      return (text: '$prefix Nhưng chưa đặt được lời nhắc. Kiểm tra quyền thông báo trong Cài đặt.', error: true);
    case ScheduleStatus.waiting:
      return (text: '$prefix Việc này đang chờ việc khác, sẽ đặt lời nhắc khi việc kia xong.', error: false);
    case ScheduleStatus.alarmNeedsExact:
      return (
        text: '$prefix Chưa bật quyền "Báo thức và lời nhắc" nên chỉ nhắc như thông báo thường lúc ${formatDue(r.at!)}. '
            'Bật trong Cài đặt > Báo thức để kêu đúng giờ.',
        error: true
      );
  }
}

/// Câu báo sau khi hoàn thành: tách "đã tạo lần kế tiếp" với "đã đặt nhắc".
({String text, bool error}) describeCompletion(CompletionOutcome o, PermissionInfo p, {bool skip = false}) {
  final head = skip ? 'Đã bỏ qua lần này.' : 'Đã xong.';
  if (o.result.alreadyDone) return (text: 'Việc này đã được đánh dấu xong trước đó.', error: false);
  final next = o.created;
  if (next == null) return (text: head, error: false);
  final when = formatDue(next.dueAt);
  final s = o.nextSchedule;
  if (s == null || s.status == ScheduleStatus.noReminder) return (text: '$head Đã tạo lần tới: $when.', error: false);
  if (s.status == ScheduleStatus.failed || p.notifications == false) {
    return (text: '$head Đã tạo lần tới ($when) nhưng chưa đặt được lời nhắc.', error: true);
  }
  if (s.status == ScheduleStatus.reminderPassed) {
    return (text: '$head Đã tạo lần tới: $when (giờ nhắc đã qua).', error: false);
  }
  return (text: '$head Lần tới: $when, đã đặt lời nhắc.', error: false);
}

/// Lời giải thích dễ hiểu cho một lỗi; chi tiết kỹ thuật chỉ ghi vào log.
String friendlyError(String action, Object e) {
  debugPrint('Lỗi khi $action: $e');
  if (e is ConflictException) {
    return 'Không $action được vì việc này vừa được thay đổi ở nơi khác (ví dụ trên thông báo). Mở lại để xem bản mới.';
  }
  final text = '$e'.toLowerCase();
  // 5.1: luôn nói điều gì đã xảy ra và nên bấm gì tiếp.
  if (e is FileSystemException || text.contains('no space') || text.contains('enospc')) {
    return text.contains('space') || text.contains('enospc')
        ? 'Không $action được vì bộ nhớ máy đã đầy. Xoá bớt ảnh hoặc ứng dụng rồi bấm lại.'
        : 'Không $action được vì không đọc / ghi được file trên máy. Bấm lại; nếu vẫn lỗi, chọn nơi lưu khác.';
  }
  if (e is FormatException) {
    return 'Không $action được vì file không đúng định dạng của ReminderT. Chọn file sao lưu .json do app tạo.';
  }
  if (text.contains('database is locked') || text.contains('busy')) {
    return 'Không $action được vì dữ liệu đang bận (có thể đang sao lưu). Đợi vài giây rồi bấm lại.';
  }
  if (e is TimeoutException || text.contains('socket') || text.contains('network')) {
    return 'Không $action được vì mạng chậm hoặc mất kết nối. Mọi thứ trên máy vẫn an toàn; bấm lại khi có mạng.';
  }
  return 'Không $action được. Bấm lại thử; nếu vẫn lỗi, đóng hẳn app rồi mở lại. Dữ liệu đã lưu không bị mất.';
}
