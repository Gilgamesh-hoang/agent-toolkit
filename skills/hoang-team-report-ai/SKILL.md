---
name: hoang-team-report-ai
description: Gom Daily Report của cả team từ channel report trên xperc chat (self-hosted) thành một báo cáo tổng hợp, gom theo từng nhân viên và chỉ ra ai thiếu report ngày nào. Chạy được cả DAILY (một ngày) lẫn WEEKLY (khoảng nhiều ngày). Dùng khi người dùng nói "báo cáo ngày", "daily report", "report hôm nay", "báo cáo tuần", "weekly report", "tổng hợp report team", "gom daily report", "report từ ngày X đến ngày Y", hoặc yêu cầu tương đương — kể cả khi không nhắc chữ "skill".
---

# Hoang Team Report AI

Nguồn dữ liệu là **xperc chat** (self-hosted), thread cố định `6a8ebf15caa46e3c3d2fd436` —
channel `g-phu&hoang-ai-team-report`. Không đọc file local: report chỉ nằm trên server.

Cần biến môi trường `XPERC_CHAT_TOKEN` (JWT của xperc chat) và tài khoản đó phải là thành
viên channel trên, nếu không API trả 403.

## 0. Xác định chế độ DAILY hay WEEKLY

- **DAILY** — người dùng muốn report của **một ngày** ("báo cáo ngày", "report hôm nay",
  "report ngày 4/9"). Lấy đúng ngày đó.
- **WEEKLY** — người dùng muốn **khoảng nhiều ngày** ("báo cáo tuần", "từ X đến Y",
  "tuần này", "tuần trước"). Lấy cả khoảng.
- Không nói rõ → mặc định **WEEKLY** (thứ 2 → thứ 6 tuần hiện tại).

Chế độ quyết định cách gọi script (bước 1) và nơi ghi file (bước 3).

## 1. Lấy dữ liệu

Script nằm cạnh file này, mặc định `~/.claude/skills/hoang-team-report-ai/scripts/xperc-fetch-reports.py`.
Nó tự tính khoảng ngày, phân trang, lọc report và tải các file `.md` về một thư mục tạm:

```bash
~/.claude/skills/hoang-team-report-ai/scripts/xperc-fetch-reports.py [START] [END]
```

Quy đổi mọi cách viết ngày (`24/8`, `hôm nay`, `tuần trước`) về `YYYY-MM-DD` trước khi gọi;
chạy `date` nếu cần biết hôm nay. Truyền tham số theo chế độ:

- **DAILY** → truyền **cùng một ngày hai lần**: `xperc-fetch-reports.py 2026-09-04 2026-09-04`.
  Script lấy đúng report trong ngày đó.
- **WEEKLY có khoảng** → truyền START và END.
- **WEEKLY không có ngày** → gọi không tham số; script lấy thứ 2 → thứ 6 tuần hiện tại.

(Truyền đúng một tham số → script lấy trọn tuần chứa ngày đó — dùng khi người dùng đưa một
ngày nhưng muốn cả tuần.)

Script in ra `KHOANG`, `THUMUC`, `SO REPORT` và một dòng manifest cho mỗi report
(`ngày giờ | tác giả | tên file`). **Ghi nhớ đường dẫn `THUMUC`** — bước 4 phải xoá nó.

Script tự dừng với thông báo rõ ràng khi thiếu hoặc hết hạn `XPERC_CHAT_TOKEN`. Gặp lỗi đó
thì báo lại người dùng và **dừng hẳn**, đừng bịa ra report rỗng. Không tìm thấy report nào
trong khoảng ngày cũng nói thẳng như vậy rồi dừng.

## 2. Đọc và gom theo TỪNG NHÂN VIÊN

Đọc mọi file `.md` trong `THUMUC`. Tên file có dạng `<ngày>__<tác giả>.md` — **tác giả lấy từ
tên file (tức người gửi tin nhắn), không phải tên viết trong nội dung**.

Với mỗi người:
- Tổng hợp làm được gì, gom theo feature/mảng.
- Nêu việc còn dở và điểm cần lưu ý.
- Ghi rõ những ngày làm việc trong khoảng mà người đó KHÔNG có report, để biết ai thiếu.
  (DAILY: chỉ một ngày → chỉ cần nói ai không gửi report hôm đó.)

**Loại `minh.vu` và `phu.nguyen` khỏi báo cáo**: không tính là thành viên team. Không liệt kê
họ vào danh sách người thiếu report, không tạo mục riêng, và không cộng token/chi phí của họ
nếu có file report của họ trong `THUMUC`.

Thêm mục **"Tổng quan team"**: các mảng chính đã tiến triển, vướng mắc nổi bật của cả team.

## 2b. Tổng hợp Token & chi phí cả team

Mỗi file report của member có sẵn mục `## Token & chi phí` với bảng theo model
(cột: Model | Request | Input | Cache write | Cache read | Output | Chi phí) và một dòng
`**Tổng**`. Gom lại thành usage của cả team:

- Cộng dồn **theo từng model** qua tất cả member (mỗi member đóng góp dòng model của họ,
  KHÔNG lấy dòng `**Tổng**` để tránh đếm hai lần). Các số viết tắt (`1.2M`, `94.6M`,
  `339.3K`) quy về số thực trước khi cộng, rồi format lại gọn khi in.
- Thêm một dòng **Tổng** = tổng của mọi model. Chi phí là tổng các `~$...`.
- Nếu member nào thiếu mục này thì bỏ qua member đó và ghi chú một dòng "thiếu số liệu
  usage: <tên>".

## 3. Ghi file

**Đặt bảng "Token & chi phí cả team" (mục 2b) LÊN TRÊN CÙNG report**, ngay sau tiêu đề,
trước cả mục "Tổng quan team". Cùng cột với bảng của member, cột Model liệt kê từng model +
dòng **Tổng**.

Format gọn, dễ đọc cho sếp. **Không chèn dòng ghi nguồn dữ liệu** (kiểu "Nguồn: channel ...
trên xperc chat") vào đầu report — sếp chỉ cần nội dung, không cần biết report lấy từ đâu.
Tạo thư mục đích nếu chưa có (`mkdir -p`), ghi file rồi báo đường dẫn:

- **DAILY** → `/Users/gilgamesh/xcorp/report-ai/daily-report/daily-report-<ngày>.md`
  (dạng `YYYY-MM-DD`).
- **WEEKLY** → `/Users/gilgamesh/xcorp/report-ai/weekly-report/weekly-report-<start>_<end>.md`
  (dạng `YYYY-MM-DD`).

**KHÔNG gửi đi đâu cả** — không Slack, không xperc chat, không email. Người dùng tự lấy file
đó gửi vào nơi họ muốn.

## 4. Dọn dẹp (bắt buộc)

Xoá thư mục tạm ngay sau khi ghi xong file report:

```bash
rm -rf "<THUMUC>"
```

Xoá cả khi giữa chừng gặp lỗi và phải dừng sớm — không để lại rác trên máy.
