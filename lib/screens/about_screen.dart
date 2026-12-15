import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';

import '../ui/panda_scenes.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import '../version.dart';
import 'crash_screen.dart';

/// 5.1: trang Giới thiệu. Chỉ nói điều app thật sự làm; không có nút giả.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const news = [
    (Icons.move_to_inbox_rounded, 'Nhập việc từ Google Calendar (.ics), Google Tasks, Todoist, bảng CSV hoặc danh sách chữ'),
    (Icons.enhanced_encryption_rounded, 'Đặt mật khẩu để mã hoá file sao lưu và bản trên Google Drive'),
    (Icons.format_color_fill_rounded, 'Widget màn hình chính đổi màu theo chủ đề của app (Android 12 trở lên)'),
    (Icons.bug_report_outlined, 'Nhật ký lỗi trong máy, bạn tự chọn gửi báo lỗi khi cần'),
    (Icons.tips_and_updates_rounded, 'Mỗi ngày một mẹo dùng app, xem hết trong Cài đặt > Trải nghiệm'),
    (Icons.colorize_rounded, 'Kho khoảng 140 màu theo nhóm, màu vừa dùng, dải đậm nhạt, 12 mẫu chủ đề, tự chọn màu thẻ và màu hoàn thành'),
    (Icons.font_download_rounded, 'Chọn phông chữ: 10 kiểu, đều đủ dấu tiếng Việt'),
    (Icons.palette_rounded, 'Tự chọn màu chủ đề, ảnh nền, lưu "Chủ đề của tôi" và chia sẻ bằng mã'),
    (Icons.cloud_upload_rounded, 'Liên kết Google: sao lưu tự động lên Google Drive, đưa việc sang Google Calendar'),
    (Icons.attach_file_rounded, 'Đính kèm ảnh, tệp và ghi âm vào việc'),
    (Icons.battery_charging_full_rounded, 'Nhắc khi cắm sạc hoặc khi nối Bluetooth (xe, tai nghe)'),
    (Icons.picture_as_pdf_rounded, 'Xuất kế hoạch ra PDF để in, hoặc tệp lịch .ics'),
    (Icons.grid_view_rounded, 'Thống kê sâu: bản đồ 6 tháng, giờ làm hiệu quả theo thứ, tỉ lệ đúng hạn'),
    (Icons.event_repeat_rounded, 'Lặp hằng tháng vào "thứ 2 đầu tiên", "thứ 6 cuối cùng", "ngày cuối tháng"'),
    (Icons.bolt_rounded, 'Thêm nhanh hiểu "mỗi ngày", "thứ 2, 4, 6", "sau 30 phút", "cuối tháng", "trong 1 tiếng", "!!"'),
    (Icons.event_rounded, 'Hiện lịch Google / lịch trên máy trong tab Lịch (chỉ đọc), tạo việc từ sự kiện'),
    (Icons.touch_app_rounded, 'Nhấn giữ biểu tượng app: Thêm việc, Nói, Ghi chú, Tập trung; ô Thêm việc trong Cài đặt nhanh'),
    (Icons.verified_rounded, 'Thói quen nhắc đúng giờ, có nút Đã làm ngay trên thông báo'),
    (Icons.dashboard_rounded, 'Màn Hôm nay dạng bento: việc tiếp theo, tiến độ, đếm ngược, thói quen'),
    (Icons.swipe_rounded, 'Vuốt phải để xong, vuốt trái để hoãn; xoá nằm trong menu'),
    (Icons.calendar_view_day_rounded, 'Lịch ngày kéo thả, cảnh báo trùng giờ, gợi ý xếp lịch'),
    (Icons.widgets_rounded, 'Widget bento 2×2 / 4×2, tích xong ngay trên widget'),
    (Icons.replay_rounded, 'Nhắc lại đến khi bạn xác nhận, giờ yên tĩnh'),
    (Icons.health_and_safety_rounded, 'Tự đặt lại lời nhắc sau khi khởi động lại máy, đổi giờ hay cập nhật app'),
    (Icons.auto_stories_rounded, 'Tổng kết tuần dạng story, chia sẻ được thành ảnh'),
  ];

  static const promises = [
    (Icons.phone_android_rounded, 'Dữ liệu nằm trên máy này. Không cần tài khoản, dùng được khi không có mạng.'),
    (Icons.block_rounded, 'Không quảng cáo, không mua trong app, không thu thập dữ liệu sử dụng.'),
    (Icons.lock_rounded, 'Ghi chú bí mật được mã hoá bằng mã PIN của bạn, ngay trên máy.'),
    (Icons.backup_rounded, 'Bạn giữ toàn quyền: sao lưu ra file, xuất CSV / PDF, khôi phục bất cứ lúc nào. Google Drive chỉ dùng khi bạn tự liên kết.'),
  ];

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String text) => ListTile(
      leading: Icon(icon, color: context.colors.primary),
      title: Text(text, style: context.text.bodyMedium),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Giới thiệu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
        children: [
          const SizedBox(height: Gap.md),
          const Center(
            child: PandaScene(kind: PandaSceneKind.morning, size: 130, semanticLabel: 'Gấu trúc vẫy chào'),
          ),
          const SizedBox(height: Gap.md),
          Text(
            'ReminderT',
            textAlign: TextAlign.center,
            style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            'Phiên bản $appVersion',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: context.status.subtle),
          ),
          const SizedBox(height: Gap.sm),
          Text(
            'Mở app là thấy ngay ngày của mình: đẹp, gọn, đáng tin, chạm một lần là xong việc.',
            textAlign: TextAlign.center,
            style: context.text.bodyLarge,
          ),
          Group(title: 'Tính năng nổi bật', children: [for (final (i, t) in news) row(i, t)]),
          Group(title: 'Cam kết', children: [for (final (i, t) in promises) row(i, t)]),
          Group(
            title: 'Thông tin khác',
            children: [
              ListTile(
                leading: const Icon(Icons.bug_report_outlined),
                title: const Text('Nhật ký lỗi và gửi báo lỗi'),
                subtitle: const Text('Lỗi chỉ lưu trong máy, bạn tự chọn gửi'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => openCrashScreen(context),
              ),
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Giấy phép mã nguồn mở'),
                subtitle: const Text('Thư viện và phông chữ app sử dụng'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => showLicensePage(context: context, applicationName: 'ReminderT', applicationVersion: appVersion),
              ),
              if (context.watch<AppState>().lastStartup case (final first, final ready))
                ListTile(
                  leading: const Icon(Icons.speed_rounded),
                  title: const Text('Thời gian mở app lần gần nhất'),
                  subtitle: Text('Khung đầu tiên sau $first ms, đủ dữ liệu sau $ready ms'),
                ),
              const ListTile(
                leading: Icon(Icons.font_download_outlined),
                title: Text('Phông chữ Be Vietnam Pro'),
                subtitle: Text('SIL Open Font License 1.1'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> openAbout(BuildContext context) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AboutScreen()));
