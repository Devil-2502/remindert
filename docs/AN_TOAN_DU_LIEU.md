# An toàn dữ liệu và khai báo quyền trên Play Console

Áp dụng cho bản build **không** bật phần trực tuyến (không có `env/online.json`), tức bản đang định phát hành.

## 1. Mục An toàn dữ liệu (Data safety)

Theo định nghĩa của Google, "thu thập" là gửi dữ liệu từ app ra khỏi máy tới nhà phát triển hoặc bên thứ ba. ReminderT không gửi gì về cho bạn (nhà phát triển):

- Dữ liệu chỉ xử lý trên máy thì không phải khai báo.
- Bản sao lưu người dùng tự đưa lên Google Drive của chính họ: Google cho biết nếu app không bao giờ nhận hay truy cập dữ liệu đó, và việc lưu trữ do điều khoản của nhà cung cấp đám mây điều chỉnh, thì không phải khai báo thu thập.
- Báo lỗi, file sao lưu, CSV, PDF, ảnh tổng kết chỉ ra ngoài khi người dùng tự bấm chia sẻ, đúng như họ chờ đợi. Đây là trường hợp được miễn khai báo chia sẻ.

Cách trả lời:

1. *Ứng dụng của bạn có thu thập hoặc chia sẻ loại dữ liệu người dùng bắt buộc nào không?* → **Không**.
2. Play sẽ hiện trên trang cửa hàng: "Không thu thập dữ liệu" và "Không chia sẻ dữ liệu với bên thứ ba".
3. Không cần trả lời phần mã hoá khi truyền hay yêu cầu xoá dữ liệu, vì không có dữ liệu thu thập. Chính sách quyền riêng tư vẫn ghi rõ cách xoá.

Nếu sau này bật đồng bộ trực tuyến (Supabase) hay thêm công cụ báo lỗi tự động (Sentry, Crashlytics), phải khai báo lại:

- email (đăng nhập), nội dung việc và ghi chú (chức năng ứng dụng), đã mã hoá khi truyền, có cách xoá tài khoản;
- hoặc nhật ký sự cố và chẩn đoán (crash logs, diagnostics).

## 2. Khai báo quyền

### Báo thức toàn màn hình (`USE_FULL_SCREEN_INTENT`)

Từ Android 14, Play chỉ tự cấp quyền này cho app gọi điện và app **báo thức**. Play Console sẽ hỏi trong mục Khai báo quyền toàn màn hình.

- Khuyên chọn: **ứng dụng không phải loại báo thức hay gọi điện**. ReminderT là app nhắc việc; báo thức chỉ là tuỳ chọn.
- Khi đó Android không cấp sẵn quyền. App đã xử lý trường hợp này:
  - Báo thức vẫn kêu, hiện dạng thông báo nổi.
  - Màn "Kiểm tra lời nhắc" có nút mở cài đặt để người dùng tự cho phép hiện toàn màn hình.
- Nếu muốn khai báo là app báo thức thì cần chứng minh báo thức là chức năng chính. Dễ bị từ chối, không nên.

### Báo thức chính xác (`SCHEDULE_EXACT_ALARM`)

- Không cần khai báo riêng. Từ Android 14, quyền này tắt sẵn với bản cài mới.
- App mở màn cài đặt "Báo thức và lời nhắc" cho người dùng bật. Chưa bật thì lời nhắc có thể lệch vài phút.
- Không dùng `USE_EXACT_ALARM`. Quyền đó chỉ dành cho app đồng hồ báo thức và app lịch, Play sẽ hỏi gắt.

### Các quyền khác (không cần khai báo, nhưng đã ghi trong chính sách)

| Quyền | Dùng khi nào |
|---|---|
| `POST_NOTIFICATIONS` | Hiện lời nhắc. Hỏi khi đặt lời nhắc đầu tiên. |
| `READ_CALENDAR`, `WRITE_CALENDAR` | Chỉ khi bật "Hiện lịch trên máy" hoặc "Đưa việc sang lịch". |
| `RECORD_AUDIO` | Chỉ khi ghi âm đính kèm. |
| `BLUETOOTH_CONNECT` | Chỉ khi chọn nhắc khi nối Bluetooth. |
| `USE_BIOMETRIC` | Mở khoá bằng vân tay hoặc khuôn mặt. |
| `RECEIVE_BOOT_COMPLETED`, `WAKE_LOCK`, `VIBRATE` | Đặt lại lời nhắc sau khi khởi động lại máy, rung. |
| `INTERNET` | Chỉ dùng cho Google Drive khi người dùng liên kết. |

## 3. Câu hỏi "Quyền truy cập ứng dụng" (App access)

Chọn: **Mọi chức năng đều dùng được mà không cần thông tin đăng nhập đặc biệt.** Liên kết Google là tuỳ chọn.

## 4. Quảng cáo, tài chính, sức khoẻ

- Không quảng cáo.
- Không phải app tài chính hay sức khoẻ.
- Không có giao dịch mua trong app.
