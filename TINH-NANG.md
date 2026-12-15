# SmockPoster – Tính năng hiện có

App Windows quản trị bài đăng K-Embroidery. Mở bằng lối tắt **SmockPoster** trên Desktop hoặc `Start.cmd`.

## 1. Khung chung
- Giao diện nhận diện K-Global: icon, dải đầu trang, logo chìm, nút viền đỏ.
- Bấm icon là hiện ngay màn khởi động có chim K-Global vỗ cánh, tắt khi app sẵn sàng.
- Mở app là quét hồ sơ và đồng bộ lịch n8n.
- Dòng trạng thái ở cuối cửa sổ báo kết quả và lỗi.
- Mọi thao tác làm đứng app quá 1 giây đều hiện chim K-Global vỗ cánh. Việc chạy nền (Copilot, KE Studio, n8n) có chim nhỏ ở dòng trạng thái.

## 2. Hồ sơ trình duyệt (cột trái)
- Đọc danh sách hồ sơ **Chrome và Edge**.
- **Quét hồ sơ**: đọc lại danh sách.
- **Đổi tên**: đặt tên hiển thị riêng trong app.
- **Chọn ngẫu nhiên** một hồ sơ.
- **Loại trừ hồ sơ…**: tick các hồ sơ không dùng, bỏ tick để dùng lại.
- Hồ sơ có tên chứa `die` tự bị loại.
- **Mở Facebook** đúng hồ sơ đang chọn.

- **Chia đôi màn hình** (bật sẵn): mỗi nút mở Facebook xếp app bên trái, trình duyệt bên phải.

## 3. Tab Kho bài viết (duyệt)

### Tạo và đồng bộ
- **★ Tạo bài ngày mai (8 nick × 3)**: xếp lịch, tải và làm lại ảnh, gửi Copilot viết caption. Ngày đã có lịch thì chỉ thêm bài còn thiếu. Bấm trong khoảng 0–4h thì tính là hôm đó.
- **Đồng bộ n8n**: lấy bài đăng tường trong Lịch SM.
- **Tạo bài mới…**: tạo bài từ thư mục ảnh gốc, caption lấy từ `caption.txt` hoặc clipboard.
- **Gửi Copilot viết (tất cả bài chờ)**: Copilot viết 3 bản caption cho mỗi bài.
- **Nhận kết quả**: lấy caption Copilot đã viết.

### Khung giờ
- 3 khung, mặc định **Khung 1** 06:00–08:00, **Khung 2** 09:00–11:00, **Khung 3** 19:00–22:00.
- Nút lọc theo khung, mỗi nút hiện số bài đã duyệt trên tổng số.
- **⚙ Chỉnh khung giờ**: đổi giờ hoặc về mặc định.
- Cột **Việc**: bài đang xử lý (đổi content, tạo lại ảnh, Copilot viết) nhấp nháy màu vàng; xong thì nhấp nháy xanh kèm âm báo và nháy nút app trên thanh tác vụ, cho tới khi bạn bấm vào dòng đó. Lỗi thì đỏ.
- Danh sách xếp theo giờ đăng, mỗi khung một màu, gồm giờ, khung, mã bài, nick, trạng thái.

### Ảnh
- Bấm ảnh để phóng to: lăn chuột để thu phóng, kéo để di chuyển, bấm đúp để vừa khung hoặc 100%, Esc để đóng.
- Chuyển ảnh trước, sau và xem **ảnh gốc**.
- **↻ Tạo lại ảnh**: làm lại đúng ảnh đó bằng KE Studio, chạy nền. Tối đa 3 việc chạy song song (ảnh, content, Copilot); việc thừa xếp hàng, hai việc cùng một bài chạy lần lượt.
- **Khôi phục bản trước**.
- **Bỏ ảnh đang chọn**.
- **Tạo ảnh KE Studio** cho cả bài.
- **Mở KE Studio** để làm tay.

### Caption và duyệt
- Chọn một trong các bản caption và sửa trực tiếp.
- Caption tự ghép khối liên hệ cố định: WhatsApp +84 855 555 490, website, Instagram, Facebook, hashtag.
- Chỉ duyệt được khi bài có ảnh, caption có số WhatsApp chung và không còn mã bài nội bộ.
- **✔ Duyệt**: đưa bài vào luồng đăng và tự hẹn theo giờ trong Lịch SM.
- **✔✔ Duyệt tất cả**: nút đổi tên theo bộ lọc khung giờ, đang xem Khung 2 thì thành **Duyệt cả Khung 2** và chỉ duyệt các bài của khung đó. Duyệt mọi bài đang chờ duyệt (bản 1, riêng bài đang chọn dùng bản đang hiện) và hẹn giờ theo Lịch SM; bài lỗi được liệt kê để xem.
- **⏰ Duyệt + hẹn giờ**: duyệt và chọn giờ khác.
- **⇄ Đổi content khác**: thay hẳn content, cập nhật Lịch SM, làm ảnh mới và viết caption mới. Content cũ được cất trong thư mục `bo` của bài.
- **Bỏ bài**. Bài chưa duyệt mà khung giờ đã qua tự dời sang khung trống kế tiếp của nick đó (có thể sang ngày sau); bài còn nằm đó là bài bạn chưa xem. Duyệt trễ mà khung còn thì bài đăng sau vài phút.

## 4. Tab Luồng bài đăng
- Danh sách bài đã đưa vào luồng: giờ đăng, hồ sơ, mã bài, trạng thái, link bài.
- **Thêm gói bài…** từ thư mục.
- **⏰ Hẹn giờ**, **Bỏ hẹn**, **Xoá bài** (không xoá file).
- Bài đang hẹn có dấu ⏰, bài trễ quá 30 phút ghi **LỠ**.

## 5. Nhắc đến giờ đăng
- Đến giờ app kêu, mở đúng hồ sơ, chép sẵn caption và hiện cửa sổ nhắc.
- Trong cửa sổ: **Chép caption**, **Chép ảnh**, **Mở thư mục ảnh**, **Mở Facebook**, **Nhắc lại sau 10 phút**.
- Dán link rồi bấm **✔ Đã đăng** để ghi Nhật ký SM.
- Người dùng tự dán và bấm Đăng trên Facebook. Máy cần thức và app cần mở.

## 6. Tab Đăng tường
1. Mở trang cá nhân.
2. Chép caption.
3. Chép ảnh (hoặc mở thư mục ảnh).
4. Dán link và đánh dấu đã đăng tường, ghi Nhật ký SM.

## 7. Tab Up chéo group
- **Lấy group từ sheet** (group nick đã join), **Dán danh sách group**, **Bỏ group**.
- **Mở bài + chép tên group**, người dùng tự chia sẻ, rồi bấm **Đã chia sẻ group này**.
- Tối đa 10 group mỗi bài, chia 2 đợt 5 group, nghỉ khoảng 3 phút giữa 2 đợt.
- **Facebook chặn / cảnh báo**: khoá chia sẻ của hồ sơ đến hết ngày.

## 8. Tab Kết bạn
- **Dán ứng viên** hoặc **Lấy từ sheet Add Friend**, tự bỏ trùng, không lưu email và số điện thoại.
- **Gửi Copilot lọc** (chỉ gửi tên và ghi chú), **Nhận kết quả lọc**.
- **Giữ** hoặc **Loại** ứng viên.
- **Mở trang người này**, người dùng tự bấm Add friend hoặc Follow, rồi ghi lại kết quả.
- Tối đa 3 lời mời mỗi hồ sơ mỗi ngày, cách nhau 20 phút.
- **Facebook chặn kết bạn**: khoá kết bạn của hồ sơ đến hết ngày.

## 9. Tab Chuẩn hoá profile
- **Thêm nhiều hồ sơ…**, điền tên smock, tiểu sử, nơi sống.
- Chọn hoặc kéo thả ảnh đại diện, **Tạo ảnh bìa** hàng loạt, xem ảnh bìa.
- Các bước: ảnh đại diện, ảnh bìa, tiểu sử, nơi sống, công việc, liên hệ.
- **Mở bước + chép**, **Xong bước**, **Việc kế tiếp (mọi hồ sơ)**.
- Cảnh báo tiểu sử quá 101 ký tự hoặc có số điện thoại khác số chung.

## 10. Kết nối và dữ liệu
- **n8n**: sinh Lịch SM, tải ảnh, làm ảnh KE Studio, tạo bài theo yêu cầu, đổi content.
- **Copilot**: viết caption, lọc ứng viên kết bạn.
- **Google Sheet**: đọc Lịch SM, Join Group SM, Add Friend; ghi Nhật ký SM.
- Dữ liệu app: `%LOCALAPPDATA%\SmockPoster\`.
- Bài viết: `C:\claude remote\anh-dang-bai\<mã bài>\`.

## 11. Yêu cầu
Windows, PowerShell 5.1, Chrome hoặc Edge, Node.js (làm ảnh), Python và Pillow (ảnh bìa), n8n đang chạy trên máy.
