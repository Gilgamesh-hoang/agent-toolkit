---
paths:
  - "**/*.java"
---
# Exception Handling — đúng đắn & hiệu năng

## Thiết kế
- Phân loại rõ: **lỗi nghiệp vụ/validation** (dự kiến được, 4xx) và **lỗi hệ thống** (không dự kiến, 5xx). Lỗi nghiệp vụ là unchecked, kế thừa base exception của dự án (vd `BusinessException`) và có `errorCode`; không ném `RuntimeException`/`Exception` chung chung.
- Ném sớm tại nơi phát hiện (fail fast); bắt muộn tại biên: `@RestControllerAdvice` (REST), error handler của consumer, job runner, scheduler. Tầng service/repository không catch chỉ để nuốt hoặc log.
- Wrap khi đi qua biên hệ thống ngoài (SDK, HTTP client, driver) thành exception của domain; luôn truyền `cause`; không wrap lặp qua nhiều tầng nếu không thêm ngữ cảnh.
- Message có ngữ cảnh (ID, trạng thái) nhưng không chứa PII/secret.
- Cấm: catch rỗng; `catch (Throwable|Error)` (OOM, StackOverflow phải để JVM xử lý); `throw new XxxException(e.getMessage())` (mất cause); trả `null`/giá trị mặc định để che lỗi; `return`/`throw` trong `finally` (nuốt exception gốc).
- `InterruptedException`: gọi `Thread.currentThread().interrupt()` rồi dừng hoặc ném tiếp.

## Hiệu năng
- Exception chỉ cho tình huống bất thường. Không dùng cho luồng điều khiển hay kiểm tra thường xuyên (tồn tại, parse, validate trong vòng lặp) → kiểm tra trước, `Optional`, kiểu kết quả.
- Chi phí lớn nhất là tạo stack trace (`fillInStackTrace`). Lỗi nghiệp vụ tần suất cao (validation, not found, vi phạm quy tắc) được phép tắt stack trace bằng constructor `super(message, null, false, false)`. Không áp dụng cho lỗi hệ thống.
- Batch/vòng lặp lớn: không để exception per-item làm dừng hoặc làm chậm cả lô; gom lỗi theo item, báo cáo một lần.
- Log đúng một lần tại biên; cấm log rồi ném lại (log trùng, nhân chi phí I/O). 4xx: WARN/INFO, không stack trace. 5xx: ERROR kèm stack trace và `traceId`.
- Chống log storm khi downstream lỗi hàng loạt: dựa vào circuit breaker + metric, không log mỗi request ở ERROR; không log toàn bộ payload.
- Retry chỉ cho lỗi tạm thời (timeout, mất kết nối, deadlock, optimistic lock) và thao tác idempotent; không retry lỗi nghiệp vụ/validation/4xx. Circuit breaker khai báo `recordExceptions`/`ignoreExceptions` để lỗi nghiệp vụ không làm mở mạch.
- Exception không được làm rò tài nguyên: try-with-resources cho connection/stream; `lock.unlock()` trong `finally`.
- Metric đếm exception theo loại/errorCode (tag `exception`, `outcome` của Micrometer); alert dựa trên tỉ lệ 5xx, không gộp 4xx.

## Transaction & async
- Rollback mặc định chỉ với unchecked exception; checked cần `rollbackFor`. Catch exception trong method `@Transactional` mà không ném lại → transaction vẫn commit, hoặc ném `UnexpectedRollbackException` nếu đã bị đánh dấu rollback-only.
- Async: exception trong `CompletableFuture`, `@Async`, executor không tự hiện ra → luôn `exceptionally`/`handle`, cấu hình `AsyncUncaughtExceptionHandler`; không gọi `future.get()` không timeout.
- Consumer (Kafka/RabbitMQ): phân loại retryable / non-retryable; non-retryable → DLQ ngay, không retry vô hạn làm nghẽn partition/queue.
- Checked exception trong lambda/stream: tách method có xử lý rõ ràng; cấm `@SneakyThrows`.

## Response lỗi (REST)
- Mapping tập trung: validation → 400 (kèm danh sách field), chưa xác thực → 401, không đủ quyền → 403, không tìm thấy → 404, xung đột/optimistic lock/trùng → 409, vi phạm nghiệp vụ → 422, quá tải → 429/503, còn lại → 500.
- Body thống nhất (Boot 3: `ProblemDetail`): `errorCode`, message an toàn, `traceId`. Không stack trace, SQL, tên class. Lỗi 5xx chỉ trả message chung; chi tiết nằm trong log theo `traceId`.

## Quy ước xcorp (ghi đè mapping chung ở trên)
- Luôn ném `BusinessException(ErrorMessage.X)` — không bao giờ `RuntimeException`/`IllegalArgumentException` trần.
- Mã lỗi theo khuôn `ERR_{PREFIX}_{NNNN}`, duy nhất trong `ErrorMessage.java`. Message hỗ trợ placeholder `%s` cho giá trị động.
- `findById` dùng đúng mẫu: `.orElseThrow(() -> new BusinessException(ErrorMessage.RESOURCE_NOT_FOUND, "EntityName"))`.
- **Access denied = HTTP 406** (quy ước riêng của project — ghi đè mapping 403 ở mục trên, không phải lỗi).
- Trùng tài nguyên → CONFLICT (409); lỗi validation → BAD_REQUEST (400).
- `@Modifying` 0 dòng bị ảnh hưởng không được ném exception — xử lý như kết quả hợp lệ (xem `41-database.md`).
