import 'package:material_ui/material_ui.dart';

/// 5.5: mẹo dùng app cho người mới. Mỗi ngày mở app hiện một mẹo chưa xem
/// (thanh báo nhỏ ở cuối màn hình), tắt được trong Cài đặt > Trải nghiệm.
/// Danh sách đầy đủ ở màn "Mẹo dùng app".
class FeatureTip {
  final String id;
  final IconData icon;
  final String title;
  final String body;
  const FeatureTip(this.id, this.icon, this.title, this.body);
}

const featureTips = [
  FeatureTip('swipe', Icons.swipe_rounded, 'Vuốt để xong hoặc dời việc',
      'Vuốt một việc sang phải để đánh dấu xong, sang trái để dời: +1 giờ, tối nay, ngày mai hoặc giờ khác.'),
  FeatureTip('quick_parse', Icons.bolt_rounded, 'Gõ tự nhiên ở ô Thêm nhanh',
      'Gõ "mai 9h họp nhóm !!" là app tự hiểu ngày, giờ và đặt ưu tiên cao. "30p" là thời lượng 30 phút.'),
  FeatureTip('repeat', Icons.repeat_rounded, 'Tạo việc lặp lại bằng một câu',
      'Gõ "thứ 2, 4, 6 7h tập gym" hoặc "mỗi ngày 21h uống thuốc" để tạo việc lặp lại.'),
  FeatureTip('quick_menu', Icons.add_circle_outline_rounded, 'Giữ nút + để mở menu nhanh',
      'Giữ nút + ở thanh dưới để thêm ghi chú, đếm ngược hoặc nói để thêm việc.'),
  FeatureTip('schedule', Icons.calendar_view_day_rounded, 'Để app xếp lịch giúp',
      'Ở tab Lịch, kéo việc chưa có giờ vào khung giờ trống, hoặc bấm "Gợi ý xếp" để app xếp giúp cả ngày.'),
  FeatureTip('widget', Icons.widgets_rounded, 'Thêm widget ra màn hình chính',
      'Giữ màn hình chính > Widget > ReminderT. Tích xong việc ngay trên widget, không cần mở app.'),
  FeatureTip('alarm', Icons.alarm_rounded, 'Báo thức cho việc không được quên',
      'Trong màn sửa việc, bật "Báo thức" để chuông kêu như đồng hồ báo thức thay vì thông báo thường.'),
  FeatureTip('context', Icons.bluetooth_audio_rounded, 'Nhắc khi cắm sạc hoặc nối Bluetooth',
      'Trong màn sửa việc, phần "Nhắc theo ngữ cảnh" nhắc bạn khi cắm sạc hoặc khi nối tai nghe, xe hơi.'),
  FeatureTip('attach', Icons.attach_file_rounded, 'Đính kèm ảnh, tệp, ghi âm',
      'Mỗi việc giữ được ảnh chụp, tệp và đoạn ghi âm. Tìm kiếm cũng tìm theo tên tệp đính kèm.'),
  FeatureTip('secret', Icons.lock_rounded, 'Ghi chú bí mật',
      'Đặt mã PIN trong Cài đặt > Khoá app để có ghi chú bí mật, mở bằng PIN hoặc vân tay.'),
  FeatureTip('drive', Icons.cloud_upload_rounded, 'Sao lưu lên Google Drive',
      'Liên kết Google trong Cài đặt > Dữ liệu để app tự sao lưu lên Drive. Đặt mật khẩu để khoá file sao lưu.'),
  FeatureTip('theme', Icons.palette_rounded, 'Đổi màu, phông chữ, ảnh nền',
      'Cài đặt > Giao diện có hơn 140 màu, 12 mẫu có sẵn, nhiều phông chữ và ảnh nền riêng.'),
  FeatureTip('import', Icons.move_to_inbox_rounded, 'Chuyển việc từ app khác',
      'Cài đặt > Dữ liệu > Nhập việc từ app khác: đọc lịch Google Calendar, Google Tasks, Todoist hoặc danh sách chữ.'),
  FeatureTip('story', Icons.auto_stories_rounded, 'Tổng kết tuần',
      'Mỗi thứ Hai, xem lại tuần trước trong Thống kê và chia sẻ thành ảnh.'),
  FeatureTip('focus', Icons.timer_rounded, 'Chế độ tập trung',
      'Bấm Tập trung ở một việc để đếm giờ. Mỗi 5 phút tập trung tặng một Hạt nắng cho bạn đồng hành.'),
];

FeatureTip? tipById(String id) {
  for (final t in featureTips) {
    if (t.id == id) return t;
  }
  return null;
}

/// Mẹo kế tiếp chưa xem (null nếu đã xem hết).
FeatureTip? nextTip(Set<String> seen) {
  for (final t in featureTips) {
    if (!seen.contains(t.id)) return t;
  }
  return null;
}

/// Màn hình liệt kê mọi mẹo.
class TipsScreen extends StatelessWidget {
  const TipsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mẹo dùng app')),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 32),
        itemCount: featureTips.length,
        separatorBuilder: (_, _) => const Divider(indent: 56),
        itemBuilder: (context, i) {
          final t = featureTips[i];
          return ListTile(
            leading: Icon(t.icon, color: Theme.of(context).colorScheme.primary),
            title: Text(t.title),
            subtitle: Text(t.body),
          );
        },
      ),
    );
  }
}

Future<void> openTips(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const TipsScreen()));
