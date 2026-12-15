# SmockPoster – mục đích, bối cảnh và những điều đã chốt

> Đọc file này trước khi sửa bất cứ thứ gì. Nó ghi lại *vì sao* app tồn tại và những quyết định đã được người dùng (Việt, K-Embroidery MKT) chốt sau nhiều vòng thử, sai, sửa. Đừng làm lại điều đã bỏ, đừng phá điều đã chốt.

## Vì sao có app này
K-Embroidery (xưởng smock/thêu) dùng các nick Facebook SM (SM01–SM05, SM08 đang chạy) để đăng bài tường, chia sẻ group, kết bạn, tìm khách shop online. Hệ thống 3 cấp:
1. **Cấp 1 – n8n** (máy cục bộ, `127.0.0.1:5678`): sinh Lịch SM, tải ảnh, làm ảnh KE Studio, ghi log, đổi content.
2. **Cấp 2 – GitHub Copilot** (repo `smock-level2-copilot`): viết caption, lọc ứng viên kết bạn.
3. **Cấp 3 – SmockPoster (app này)**: duyệt bài, mở đúng hồ sơ Chrome/Edge, chép sẵn nội dung, nhắc giờ, ghi nhật ký. Người dùng tự dán và bấm Đăng.

Trước đây cấp 3 là Claude tự điều khiển trình duyệt chạy lịch. Nó tốn rất nhiều token và dễ dính spam/khoá nick. Người dùng chốt: **"bỏ tính năng Claude tự đăng, tôi muốn nó là một app cứng."** SmockPoster ra đời từ quyết định đó (05/12/2026).

## Những điều ĐÃ CHỐT (không đổi nếu không hỏi người dùng)
- **App không tự bấm nút trên Facebook**, không cào Facebook, không đọc cookie, không tự đăng theo giờ khi app đóng. Việc đăng/chia sẻ/kết bạn do người dùng làm tay. Đây là ranh giới an toàn, không phải thiếu sót.
- Không tạo tương tác ảo, không dựng nhiều hồ sơ giả dùng chung một khuôn mặt. (Đã bàn kỹ cho "persona cụm" ngày 12–14/12: hướng đúng là 1 hồ sơ thật + Page, hoặc mỗi nick một người thật.)
- **Mỗi nick mỗi khung giờ 1 bài tường**, 3 khung giờ VN: 06–08 / 09–11 / 19–22. Từ 04/12 người dùng tự chia sẻ group.
- Số WhatsApp chung mọi nick: **+84 855 555 490**. Đổi số phải hỏi.
- MOQ nói với khách: **15 chiếc/mẫu**.
- Chuẩn nick = **tên profile Chrome** (profile đặt SMxx thì nick trong đó là SMxx).
- SM06, SM07 ngưng quản lý từ 11/12/2026; SM08 tạm ngắt trước đó. Không mở, không lên lịch.
- Bài đã duyệt mà chưa được người dùng xác nhận là đã đăng → **tự đẩy sang ngày hôm sau** để đăng lại (không bỏ rơi).
- Lỗi n8n phải **hiện thành thông báo rõ ràng** (không im lặng). Từng có lần credential Google hết hạn làm "Tạo bài ngày mai" chạy lâu rồi không có gì xảy ra — người dùng rất khó chịu, nên app phải nói thẳng lỗi và cách sửa.
- Phản hồi người dùng bằng tiếng Việt, ngắn gọn; chỉ dài khi có sự cố hoặc cần quyết định.

## Người dùng quan tâm điều gì (để làm đúng ý)
- **Cảm giác một sản phẩm thật**: loading overlay cho mọi nút chậm, splash kiểu game (LoL), hiệu ứng glow, thông báo khi xong, chạy song song nhiều việc, chia đôi màn hình khi mở hồ sơ, logo/animation dùng lại được cho app khác (`ops/logo-animation-kit` trong repo `quan-ly-facebook-sm`).
- **Không phí token, không phí công**: mọi thứ lặp lại phải thành nút bấm.
- **Không mất bài**: lịch lỡ phải tự bù, bài chưa duyệt tự trượt sang khung sau, bài chưa xác nhận sang hôm sau.
- **Tin cậy**: có kiểm thử (`tests\Test.ps1`, hiện 108 pass / 0 fail), báo lỗi trung thực, không nói "xong" khi chưa kiểm.

## Dấu ấn công sức
App này là kết quả của rất nhiều vòng làm đi làm lại trong vài ngày liên tiếp với người dùng: nền ảnh làm lại nhiều lần, chọn hồ sơ trình duyệt sai rồi sửa, Copilot chậm phải thêm tự bắt link, n8n sập/ngắt credential phải dựng watchdog và đọc lỗi từ DB, các ngày nghỉ làm lỡ bài phải thêm cơ chế bù. Mỗi dòng mã trong `src/` có lý do từ một sự cố hoặc yêu cầu thật; hãy đọc `NHAT-KY-PHAT-TRIEN.md` trước khi "dọn dẹp" thứ trông thừa.

## Đọc tiếp
- `NHAT-KY-PHAT-TRIEN.md` – các mốc phát triển và bài học.
- `KET-NOI.md` – sơ đồ kết nối n8n / Copilot / app, hồ sơ Chrome/Edge, xử lý sự cố.
- `TINH-NANG.md` – tính năng hiện có. `README.md` – cách mở và dùng hằng ngày.
