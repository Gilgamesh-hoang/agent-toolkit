# read-ticket — Hướng dẫn cài đặt

## TL;DR

Skill cho Claude Code: đưa key `XCOR-12345` hoặc link ticket, Claude đọc ticket qua API Xperc (detail, description, comment, file đính kèm) mà không cần mở browser. Ảnh và video lỗi đính kèm được tự tải về; video được tách thành ảnh để Claude xem từng khung hình.

Cài một lần, khoảng 2 phút. Mỗi người dùng token Xperc của chính mình, không share token.

## Yêu cầu

| Thứ cần có | Dùng để | Cài |
|---|---|---|
| macOS hoặc Linux (`bash`, `curl`) | chạy script | có sẵn |
| `jq` | đọc JSON từ API | `brew install jq` |
| `ffmpeg` | tách khung hình từ video lỗi (không có thì vẫn đọc ticket và ảnh được) | `brew install ffmpeg` |
| Claude Code | chạy skill | — |
| Tài khoản Xperc (đăng nhập email + password) | lấy token | — |

> [!NOTE]
> Windows chưa thử. Có thể chạy qua WSL.

## Cài đặt

**1. Copy folder skill vào thư mục skill của Claude Code**

Giải nén `read-ticket.zip`, rồi chạy ở thư mục vừa giải nén:

```bash
mkdir -p ~/.claude/skills && cp -R read-ticket ~/.claude/skills/
```

**2. Đăng nhập Xperc để lấy token**

```bash
bash ~/.claude/skills/read-ticket/xperc-refresh-token.sh
```

Script hỏi email và password Xperc, rồi lưu 2 file token vào `~/.claude/skills/read-ticket/` (quyền 600). Password không được lưu.

> [!NOTE]
> Ai đã cài skill `daily-task-report` và đã có token ở đó thì bỏ qua bước 2. `read-ticket` tự dùng lại token đó.

**3. Kiểm tra**

```bash
bash ~/.claude/skills/read-ticket/fetch.sh XCOR-20688 | jq '{key, name, status}'
```

Ra JSON có `key`, `name`, `status` là xong. Mở lại Claude Code để skill được nạp.

## Cách dùng

Trong Claude Code, gõ một trong các cách:

- `/read-ticket XCOR-12345`
- `đọc ticket XCOR-12345`
- dán link `https://xperc.xcorp.app/.../task-mgmt/tasks/XCOR-12345` và nhờ "phân tích ticket này"

Ticket có ảnh hoặc video lỗi thì Claude tự tải về và xem. Video dài thì Claude lấy khoảng 60 khung hình rải đều; cần xem kỹ đoạn nào thì bảo Claude lấy dày hơn.

## Lỗi thường gặp

| Lỗi | Nguyên nhân | Cách xử lý |
|---|---|---|
| `NO_TOKEN` | chưa làm bước 2 | chạy lại bước 2 |
| `REFRESH_EXPIRED` | refresh token hết hạn (khoảng 1 năm) | chạy lại bước 2 |
| `HTTP 404` | sai key hoặc tài khoản không có quyền xem ticket | kiểm tra key |
| `jq: command not found` | thiếu `jq` | `brew install jq` |
| `ffmpeg: command not found` khi đọc video | thiếu `ffmpeg` | `brew install ffmpeg` |

> [!WARNING]
> Không gửi, không commit 2 file `.xperc-token` và `.xperc-refresh-token`. Đó là token đăng nhập của riêng bạn, ai có file này là đọc được ticket bằng tài khoản của bạn.

## Gotchas

- Access token sống khoảng 10 ngày và được script tự làm mới. Chỉ phải đăng nhập lại (bước 2) khoảng 1 năm một lần.
- Video không có tiếng: Claude chỉ xem được hình, không nghe được lời giải thích trong video.
- File tải về nằm ở `/tmp/read-ticket.*`, Claude xoá sau khi đọc xong.
- Comment chỉ lấy tối đa 100 cái mỗi ticket.
