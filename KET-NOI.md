# SmockPoster ↔ n8n ↔ Copilot: toàn bộ đường kết nối

Cập nhật 06/12/2026. App (cấp 3) **không gọi Facebook**; nó chỉ đọc/ghi file, gọi n8n qua localhost, đọc Google Sheet công khai, và nhắc người dùng tự đăng.

## 1. Sơ đồ

```
Google Sheet chính ──(đọc CSV gviz)──────────────► SmockPoster (app, Desktop)
   ▲  ▲                                              │  │  │
   │  └─ L1-01 ghi log ◄── webhook smock-log ◄───────┘  │  │ (ghi log sau khi đăng)
   │                                                     │  │
n8n (C:\n8n, 127.0.0.1:5678) ◄── webhook smock-tao-bai-mai / smock-doi-content ◄─┘  │
   │  L1-02 xếp lịch → L1-03 gói bài (ảnh KE Studio)                                  │
   │  L1-06 ghi inbox / kéo outbox (git)                                              │
   ▼                                                                                  ▼
C:\smock-level2-copilot (inbox → Copilot CLI → outbox/done) ──► app đọc caption ──► người dùng duyệt, tự đăng
```

## 2. Các điểm nối (app ↔ bên ngoài)

| # | Hướng | Cái gì | Ở đâu trong app |
| --- | --- | --- | --- |
| 1 | App → n8n | Webhook `POST http://localhost:5678/webhook/smock-tao-bai-mai` (nút **Tạo bài ngày mai**; body `day`, `slots`) | [Content.ps1](../../Users/admin/Desktop/SmockPoster/src/Content.ps1) `Request-Generate`, [UI.Generate.ps1](../../Users/admin/Desktop/SmockPoster/src/UI.Generate.ps1) |
| 2 | App → n8n | Webhook `POST …/webhook/smock-doi-content` (nút **Đổi content**) | [Content.ps1](../../Users/admin/Desktop/SmockPoster/src/Content.ps1) `Start-ContentSwap`, `Begin-/Finish-ContentSwap` |
| 3 | App → n8n | Webhook `smock-log` (ghi Nhật Ký SM + Done/URL vào Lịch SM) qua `tools\ghi-log-webhook.ps1` | [Tasks.ps1](../../Users/admin/Desktop/SmockPoster/src/Tasks.ps1), [ghi-log-webhook.ps1](../tools/ghi-log-webhook.ps1) |
| 4 | Google Sheet → App | Đọc CSV công khai `…/gviz/tq?tqx=out:csv&sheet=<tab>`: **Lịch SM** (A1:H20000), **Join Group SM** (A2:M500), **Add Friend** (A2:C3000) | [Content.ps1](../../Users/admin/Desktop/SmockPoster/src/Content.ps1) `Sync-Schedule`, [Tasks.ps1](../../Users/admin/Desktop/SmockPoster/src/Tasks.ps1), [Friends.ps1](../../Users/admin/Desktop/SmockPoster/src/Friends.ps1) |
| 5 | App → Copilot | Ghi `C:\smock-level2-copilot\inbox\captions\CAP-yyyymmdd-nnn.json` (nút **Gửi Copilot viết**, `variants = 3`, đã gỡ số điện thoại/email khỏi caption nguồn) | `New-CaptionJob` |
| 6 | Copilot → App | Đọc `outbox\captions\<TaskId>.json` hoặc `done\<TaskId>.json`, ghép vào khuôn caption cố định, trạng thái "Chờ duyệt" | `Receive-Caption`, `Watch-Work` (8 giây/lần khi Copilot đang chạy) |
| 7 | App → Copilot | Lô lọc kết bạn: `inbox\…` (chỉ tên + ghi chú, không gửi link) | [Friends.ps1](../../Users/admin/Desktop/SmockPoster/src/Friends.ps1) |
| 8 | App ↔ ổ đĩa | Gói bài `C:\claude remote\anh-dang-bai\<mã>\` (`caption.txt`, ảnh, `duyet.json`, `caption-remake.txt`) | `Get-ProjectPaths`, đường gốc trong `project-root.txt` |
| 9 | App → máy | Mở Chrome/Edge đúng hồ sơ (`Open-InProfile`), xếp cửa sổ chia đôi, chép caption/ảnh vào clipboard | [UI.Snap.ps1](../../Users/admin/Desktop/SmockPoster/src/UI.Snap.ps1) |
| 10 | App → KE Studio | Làm lại ảnh (**Tạo lại ảnh**) chạy `node tools\ke-studio-remake.mjs` | [ke-studio-remake.mjs](../tools/ke-studio-remake.mjs) |

Token webhook: biến môi trường người dùng `SMOCK_LOG_TOKEN` (gửi qua header `x-smock-token`). Luôn dùng `127.0.0.1`/`localhost`, n8n chỉ nghe trong máy.

## 2b. Hồ sơ Chrome và Edge (điểm nối #9 chi tiết)

Code: [Profiles.ps1](../../Users/admin/Desktop/SmockPoster/src/Profiles.ps1). App **chỉ đọc**, không ghi gì vào dữ liệu trình duyệt, không đọc cookie hay mật khẩu.

| Việc | Cách làm |
| --- | --- |
| Tìm hồ sơ Chrome | Đọc `%LOCALAPPDATA%\Google\Chrome\User Data\Local State` → `profile.info_cache` (mỗi khoá là thư mục `Default`, `Profile 1`, `Profile 10`…, kèm `name` do bạn đặt, vd "SM05") |
| Tìm hồ sơ Edge | Như trên với `%LOCALAPPDATA%\Microsoft\Edge\User Data\Local State`; khoá có tiền tố `edge:` (vd `edge:Default`) để không trùng Chrome; hiển thị thêm "· Edge" (SM03 chạy Edge) |
| Bỏ qua | `Guest Profile`, `System Profile`, thư mục không tồn tại; tên chứa "die" (không phân biệt hoa thường); hồ sơ bạn tự loại trừ (`excluded.json`) |
| Tên tuỳ chỉnh | `profiles.json` trong `%LOCALAPPDATA%\SmockPoster` ghi đè tên hiển thị; trùng tên thì hiện kèm thư mục `[Profile 2]` |
| Quét lại | Nút **Quét hồ sơ**; còn `Resolve-UsableProfile` quét lại từ đĩa ngay trước mỗi lần mở, hồ sơ mất/bị loại thì báo lỗi |
| Mở trang | `Open-InProfile`: tìm `chrome.exe`/`msedge.exe` (registry App Paths → Program Files → LocalAppData) rồi chạy `--profile-directory="<thư mục>" "<url>"`. Chỉ nhận link `https://…facebook.com` |
| Chia đôi màn hình | [UI.Snap.ps1](../../Users/admin/Desktop/SmockPoster/src/UI.Snap.ps1): chờ cửa sổ `chrome`/`msedge` lên trước, đặt nửa phải; app nửa trái |
| Nick ↔ hồ sơ | Chuẩn là **tên profile Chrome** ("SMxx"); `Get-ProfileItem` ([Tasks.ps1](../../Users/admin/Desktop/SmockPoster/src/Tasks.ps1)) chọn bài đến hạn của nick trong hồ sơ đang chọn. Danh sách: SM01 = Profile 1, SM02 = Profile 2, SM03 = Edge, SM04 = profile "SM04", SM05 = Profile 10, SM06 = Profile 13 (SM07 Profile 12, SM08 Profile 4 đang tạm ngắt) |

Hồ sơ đăng nhập sẵn Facebook của từng nick nằm trong chính thư mục hồ sơ đó; app không đăng nhập hộ. Bị đăng xuất hay checkpoint thì bạn tự xử lý.

## 3. n8n (cấp 1) — workflow liên quan

Thư mục [n8n/level1](../n8n/level1/README.md); sinh từ [build_level1.py](build_level1.py) (`py -I -X utf8 ops/build_level1.py`, không sửa tay JSON), kiểm bằng [test_level1.js](test_level1.js).

| Workflow | Kích hoạt | Việc | Nối với app |
| --- | --- | --- | --- |
| [L1-01](../n8n/level1/L1-01-webhook-ghi-log.json) | Webhook `smock-log` | Ghi Nhật Ký SM, Done/URL vào Lịch SM, chống trùng bằng Mã log | Điểm #3 |
| [L1-02](../n8n/level1/L1-02-sinh-lich.json) | Cron 21:30 + webhook `smock-tao-bai-mai` | Sinh Lịch SM (3 khung/ngày, giữ chỗ content Kxxx, giãn cách) | Điểm #1, đọc lại qua #4 |
| [L1-03](../n8n/level1/L1-03-chuan-bi-goi-bai.json) | Cron 22:00 + 05:25 bù + webhook `smock-goi-bai` | Tạo `anh-dang-bai\Kxxx\` : caption.txt + ảnh JPG 2048px (+ remake KE Studio) → "Gói sẵn" | Điểm #8 |
| [L1-06](../n8n/level1/L1-06-cau-noi-cap-2.json) | 22:15, 08:35 (bù), 06:30/09/11/14/16 | `git pull` → viết việc vào `inbox` → `git commit + push`; sáng kéo `outbox`, kiểm, ghi sheet | Điểm #5–#6 (cầu nối gián tiếp) |
| [L1-10](../n8n/level1/L1-10-doi-content.json) | Webhook `smock-doi-content` | Chọn content mới chưa dùng, sửa dòng Lịch SM, gọi L1-03 gói lại | Điểm #2 |
| L1-04/05/07/08 | Cron | Báo cáo, kiểm hợp đồng, heartbeat/sao lưu, tiến độ realtime | Không nối trực tiếp app |

Giám sát: [n8n-watchdog.ps1](../tools/n8n-watchdog.ps1). Cài đặt/bàn giao: [BAN-GIAO-N8N-CHO-CAP-2.md](BAN-GIAO-N8N-CHO-CAP-2.md), [DONG-BO-MAY-CONG-TY.md](DONG-BO-MAY-CONG-TY.md).

## 4. Copilot (cấp 2) — repo `C:\smock-level2-copilot`

- Luật bắt buộc: `.github/copilot-instructions.md` (AGENTS.md chỉ trỏ tới đó).
- Thư mục: `inbox\` (việc chờ) → [scripts\run-level2.ps1](../../../smock-level2-copilot/scripts/run-level2.ps1) → `outbox\` (kết quả) → `done\` (đã xử lý); `schemas\` + [validate.py](../../../smock-level2-copilot/scripts/validate.py) kiểm đầu ra; `logs\` + khoá `logs\.lock`.
- `run-level2.ps1`: `-MaxTasks 30`, `-Parallel 3` (mỗi việc một Start-Job, log gộp, validate + `git add` tuần tự).
- Hai đường vào inbox: (a) **app ghi trực tiếp** (điểm #5, nhanh nhất, caption mới hiện trong app khi Copilot xong); (b) **L1-06** ghi từ Lịch SM/Pool Content (batch tối).
- Đầu ra caption: 3 biến thể; app ghép vào khuôn cố định (thân bài + WhatsApp +84 855 555 490 + hashtag), `Approve-Package` chặn caption thiếu số WA hoặc còn mã Kxxx.

## 5. Một ngày chạy qua các đường nối

1. **21:30** L1-02 xếp lịch ngày mai (hoặc bấm **Tạo bài ngày mai** → #1).
2. **22:00** L1-03 gói ảnh + caption nguồn vào `anh-dang-bai` (#8); **22:15** L1-06 đẩy việc caption sang `inbox`.
3. Copilot viết (3 song song) → `outbox`; app nhận (#6), bài sang "Chờ duyệt".
4. Sáng: người dùng duyệt (**Duyệt cả khung n**), có thể **Tạo lại ảnh** / **Đổi content** (#10, #2) — chạy song song, hàng bài sáng nổi, xong có chuông.
5. Đến giờ: app nhắc (#9 mở trình duyệt chia đôi, chép caption/ảnh); người dùng tự dán + bấm Đăng, dán link bài; app ghi log qua n8n (#3).
6. **18:00** L1-04 báo cáo; **06:30/21:50** L1-05 kiểm hợp đồng.

## 6. Khi đứt đường nào

| Triệu chứng | Kiểm |
| --- | --- |
| "Không gọi được n8n" | dịch vụ n8n (NSSM), workflow L1-02/L1-10 đang bật, `SMOCK_LOG_TOKEN` |
| Caption mãi không về | `inbox\captions` còn file? `logs\` của Copilot; `run-level2.ps1` có đang chạy (`logs\.lock`); bấm **Nhận kết quả** |
| Lịch trống | đọc gviz được không (sheet còn chia sẻ link?), tab **Lịch SM** đúng tiêu đề cột ([contract.json](contract.json)) |
| Không ghi log | webhook `smock-log` → tự rơi về DỰ PHÒNG ([ghi-log.ps1](../tools/ghi-log.ps1)) |
| Đổi content treo | `duyet.json` trạng thái "Đang đổi content" quá 8 phút → app tự khôi phục bản sao lưu |

Tài liệu liên quan: [KIEN-TRUC-3-CAP.md](KIEN-TRUC-3-CAP.md), [LUONG-3-CAP.md](LUONG-3-CAP.md), [BAN-GIAO-CAP-3.md](BAN-GIAO-CAP-3.md), [TINH-NANG.md](../../../Users/admin/Desktop/SmockPoster/TINH-NANG.md).
