# Phần trực tuyến của ReminderT 5.0

Mặc định app chạy hoàn toàn ngoại tuyến. Mọi mục trực tuyến (Tài khoản và
đồng bộ, Chia sẻ danh sách, Chia nhỏ bằng AI) **bị ẩn** cho đến khi bạn làm các
bước dưới đây và build app với tệp cấu hình. Không có nút giả nào.

## Bạn cần chuẩn bị

| Thứ cần có | Dùng cho | Ở đâu |
|---|---|---|
| Một dự án Supabase (gói Free là đủ để thử) | Đăng nhập, đồng bộ, chia sẻ | https://supabase.com |
| `Project URL` và khóa `anon public` (hoặc "publishable") | Đặt vào `env/online.json` | Supabase > Project Settings > API |
| Khóa Claude API (`ANTHROPIC_API_KEY`) | Chỉ cho "Chia nhỏ bằng AI" | https://platform.claude.com > API Keys |
| Supabase CLI | Triển khai hàm AI | `npm i -g supabase` hoặc xem tài liệu Supabase |

Khóa `anon` là khóa công khai, được phép nằm trong app vì mọi bảng đều có RLS.
**Không bao giờ** đặt khóa `service_role` hay khóa Claude vào app hoặc vào `env/online.json`.

## Bước 1. Tạo bảng trên máy chủ

Supabase > SQL Editor > New query > dán toàn bộ `server/supabase/schema.sql` > Run.
Chạy lại nhiều lần cũng an toàn. Tệp này đã được chạy thử trên PostgreSQL 16
với một kịch bản đủ quyền Chủ / Được sửa / Chỉ xem.

## Bước 2. Bật đăng nhập bằng email

Supabase > Authentication > Providers > Email: bật. Nếu bật "Confirm email",
người dùng phải bấm thư xác nhận trước khi đăng nhập (app có báo).

5.4: có thêm nút "Tiếp tục với Google". Cách bật ở mục cuối của `docs/GOOGLE.md`.

## Bước 3. Tệp cấu hình cho app

Chép `env/online.example.json` thành `env/online.json`, điền URL và khóa anon.
Nếu chưa muốn dùng AI, xóa dòng `AI_PROXY_URL` (nút "Chia nhỏ bằng AI" sẽ ẩn).

Build hoặc chạy app kèm tệp này:

```
flutter run --dart-define-from-file=env/online.json
flutter build apk --dart-define-from-file=env/online.json
```

Build không có tham số này thì ra bản ngoại tuyến như cũ.

## Bước 4 (tùy chọn). Hàm AI "Chia nhỏ"

```
cd server
supabase login
supabase link --project-ref <ma-du-an>
supabase secrets set ANTHROPIC_API_KEY=<khoa-claude-cua-ban>
supabase functions deploy ai-breakdown
```

Hàm nằm ở `server/supabase/functions/ai-breakdown/index.ts`. Nó dùng model
`claude-opus-5-5`, trả về JSON có cấu trúc, và bật dự phòng phía máy chủ
(`fallbacks: "default"`): nếu model từ chối, Anthropic tự chạy lại bằng model dự
phòng trong cùng một lần gọi. Supabase kiểm tra mã đăng nhập trước khi chạy
hàm, nên chỉ người đã đăng nhập vào app mới gọi được (người lạ không tiêu tiền
API của bạn). Muốn đổi sang model rẻ hơn, sửa dòng `model:` trong tệp.

## Những gì được gửi đi

* Đồng bộ (chỉ khi đã đăng nhập và bật "Đồng bộ"): việc, việc con, danh sách,
  ghi chú thường, thói quen và nhật ký thói quen, ngày đếm ngược, phụ thuộc giữa
  các việc, bạn đồng hành (tên, màu, phụ kiện, phòng, điểm phát triển).
* Không bao giờ gửi: ghi chú bí mật (đổi một ghi chú sang bí mật thì bản trên
  máy chủ bị xóa), ảnh trong ghi chú, mã PIN, Hạt nắng, đồ đã mua, cài đặt.
* AI: chỉ tên việc, và phần ghi chú nếu bạn tích ô "Gửi kèm ghi chú". Mỗi lần
  bấm đều có hộp hỏi.

## Cách đồng bộ hoạt động

* Dữ liệu trên máy luôn là bản chính. Mất mạng vẫn dùng bình thường; thay đổi
  nằm chờ (ngay trong cơ sở dữ liệu, không mất khi tắt app) và gửi khi có mạng.
* Mỗi lần: kéo về trước, rồi gửi lên. Tự chạy 15 giây sau khi bạn sửa gì đó,
  khi mở app, và khi bấm "Đồng bộ ngay".
* Một việc hoặc ghi chú bị sửa ở hai máy trước khi kịp đồng bộ: app giữ nguyên
  bản trên máy và hiện mục "Sửa ở hai nơi" để chọn: Giữ cả hai / Giữ bản trên
  máy / Giữ bản từ máy khác. Các loại khác lấy bản sửa sau.
* Sửa ở một máy, xóa ở máy kia: bản đã sửa được giữ lại.
* Hạt nắng và đồ đã mua không đồng bộ, nên không thể bị nhân đôi. Bạn đồng
  hành có đồng bộ: hai máy cùng nuôi gấu trúc thì gộp làm một con, điểm phát
  triển lấy số lớn hơn (không cộng dồn), và đồng bộ không bao giờ xoá thú.
* Khôi phục từ bản sao lưu: lần đồng bộ sau so lại từ đầu, không xóa gì trên máy chủ.

## Danh sách chia sẻ

* Chủ danh sách: mở danh sách > menu > "Chia sẻ…" > tạo link mời "Được sửa"
  hoặc "Chỉ xem". Link (dạng `remindert://join/...`) được chép vào bộ nhớ tạm,
  dùng được 7 ngày.
* Người nhận: bấm vào link (nếu ứng dụng nhắn tin cho bấm link dạng
  `remindert://`), hoặc vào Cài đặt > Tài khoản và đồng bộ > "Tham gia danh sách
  bằng link mời" > dán link. Lúc nào app cũng hỏi lại trước khi tham gia.
* Việc đã xong trong danh sách chia sẻ hiện "Xong bởi <tên>".
* Chỉ xem: máy chủ từ chối mọi thay đổi; app báo rõ rằng sửa trên máy này sẽ không gửi đi.
* Rời danh sách: bạn giữ một bản sao riêng, dữ liệu của người khác không bị
  đụng tới. Chủ "Ngừng chia sẻ": mọi người khác giữ bản sao của họ.

## Chưa làm (nói thật)

* **Google Calendar**: 5.2 đọc lịch trên máy (chỉ đọc). 5.4 ghi việc một chiều vào lịch trên máy (Google tự đồng bộ). Chưa đồng bộ hai chiều qua Calendar API, vì đó là quyền nhạy cảm cần Google duyệt.
* **Nhắc theo vị trí**: chưa làm, vì Google Play xét kỹ quyền vị trí nền. 5.4 có nhắc theo ngữ cảnh khác: khi cắm sạc, khi nối Bluetooth.
* Đăng nhập bằng Google: có từ 5.4, xem `docs/GOOGLE.md`.
* Link mời là `remindert://`, nhiều ứng dụng nhắn tin không cho bấm loại link này; khi đó dán link vào app. Muốn link `https://` bấm được ở mọi nơi thì cần một tên miền (App Links).
* Đồng bộ ảnh ghi chú; đồ đã mua và Hạt nắng cố ý không đồng bộ (mỗi máy giữ riêng).
* Chưa thử với một dự án Supabase thật hay trên điện thoại thật. Lõi đồng bộ
  được kiểm thử với máy chủ giả; tệp SQL được chạy thử trên PostgreSQL 16 có giả
  lập `auth.uid()`.
