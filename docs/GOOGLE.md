# Liên kết Google cho ReminderT 5.4

Phần Google không bắt buộc. Không cấu hình thì app vẫn chạy đầy đủ, chỉ ẩn nút đăng nhập Google và sao lưu Drive.
Riêng "Đưa việc sang lịch" không cần cấu hình: nó ghi vào lịch trên điện thoại, và nếu đó là lịch Google thì Google tự đồng bộ.

## App dùng Google để làm gì

| Tính năng | Quyền xin | Ghi chú |
|-----------|-----------|---------|
| Đăng nhập Google | email, tên, ảnh | Chỉ để biết tài khoản nào |
| Sao lưu Google Drive | `drive.appdata` | Thư mục ẩn riêng của app trên Drive, app không đọc được tệp khác của bạn. Giữ 7 bản mới nhất |
| Hiện việc trong Google Calendar | Quyền Lịch của Android | Không qua Google Cloud. Ghi việc có giờ (hôm qua đến 60 ngày tới) vào lịch bạn chọn |
| Đăng nhập đồng bộ online | ID token Google | Chỉ khi bản app có Supabase (xem ONLINE.md) |

`drive.appdata` không phải quyền "nhạy cảm", nên không cần Google duyệt app. Trong lúc ứng dụng còn ở chế độ "Testing" trên Google Cloud, chỉ những tài khoản có trong danh sách Test users mới đăng nhập được.

## Cấu hình (đã làm ngày 10/12/2026)

1. Tạo dự án trên Google Cloud Console (miễn phí, không cần thẻ).
2. APIs & Services, Library: bật **Google Drive API**.
3. Google Auth Platform:
   - Audience: External.
   - Thêm email của bạn vào Test users.
4. Tạo hai OAuth client:
   - **Android**: tên gói `com.appremind.app_remind`, kèm SHA-1 của khoá ký.
   - **Web application**: không cần điền gì thêm. Client ID của client này dùng làm `serverClientId`.
5. Ghi Web Client ID vào `env/google.json` (mẫu ở `env/google.example.json`):

   ```json
   { "GOOGLE_SERVER_CLIENT_ID": "…apps.googleusercontent.com" }
   ```

6. Build kèm tệp này:

   ```
   flutter build apk --debug --dart-define-from-file=env/google.json
   ```

   Nếu cũng dùng phần online, gộp các khoá vào một tệp hoặc truyền hai lần `--dart-define-from-file`.

### Lấy SHA-1 (PowerShell trên Windows)

```
cd D:\App_Remind\android
.\gradlew signingReport
```

Copy dòng SHA1 dưới `Variant: debug`. Khi tạo khoá phát hành (`android/key.properties`, xem PHAT_HANH.md), thêm SHA-1 của khoá đó vào một Android client nữa. Khi phát hành qua Google Play, thêm cả SHA-1 trong "App signing" của Play Console.

## Lỗi hay gặp

| App báo | Nguyên nhân |
|---------|-------------|
| "Đã huỷ đăng nhập…" ngay sau khi chọn tài khoản | SHA-1 hoặc tên gói của Android client không khớp bản đang cài |
| "Cấu hình Google Cloud chưa đúng" | Sai Web Client ID, hoặc chưa tạo client Web |
| Đăng nhập được nhưng sao lưu báo cần cấp quyền | Chưa bật Drive API, hoặc bạn đã bỏ chọn quyền Drive. Bấm "Sao lưu ngay" để được hỏi lại |
| "Access blocked: app has not completed verification" | Tài khoản chưa có trong Test users |

## Đăng nhập đồng bộ online bằng Google (Supabase)

1. Supabase, Authentication, Providers: bật **Google**.
2. Ô "Client IDs" (Authorized Client IDs): dán Web Client ID ở trên. Có thể bỏ trống Client Secret khi chỉ dùng đăng nhập trên Android.
3. Bật "Skip nonce checks" (bản Android của google_sign_in không gửi nonce).
4. Trong app: Cài đặt, Trực tuyến, nút "Tiếp tục với Google". App gửi `POST /auth/v1/token?grant_type=id_token` với `provider=google`.

## Chưa làm

- Đồng bộ hai chiều trực tiếp với Google Calendar API (cần quyền nhạy cảm, Google phải duyệt). Hiện app chỉ ghi một chiều vào lịch trên máy.
- Google Tasks.
