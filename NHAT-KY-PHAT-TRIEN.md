# Nhật ký phát triển SmockPoster

Ghi theo thứ tự thời gian (2026). Mục nào có "Bài học" là điều agent sau cần nhớ.

## 05/12 – Khởi đầu: từ "Claude tự chạy" sang app cứng
- Người dùng chốt cách đăng mới: 3 khung giờ/ngày, mỗi nick 1 bài tường/khung, từ 04/12 trưa không chia sẻ group bằng Claude; app chỉ chuẩn bị và nhắc.
- Dựng khung WinForms/PowerShell 5.1: chọn hồ sơ trình duyệt (quét hồ sơ Chrome, sau đó thêm Edge), tab Kho bài viết, Luồng bài đăng, Đăng tường, Up chéo group, Kết bạn, Chuẩn hoá profile.
- Chuyển app ra Desktop (có junction từ repo dự án), đọc đường dẫn dự án từ `project-root.txt`; thêm icon, banner, watermark; nền ảnh được làm lại nhiều lần theo ý người dùng.
- **Bài học:** `.ps1` có tiếng Việt phải lưu **UTF-8 có BOM**; kiểm thử bằng `powershell -NoProfile -STA -ExecutionPolicy Bypass -File tests\Test.ps1`.

## 05–06/12 – Trải nghiệm và độ bền
- Loading overlay cho mọi nút chậm; hiệu ứng glow; splash kiểu game; thông báo khi xong; chạy việc song song bằng luồng nền (webhook bất đồng bộ `Start-AsyncWebhook`/`Complete-AsyncWebhook`).
- Mở hồ sơ thì chia đôi màn hình; sửa lỗi chọn nhầm hồ sơ.
- Ngày nghỉ làm lỡ bài → cơ chế bù: sau khi duyệt, tự tới giờ nhắc; bài chưa duyệt tự trượt sang khung kế tiếp.
- Copilot viết caption chậm → app gửi hàng loạt và **tự bắt link kết quả**.
- Nút "Duyệt tất cả" theo từng khung giờ.
- Trả lời câu hỏi quan trọng: **đóng app thì không tự đăng** (đúng thiết kế – app chỉ nhắc, người dùng đăng tay).
- Viết tài liệu 3 cấp và quy trình hằng ngày; `TINH-NANG.md`.

## 06/12 – Sự cố n8n và "Tạo bài ngày mai im lặng"
- n8n báo "Google Sheets account needs to be reconnected" từ 06/12 12:20; L1-02 (sinh lịch) lỗi nhưng app không nói gì nên bấm lâu mà "không có gì xảy ra". Người dùng kết nối lại credential lúc 16:58.
- n8n còn tự tắt lúc 17:01; app báo "Unable to connect". Khởi động lại bằng `C:\n8n\chay-n8n-mai.cmd`. Tác vụ định kỳ "Smock n8n"/watchdog trả mã `0xC0000142` — chưa xử lý triệt để (gợi ý khởi động lại Windows).
- **Làm:** `src\n8n-loi.py` (đọc-chỉ lỗi execution mới nhất từ `C:\n8n\.n8n\database.sqlite`), `src\N8nError.ps1` (chuyển lỗi thành lời hướng dẫn, ví dụ kết nối lại Google), `Watch-Generate`/`Watch-Swaps`/`Watch-SwapRequests` hiện hộp thoại lỗi và dừng.
- **Bài học:** không bao giờ để lỗi nền chìm; luôn thông báo nguyên nhân và cách sửa.

## 07/12 – Tự trượt bài chưa xác nhận + bộ kit logo
- `src\Rollover.ps1`: `Step-RollApproved` — bài "Chờ đăng" mà khung giờ đã qua (hoặc bị lỡ) thì lập tức đẩy sang ngày hôm sau, dịch +35 phút (tối đa 8 lần) nếu cùng hồ sơ có bài trong vòng 60 phút; cập nhật `duyet.json`; bài đã đăng không đụng; chưa ghi lại lên Lịch SM. Chạy ngay khi mở app và định kỳ.
- Kiểm thử: 108 pass / 0 fail. Cảnh báo: bài duyệt-chưa-xác nhận của 05/12 sẽ bị đẩy ở lần mở kế tiếp.
- Bộ kit logo + animation cho app khác (`ops/logo-animation-kit` bên repo dự án), kèm prompt cho agent.

## 08–14/12 – Chuẩn hoá nick (liên quan app, không nằm trong code app)
- Kiểm tra đổi tên nick: tất cả đang bị khoá (SM01 ~15/12, SM02 ~25/12, SM03 ~02/01, SM04 ~05/01, SM05 ~28/12, SM08 ~22/01).
- Bộ avatar/bìa thương hiệu cho SM01–SM03 (logo K-Embroidery, số +84 855 555 490) tại `thiet-ke/persona/thuong-hieu` bên repo dự án.
- Quyết định giữ nguyên ranh giới: không làm 3 hồ sơ dùng chung một khuôn mặt đổi pose để né kiểm tra.
- Điền 6 nick (SM01–05, SM08) vào các Google Sheet CRM của người dùng; 15/12 đóng gói app và đẩy lên repo này.

## Việc còn mở
- Sửa vĩnh viễn tác vụ định kỳ n8n (`0xC0000142`); app chưa ghi ngược việc "đẩy sang hôm sau" lên Lịch SM; xem lại có cần bỏ SM06/SM07 khỏi "Tạo bài ngày mai" và n8n.
- Chưa dán thử MessageBox và roll-approved trong app chạy thật sau lần sửa cuối (đã có test tự động).
