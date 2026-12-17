---
paths:
  - "**/*.java"
  - "**/*.sql"
  - "**/*.xml"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
---
# Database: Query, Transaction, Locking

## Query & Index
- Mọi cột trong `WHERE`, `JOIN`, `ORDER BY` của query mới có index phù hợp. Composite index: cột so sánh bằng → cột range → cột sort. Mọi FK có index.
- Query mới trên bảng lớn (> 100k dòng) phải kiểm tra `EXPLAIN`: không full scan, không sort tập lớn.
- Cấm `SELECT *`; đọc dùng projection (record/interface/DTO), không load entity khi chỉ đọc.
- Không bọc cột index trong hàm (`LOWER(col)`, `DATE(col)`, cast) nếu không có functional index; không `LIKE '%x'`; không `OR` giữa các cột khác nhau trên bảng lớn (→ `UNION`); `IN (...)` ≤ 1000 phần tử (chia chunk).
- Cấm `findAll()` không điều kiện; danh sách luôn `Pageable`. Không cần tổng → `Slice` (bỏ `count`). Trang sâu → keyset (`WHERE id > :lastId ORDER BY id LIMIT :n`).
- Schema/index chỉ thay đổi qua migration (Flyway/Liquibase); migration đã áp dụng là bất biến. Thay đổi tương thích ngược (expand → migrate → contract). Bảng lớn tạo index online (PostgreSQL `CONCURRENTLY`, MySQL `ALGORITHM=INPLACE, LOCK=NONE`).

## JPA / Hibernate
- Mọi association `LAZY` (khai báo rõ cho `@ManyToOne`, `@OneToOne`). Cấm `EAGER`.
- Chống N+1: `JOIN FETCH`, `@EntityGraph`, `hibernate.default_batch_fetch_size` (50–100). Không `JOIN FETCH` collection kèm phân trang (Hibernate phân trang trong RAM) → 2 bước: lấy trang ID rồi fetch theo ID.
- `spring.jpa.open-in-view=false`; `show-sql=false` ngoài local.
- Batch: `hibernate.jdbc.batch_size=50`, `order_inserts=true`, `order_updates=true`; ID dùng `SEQUENCE` + pooled optimizer (`IDENTITY` vô hiệu batch insert). Xử lý lượng lớn theo chunk 500–1000 dòng/transaction, `flush()` + `clear()` sau mỗi chunk.
- Bulk update/delete dùng `@Modifying` JPQL hoặc `JdbcTemplate.batchUpdate`, không load từng entity.
- `equals/hashCode` của entity dựa trên business key hoặc ID (an toàn khi ID null), không dùng toàn bộ field.
- Tiền: `BigDecimal` (hoặc `long` đơn vị nhỏ nhất), cấm `double/float`. Thời gian: `Instant`/`OffsetDateTime`, lưu UTC.

### Repository pattern (xcorp)
- Repository domain kế thừa `EntityGraphJpaRepository` + `EntityGraphQuerydslPredicateExecutor` + `QueryDslRepository`.
- Derived query ≤ 3 điều kiện; nhiều hơn → predicate QueryDSL với `OptionalBooleanBuilder`, luôn khởi tạo từ predicate nền (vd `q.deleted.isFalse()`) và không tự check null thủ công.
- Entity có soft-delete thì mọi query luôn kèm `AndDeletedFalse`.
- Lọc phức tạp → QueryDSL qua `JPAQuery` + `OptionalBooleanBuilder`, không native SQL.
- `BlazeBitRepository` (Blaze Persistence) chỉ dùng cho CTE và truy vấn đệ quy.
- Eager-load theo từng query bằng `DynamicEntityGraph` — không bao giờ `FetchType.EAGER`.
- `@Modifying` bulk: 0 dòng bị ảnh hưởng không được ném exception, xử lý như kết quả hợp lệ.

## Transaction
- `@Transactional` chỉ ở service, trên method `public`. Class mặc định `@Transactional(readOnly = true)`; method ghi khai báo riêng.
- Transaction ngắn: KHÔNG gọi HTTP/gRPC/broker, file I/O, `sleep`, tính toán nặng bên trong. Lấy dữ liệu ngoài trước, ghi DB sau.
- Gọi nội bộ (`this.method()`) không kích hoạt `@Transactional`/`@Cacheable`/`@Async` → tách sang bean khác.
- Rollback mặc định chỉ với unchecked exception; checked exception cần `rollbackFor`.
- `REQUIRES_NEW` chỉ khi thật cần (audit, outbox độc lập) — chiếm thêm connection, dễ cạn pool.
- Side effect (mail, event, evict cache, gọi ngoài) chạy sau commit: `@TransactionalEventListener(AFTER_COMMIT)` hoặc Outbox.
- Đặt `timeout` cho transaction ghi dài. Nắm isolation mặc định: PostgreSQL READ COMMITTED; MySQL InnoDB REPEATABLE READ (có gap lock).

## Concurrency trên dữ liệu
- Lost update: entity có thể bị sửa đồng thời phải có `@Version`; xung đột → 409 hoặc retry có giới hạn (≤ 3).
- Số lượng/số dư: câu lệnh nguyên tử có điều kiện `UPDATE ... SET qty = qty - :n WHERE id = :id AND qty >= :n` và kiểm tra số dòng bị ảnh hưởng; cấm read-modify-write trong Java.
- Pessimistic lock (`@Lock(PESSIMISTIC_WRITE)`/`FOR UPDATE`) chỉ cho hot row, transaction cực ngắn, luôn có lock timeout. Hàng đợi job dùng `FOR UPDATE SKIP LOCKED`.
- Chống trùng: unique constraint ở DB là chốt chặn cuối; `DataIntegrityViolationException` → 409.
- Chống deadlock: khóa theo thứ tự cố định (sort ID trước khi update nhiều dòng); transaction ngắn; điều kiện `UPDATE/DELETE` phải dùng index (tránh khóa range/bảng); các luồng truy cập nhiều bảng theo cùng thứ tự; retry có giới hạn khi gặp `CannotAcquireLockException`/`DeadlockLoserDataAccessException` (chỉ thao tác idempotent).
- `@Scheduled` chạy nhiều instance: ShedLock/distributed lock; job phải idempotent.

## Connection pool (HikariCP)
- `maximum-pool-size` theo đo đạc, không đặt cực lớn; `connection-timeout` 2–5 s; `max-lifetime` < timeout phía DB/proxy; bật `leak-detection-threshold` ở dev/staging.
- Không giữ connection ngoài transaction (stream/cursor phải đóng ngay).
