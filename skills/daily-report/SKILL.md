---
name: daily-report
description: Tự động tổng hợp báo cáo công việc hàng ngày dưới dạng bảng, gộp toàn bộ session Claude Code trong ngày (bất kể bao nhiêu session, bao nhiêu project) cộng với git commit, rồi lưu thành file .md theo ngày. Hãy dùng skill này bất cứ khi nào người dùng nhắc tới "báo cáo ngày", "daily report", "report hôm nay", "tổng kết ngày", "standup", "hôm nay tôi đã làm gì", "tổng hợp công việc", "báo cáo tuần", hoặc hỏi lại về công việc của một ngày cụ thể trong quá khứ — kể cả khi họ không nói rõ chữ "skill" hay "báo cáo". Cũng dùng khi cần chuẩn bị nội dung standup, timesheet, hay cập nhật tiến độ cho quản lý.
---

# Daily Report

Tạo báo cáo công việc của **một ngày**, gộp mọi thứ đã làm trong ngày đó lại
thành một bức tranh mạch lạc — không phụ thuộc việc hôm đó bạn mở bao nhiêu
session hay nhảy qua bao nhiêu project.

## Vì sao skill này tồn tại

Một ngày làm việc thực tế bị cắt vụn thành nhiều session: sáng debug ở project A,
trưa họp, chiều quay lại A rồi nhảy sang B, tối sửa nốt một bug ở A. Nhìn từng
session riêng lẻ thì thấy 5 mẩu rời rạc. Nhìn từ góc độ *công việc* thì đó chỉ là
2–3 đầu việc. Báo cáo phải phản ánh cái sau, không phải cái trước.

Đây là nguyên tắc quan trọng nhất của skill này. Xem mục "Gộp theo đầu việc" bên dưới.

## Quy trình

### Bước 1 — Thu thập dữ liệu

**Chọn ngày trước tiên.** Nếu người dùng nêu ngày (ví dụ "báo cáo ngày 15/07",
"report hôm qua") thì báo cáo đúng ngày đó; không nêu gì thì mặc định **hôm nay**.
Ngày này (`{YYYY-MM-DD}`) dùng xuyên suốt: truyền vào script ở Bước 1, đọc note ở
Bước 2, và đặt tên file ở Bước 5.

Chạy script thu thập. Nó quét toàn bộ `~/.claude/projects/*/*.jsonl` (mỗi file là
một session) **và cả transcript subagent** (`*/<session>/subagents/*.jsonl`), lọc các
bản ghi có timestamp rơi vào ngày cần báo cáo **theo giờ địa phương**. Nhóm theo
**repo git** (mọi worktree và thư mục con của một repo là một project; cwd không phải
git thì nhóm theo cwd), rồi theo session (session `cd` qua nhiều thư mục vẫn là một),
và chạy `git log` một lần cho mỗi repo.

```bash
python3 <skill-path>/scripts/collect_day.py --date {YYYY-MM-DD} --out /tmp/day.json
```

`--date` nhận `YYYY-MM-DD`, `today`, hoặc `yesterday` (mặc định `today`).

Tham số:

| Cờ | Ý nghĩa |
|---|---|
| `--date 2026-07-15` | Ngày cụ thể. Cũng nhận `today`, `yesterday`. Mặc định `today`. |
| `--out <path>` | Ghi JSON ra file. Không có thì in ra stdout. |
| `--no-git` | Bỏ qua phần git (nhanh hơn, dùng khi debug). |
| `--projects-dir` | Đổi thư mục transcript nếu không nằm ở chỗ mặc định. |

Luôn dùng `--out` rồi đọc file, đừng để JSON thô tràn vào context — một ngày bận
có thể sinh ra vài trăm KB.

Commit chỉ gồm commit của chính người dùng (theo `git config user.email`), lọc theo
**ngày tác giả** và đã khử trùng (cherry-pick/rebase giữ nguyên giờ tác giả + subject
nên chỉ tính một lần). `uncommitted` là trạng thái working tree **hiện tại**, chỉ có
khi báo cáo cho hôm nay (`uncommitted_is_current`); ngày cũ thì rỗng, đừng suy "đang
dở" từ nó mà dựa vào commit và nội dung session.

Nếu script báo 0 session: kiểm tra `~/.claude/projects/` có tồn tại không, và ngày
truyền vào có đúng không. Đừng bịa nội dung báo cáo khi không có dữ liệu — nói
thẳng là không tìm thấy hoạt động nào.

### Bước 2 — Bổ sung ghi chú tay (họp, việc ngoài máy)

Việc ngoài Claude Code — họp hành, review, việc sửa tay không commit — không nằm
trong JSON. Kiểm tra xem có file ghi chú tay của ngày đó không:

```bash
cat ~/daily-reports/inbox/{YYYY-MM-DD}.md 2>/dev/null
```

Nếu có, đọc và gộp vào bảng như một đầu việc bình thường. Nếu không có file thì đi
tiếp luôn, đừng hỏi lại.

### Bước 3 — Gộp theo đầu việc

Đây là phần cần phán đoán, và là lý do skill này không chỉ là một script.

Dữ liệu vào là các session. Dữ liệu ra phải là các **đầu việc**. Cách gộp:

- **Cùng chủ đề, khác session → một dòng.** Session sáng sửa `auth.py` và session
  chiều viết `refresh.py` cùng thuộc branch `feat/auth` là *một* đầu việc
  "Xử lý luồng xác thực", không phải hai. Cột thời gian ghi cả hai khoảng: `09:12–09:41, 14:05–14:30`.
- **Manh mối để nhận ra cùng đầu việc:** cùng branch git, file trùng nhau, prompt
  nhắc tới nhau ("tiếp tục phần…", "quay lại cái nãy"), cùng cụm file liên quan.
- **Một session, nhiều đầu việc → tách dòng.** Session dài 3 tiếng nhảy từ fix bug
  sang viết docs thì tách ra.
- **Ưu tiên commit làm sự thật.** Prompt cho biết *ý định*, commit cho biết *kết quả*.
  Khi hai thứ lệch nhau, tin commit và nói rõ phần còn dở.
- **Bỏ việc setup công cụ AI.** Cấu hình MCP, cài/sửa skill, chỉnh Claude Code không
  phải đầu việc dự án — không đưa vào bảng, và không nhắc tên công cụ (vd "postgres
  MCP") trong mô tả các đầu việc khác; viết "truy vấn database đối chiếu".
- **Bỏ nhiễu.** Lệnh `ls`, `cd`, đọc file thăm dò, lần mò sai hướng rồi bỏ — không
  phải thành quả, đừng đưa vào bảng.

Suy ra "việc đã làm" từ nội dung, đừng chép lại prompt. Prompt "sao cái này lỗi
vậy" không phải một dòng báo cáo — dòng báo cáo là "Tìm và sửa lỗi hết hạn token
sớm ở luồng login".

### Bước 4 — Viết báo cáo

Dùng đúng khung này (bỏ mục nào rỗng, đừng để bảng trống):

```markdown
# Báo cáo ngày {YYYY-MM-DD} ({Thứ})

## Tổng quan
{2–4 câu: hôm nay xoay quanh việc gì, có gì đáng chú ý, có gì tắc.}

## Việc đã làm
| # | Dự án | Nội dung | Kết quả | Trạng thái | Thời gian |
|---|-------|----------|---------|-----------|-----------|
| 1 | api | Xử lý luồng xác thực | Sửa hạn token, thêm refresh token, test pass | ✅ Xong | 09:12–09:41, 14:05–14:30 |
| 2 | web | Chỉnh giao diện nút submit | Đổi màu theo design mới | 🔄 Đang làm | 16:00–16:20 |

## Code đã ship
| Giờ | Repo | Commit | Nội dung | Thay đổi |
|-----|------|--------|----------|----------|
| 10:30 | api | `7e69372` | feat(auth): thêm kiểm tra hạn token | 1 file, +1/-0 |

## Đang dở
- {Việc chưa xong + đang tắc ở đâu. Lấy từ phần `uncommitted` và các đầu việc chưa có commit.}

## Số liệu
- Project: {n} · Session: {n} · File sửa: {n} · Commit: {n} · Thời gian active: ~{n}h{m}

## Token & chi phí
| Model | Request | Input | Cache write | Cache read | Output | Chi phí |
|-------|---------|-------|-------------|------------|--------|---------|
| claude-opus-4-8 | 456 | 912 | 3.9M | 122.5M | 585.8K | $114.66 |
| claude-opus-5 | 22 | 44 | 759.4K | 8.1M | 23.3K | $12.24 |
| **Tổng** | **478** | **956** | **4.6M** | **130.6M** | **609.1K** | **~$126.90** |
```

Ký hiệu trạng thái: `✅ Xong` · `🔄 Đang làm` · `⏸️ Tạm dừng` · `❌ Bỏ giữa chừng`

Về giọng văn: viết cho người sẽ đọc lại sau 3 tháng và cho quản lý xem lướt.
Ngắn, cụ thể, nói kết quả. Tránh "đã thực hiện một số cải tiến" — nói rõ cải tiến gì.
Mặc định viết tiếng Việt.

Lấy các con số trong "Số liệu" nguyên từ `totals` (đã gộp theo repo/session và khử
trùng) — đừng cộng lại từ các project. `active_minutes` là **hợp** các khoảng
[tin nhắn đầu, tin nhắn cuối] của mọi session (session chạy song song không cộng
dồn), vẫn gồm cả lúc để máy rảnh — là cận trên, **không phải** timesheet chính xác;
luôn viết kèm dấu `~`.

### Mục "Token & chi phí"

Lấy nguyên từ khối `usage` trong JSON — **đừng tự cộng lại từ các session**, script đã
gộp sẵn và đã khử trùng lặp.

- `usage.by_model` → mỗi model một dòng, sắp theo chi phí giảm dần. Bỏ các model có
  `requests` = 0. Rút gọn số cho dễ đọc (`3.9M`, `585.8K`), giữ số nguyên khi < 10.000.
- `usage.cost_usd` → dòng **Tổng**. Nếu chỉ có 1 model thì bỏ luôn dòng Tổng.
- `usage.unpriced_models` không rỗng → model đó chưa có trong bảng giá, ghi chi phí là
  `—` và thêm một dòng ghi chú bên dưới bảng. Đừng đoán giá.

Chi phí là **ước tính** theo bảng giá Anthropic first-party (`PRICES` trong script:
cache write 1,25× giá input với TTL 5 phút và 2× với TTL 1 giờ, cache read 0,1×). Không
phải hóa đơn thật, và không áp dụng nếu chạy qua Bedrock/Vertex. Luôn viết kèm dấu `~`.
Khi giá đổi, sửa bảng `PRICES` rồi chạy `python3 scripts/test_usage_cost.py` để kiểm tra.

### Bước 5 — Lưu file

```bash
mkdir -p ~/daily-reports && <ghi file> ~/daily-reports/{YYYY-MM-DD}.md
```

Nếu file đã tồn tại (người dùng chạy báo cáo hai lần trong ngày): **đọc file cũ
trước, gộp thêm phần mới, đừng ghi đè**. Giữ lại các ghi chú tay họ đã thêm vào.

Xong thì báo đường dẫn file và tóm tắt 1–2 câu. Đừng dán lại toàn bộ báo cáo vào
chat — file đã có rồi.

Skill **dừng ở đây**. Việc gửi báo cáo lên Slack do người dùng **tự làm thủ công**
(kéo-thả file `.md` hoặc dán nội dung vào channel team) — skill KHÔNG tự gửi Slack.

## Báo cáo nhiều ngày

Nếu người dùng xin báo cáo tuần: chạy `collect_day.py --date` cho từng ngày, rồi
tổng hợp. Ưu tiên đọc lại các file `~/daily-reports/*.md` đã có sẵn nếu chúng tồn
tại — nhanh hơn và giữ được ghi chú tay.

## Giới hạn cần biết trước

- Việc làm ngoài Claude Code (sửa tay trong IDE, họp hành) chỉ vào báo cáo qua git
  commit, file chưa commit, hoặc file ghi chú tay ở Bước 2.
- Script cắt bớt khi session quá dài (tối đa 60 prompt, 30 lệnh bash mỗi session).
  Trường `prompts_truncated` cho biết đã cắt bao nhiêu — nếu số này lớn, nói rõ
  trong báo cáo là có thể thiếu chi tiết.
- Số token tính cả subagent, nhưng chỉ các lượt gọi có trong transcript của máy này. Session resume ghi
  lại lịch sử nên cùng một lượt gọi xuất hiện ở nhiều file; script khử trùng lặp theo
  `requestId` trước khi cộng. Số session đã gộp theo session id nhưng
  transcript bị xoá/dọn thì số liệu ngày cũ sẽ thiếu, đừng coi là chính xác tuyệt đối.
