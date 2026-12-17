---
paths:
  - "**/*.java"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
---
# Cache, I/O, Messaging & Storage — luật bắt buộc

Chi tiết (stampede/avalanche, Redis, cấu hình producer/consumer, HTTP client, presigned URL, partition, retention): skill
`cache-messaging-storage` — nạp khi diff thêm/sửa cache, Redis, message producer/consumer, upload/download, file lớn,
object storage hoặc HTTP client.

- **Cache**: chỉ cho dữ liệu đọc nhiều/ghi ít, chấp nhận stale trong TTL (ghi rõ TTL + lý do). Bắt buộc giới hạn: Caffeine `maximumSize` + `expireAfterWrite`; Redis mọi key có TTL. Dữ liệu theo user/tenant PHẢI có userId/tenantId trong key. Cache DTO, không cache entity JPA. Evict/update sau khi commit thành công. Redis: cấm `KEYS *`.
- **I/O**: mọi tài nguyên dùng try-with-resources; file lớn dùng streaming, không load vào RAM; file tạm xóa trong `finally`.
- **HTTP client**: connection pool, timeout tường minh, tái sử dụng instance (không tạo mỗi request).
- **Messaging**: consumer idempotent; ack sau khi xử lý xong; retry có giới hạn + backoff, lỗi không retry được → DLQ; message gắn với thay đổi DB → Transactional Outbox, không gửi trước khi commit.
- **Storage**: file/binary → object storage, DB chỉ lưu metadata + object key; object key do server sinh (UUID), không dùng tên file của user làm path.
