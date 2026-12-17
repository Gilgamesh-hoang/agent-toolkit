---
paths:
  - "**/*.java"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
---
# API Performance & Resilience — luật bắt buộc

Bảng SLO mặc định, checklist hiệu năng đầy đủ, pool sizing, nguyên nhân p99, observability: skill `api-performance`
(nạp khi thêm/sửa endpoint, job, query hoặc call ra ngoài; khi plan phải ước lượng SLO).

## Bắt buộc
- **API/job mới nêu ước lượng**: số query DB, số call ra ngoài, kích thước payload mỗi request; so với SLO (mục "Dự án: SLO riêng" hoặc mặc định trong skill). Xử lý > 2 s (export, import, báo cáo) → async: `202 Accepted` + job id + endpoint trạng thái, trừ khi mục "Dự án: SLO riêng" nói khác.
- **Round-trip**: số query/call remote mỗi request cố định, không tăng theo số bản ghi (không N+1, không query trong vòng lặp); mục tiêu ≤ 5 query.
- **Khối lượng dữ liệu**: luôn phân trang (default 20, max 100); keyset/cursor cho bảng lớn hoặc trang sâu; projection chỉ cột cần.
- **Timeout mọi tầng, không vô hạn**: HTTP client connect 1–2 s / read 3–5 s; DB query; transaction; Redis ~1 s; lock. Tổng timeout downstream < timeout của API.
- **Resilience** call ngoài: retry chỉ cho thao tác idempotent, tối đa 3 lần, exponential backoff + jitter; circuit breaker/bulkhead nếu project có; fallback rõ ràng.
- **Không I/O remote trong DB transaction.**
- **Song song hóa** call độc lập chỉ qua executor có giới hạn + `orTimeout` (xem `42-concurrency-memory`).
- **Backpressure**: mọi queue/stream có giới hạn; quá tải → từ chối sớm (429/503), không xếp hàng vô hạn.

## Thiết kế REST
- URI danh từ số nhiều, có version `/api/v1/...`; GET an toàn và idempotent; PUT/DELETE idempotent.
- Status: 200/201(+`Location`)/202/204; 400 validation; 401; 403; 404; 409 xung đột/optimistic lock; 422 vi phạm nghiệp vụ; 429; 5xx.
- Lỗi thống nhất (Boot 3: `ProblemDetail`): `type, title, status, detail, errorCode, traceId, errors[]`.
- Response list: `items` + (`page`,`size` hoặc `nextCursor`) + `total` chỉ khi thật cần.
- Không breaking change trong cùng version: thêm field được; đổi/xóa field → version mới.
- Đổi contract/hành vi đang có caller (FE, consumer, batch, hệ thống ngoài): **parallel change** — thêm mới → chuyển caller → bỏ cũ ở release sau; field/endpoint sắp bỏ đánh dấu deprecated (OpenAPI `deprecated: true`, header `Deprecation`/`Sunset` nếu có client ngoài). Trước khi xoá/đổi: tìm caller và ghi vào plan.
