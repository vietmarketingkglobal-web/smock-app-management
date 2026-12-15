# SmockPoster – cấp 3 mới

App Windows (PowerShell 5.1 + WinForms): duyệt bài, đăng tường, up chéo group, kết bạn, chuẩn hoá profile, bằng đúng hồ sơ Chrome.

## Mở app
Nháy đúp `Start.cmd`. Mở lên là tab **Kho bài viết** và tự đồng bộ lịch n8n. Thư mục app nằm ở Desktop (`app\SmockPoster` trong dự án là liên kết trỏ tới đó). `project-root.txt` cạnh app ghi đường dẫn thư mục dự án cho kho bài, ảnh bìa, nhật ký; chuyển dự án thì sửa file này.

## App làm gì, bạn làm gì
App **không tự bấm nút trên Facebook**, không cào Facebook, không đọc cookie. App chuẩn bị dữ liệu, mở đúng hồ sơ, chép sẵn, giữ nhịp và ghi nhật ký; bạn dán và bấm Đăng / Lưu / Add friend.

## Hằng ngày
| Ai | Việc |
|---|---|
| n8n | Sinh Lịch SM, tải ảnh gốc, làm ảnh KE Studio (22:00) |
| Copilot | Viết 3 bản caption; lọc ứng viên kết bạn |
| App | Ghép khối liên hệ cố định (WhatsApp 490, web, Instagram, Facebook), giữ kho duyệt, luồng đăng, ghi Nhật Ký SM |
| Bạn | Duyệt bài, đăng, chia sẻ, kết bạn |

## Kho bài viết
*Đồng bộ n8n* → *Gửi Copilot viết (tất cả bài chờ)* → khi xong, chọn bản caption, sửa, bỏ ảnh không dùng → **Duyệt**. Chỉ bài đã duyệt mới vào *Luồng bài đăng*.
*Tạo bài mới…*: chọn thư mục ảnh gốc (+ `caption.txt` hoặc caption trong clipboard), app chạy KE Studio. Cần Node.js.

Bấm vào ảnh để phóng to; **↻ Tạo lại ảnh này** làm lại đúng ảnh đó. **⇄ Đổi content khác** bỏ hẳn content: n8n (L1-10) chọn content khác, sửa Lịch SM, gói lại (L1-03), rồi app tự gửi Copilot viết caption mới. Chỉ dùng cho bài có trong Lịch SM và chưa đăng.

## Hẹn giờ
Tab Kho bài viết chia 3 khung **Sáng 06–08 · Trưa 09–11 · Tối 19–22** (mỗi khung một màu, ô *Khung giờ* để lọc). Bấm **✔ Duyệt** là bài tự hẹn đúng giờ trong Lịch SM.
**⏰ Duyệt + hẹn giờ** (tab Kho bài viết) hoặc **⏰ Hẹn giờ** (tab Luồng bài đăng). Đến giờ app kêu, mở đúng hồ sơ, chép caption và hiện cửa sổ nhắc; **bạn dán, thêm ảnh và bấm Đăng**, rồi dán link để ghi nhật ký. Phải để máy thức và app mở; trễ quá 30 phút thì đánh dấu LỠ.

## Đăng tường / Up chéo
Nút đánh số theo thứ tự. Chia sẻ: 5 group, nghỉ 3 phút ± 33 giây, 5 group; tối đa 10 mỗi bài. Facebook chặn → bấm nút chặn, khoá đến hết ngày.

## Kết bạn
Nguồn ứng viên: *Dán ứng viên* (mỗi dòng `Tên | ghi chú công khai | link trang cá nhân`) hoặc sheet **Add Friend**. *Gửi Copilot lọc* chỉ gửi tên + ghi chú (không link, không số điện thoại / email). Tối đa **3 lời mời / hồ sơ / ngày**, cách nhau 20 phút (sửa ở đầu `src\Friends.ps1`).

## Chuẩn hoá profile
*Thêm nhiều hồ sơ…* → điền tên smock, nơi sống → kéo file ảnh đại diện vào dòng → *Tạo ảnh bìa* (khung `thiet-ke\anh-bia`, cần Python + Pillow) → *Việc kế tiếp (mọi hồ sơ)* đi lần lượt: ảnh đại diện, bìa, tiểu sử, nơi sống, công việc, liên hệ. Phần Giới thiệu có thể điền tự động bằng extension **Edit Profile FB**.

## Hồ sơ Chrome
Chỉ đọc `Local State`. Tên Chrome gốc hoặc tên tự đặt chứa `die` → loại (`Test-DieName`). Lỡ đặt nhầm: xoá dòng trong `%LOCALAPPDATA%\SmockPoster\profiles.json`. Chỉ Chrome (SM03 chạy Edge chưa dùng được).

## Dữ liệu
`%LOCALAPPDATA%\SmockPoster\`: profiles, queue, groups, blocked, friends, kits (.json), avatars, covers. Trạng thái duyệt: `anh-dang-bai\<mã>\duyet.json`.

## Mã nguồn / kiểm thử
`src\`: Profiles, Tasks, Content, Friends, ProfileKit (logic) · UI*.ps1 (giao diện).
`powershell -NoProfile -ExecutionPolicy Bypass -File tests\Test.ps1`

Logo K-Global: `assets\` (icon, dải đầu trang, logo chìm), `src\Theme.ps1`. Lối tắt màn hình `SmockPoster.lnk`; chuyển thư mục app thì dùng `Start.cmd`.

## Tạo bài ngày mai, 3 khung giờ
- Tab Kho: **★ Tạo bài ngày mai (8 nick × 3)** → n8n L1-02 (webhook smock-tao-bai-mai) xếp lịch, L1-03 gói ảnh, app gửi Copilot viết. Bài đã có trong lịch giữ nguyên, chỉ thêm phần thiếu. Bấm lúc 0–4h thì tính là hôm nay.
- Khung 1/2/3 mặc định 06–08, 09–11, 19–22; **⚙ Chỉnh khung giờ** để đổi (lưu slots.json, gửi sang n8n khi bấm tạo bài).
- Đang tạo bài / đổi content / làm ảnh: màn chờ con chim K-Global vỗ cánh.
