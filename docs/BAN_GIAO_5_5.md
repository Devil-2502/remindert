# Bàn giao ReminderT 5.5.0 (build 13)

Ngày 13/12/2026. Làm trên nền mã đã đồng bộ từ máy (gồm các phần bạn tự sửa: gấu trúc 3D/Rive, widget Bạn đồng hành, FocusCompanion…).

## Đã làm

| Yêu cầu | Trạng thái | Ở đâu |
|---|---|---|
| Ghi lỗi khi app crash, gửi báo lỗi | Xong | `lib/data/crash_log.dart`, `lib/screens/crash_screen.dart`, `CrashFile.kt`, `main.dart` |
| Mật khẩu cho file sao lưu | Xong | `lib/data/backup_crypto.dart`, `screens/backup.dart`, `app_state.dart` |
| Nhập .ics, Google Tasks, Todoist, CSV, danh sách chữ | Xong | `lib/data/task_import.dart`, `lib/screens/import_screen.dart` |
| Widget theo màu tự chọn | Xong (Android 12+) | `lib/ui/widget_colors.dart`, `WidgetTheme.kt`, `WidgetThemeMap.kt` (tự sinh) |
| Gợi ý tính năng cho người mới | Xong | `lib/ui/feature_tips.dart`, `main.dart` |
| Tài liệu CH Play | Xong | `docs/PHAT_HANH.md`, `docs/CHINH_SACH_BAO_MAT.md`, `docs/privacy_policy.html`, `docs/MO_TA_CUA_HANG.md`, `docs/AN_TOAN_DU_LIEU.md` |
| Tiếng Anh | Để bản 5.6 | |

Sửa thêm: hai chỗ tràn chữ ở cỡ chữ lớn hoặc màn hẹp, đều do giao diện mới: tiêu đề "Âm thanh nền" ở màn Tập trung, và hàng "Thêm nhanh / Nhiều việc".

## Ghi chú kỹ thuật

- **Nhật ký lỗi:**
  - Nằm ở `databases/crash/dart.jsonl` và `android.jsonl`, giữ 30 dòng gần nhất.
  - Bắt bằng `FlutterError.onError`, `PlatformDispatcher.onError` và `Thread.setDefaultUncaughtExceptionHandler` (ReminderTApp).
  - Setting `crash_seen` ghi lần báo gần nhất.
  - Không gửi gì tự động, nên An toàn dữ liệu vẫn là "không thu thập".
- **Mật khẩu sao lưu:**
  - PBKDF2-SHA256 120.000 vòng, AES-256-GCM, nội dung nén gzip, bọc trong `{"format":"remindert-encrypted",…}`.
  - Khoá đã sinh cất trong flutter_secure_storage (`backup_key_v1`). Mật khẩu không được lưu.
  - Chỉ mã hoá bản ra ngoài máy: file tự lưu, thư mục chép ra, Drive. Bản tự động trong máy và bản dự phòng khi khôi phục vẫn để thường.
- **Nhập việc:**
  - Múi giờ .ics: Z (UTC) đọc đúng mọi nơi. Các múi châu Á cố định (Hồ Chí Minh, Bangkok, Singapore, Tokyo…) đọc đúng. Múi khác coi như giờ máy.
  - Lặp YEARLY đổi thành "mỗi 12 tháng".
  - Kiểu lặp chưa hỗ trợ (theo giờ, nhiều thứ trong tháng) chỉ thêm lần đầu, có cảnh báo.
- **Widget màu app:**
  - Setting `widget_colors` (`app` / `system`). Payload có khối `theme` {light, dark}.
  - Kotlin tô bằng `setColorStateList(..., "setBackgroundTintList")` và `setTextColor`, chỉ trên API 31+.
  - Khi sửa layout widget, chạy lại `python3 tool/gen_widget_theme.py`: nó gán id cho view có màu và sinh lại `WidgetThemeMap.kt`.
- **Mẹo:** các setting `tips_on`, `tips_seen`, `tips_day`. Chỉ hiện khi đã qua phần giới thiệu, mỗi ngày tối đa một mẹo, không hiện cùng lúc với thanh báo lỗi.

## Kiểm tra

- `flutter analyze`: sạch.
- `flutter test`: xem số liệu trong tin nhắn bàn giao.
- Kotlin đã kiểm tra kiểu trong container.
- Chưa chạy trên điện thoại. Danh sách thử ở `docs/KIEM_TRA_TREN_MAY.md`, mục 11.
