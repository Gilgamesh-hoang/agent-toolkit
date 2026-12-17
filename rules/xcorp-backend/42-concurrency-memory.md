---
paths:
  - "**/*.java"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
---
# Concurrency & Memory

## Thread-safety
- Bean singleton phải stateless: cấm lưu dữ liệu request/user vào field instance.
- State chia sẻ: ưu tiên immutable; dùng `ConcurrentHashMap`, `Atomic*`, `LongAdder`. Cấm `HashMap/ArrayList/SimpleDateFormat` dùng chung giữa thread. Lambda trong `computeIfAbsent` không chứa I/O/thao tác chậm.
- Lock: phạm vi nhỏ nhất; không giữ lock khi làm I/O; `tryLock(timeout)` thay vì chờ vô hạn; thứ tự lấy lock cố định.
- `InterruptedException`, exception trong async/executor: xem `15-exception-handling.md`.

## Executor & async
- Cấm trong code ứng dụng: `new Thread()`, `Executors.newCachedThreadPool()` (thread vô hạn), `Executors.newFixedThreadPool()` (queue vô hạn), `parallelStream()`, `CompletableFuture.*Async` không truyền executor (common pool).
- Dùng bean `ThreadPoolTaskExecutor` riêng theo loại tải (I/O, CPU): core/max/`queueCapacity` có giới hạn, `threadNamePrefix`, `RejectedExecutionHandler` rõ ràng, graceful shutdown (`setWaitForTasksToCompleteOnShutdown(true)` + `setAwaitTerminationSeconds`).
- `@Async("executorName")` luôn chỉ định executor; có `AsyncUncaughtExceptionHandler` cho method `void`.
- `CompletableFuture`: luôn `orTimeout`/`completeOnTimeout` và `exceptionally`/`handle`.
- Truyền MDC/SecurityContext/tenant sang thread khác bằng `TaskDecorator`, dọn dẹp sau khi chạy.
- `@Scheduled`: cấu hình pool scheduler (mặc định chỉ 1 thread); job dài không chặn job khác.

## Memory leak — nguồn phải tránh
- Collection/Map `static` hoặc field singleton tăng không giới hạn (cache tự chế bằng `HashMap`) → Caffeine có `maximumSize` + TTL.
- `ThreadLocal` không `remove()` trong `finally` (thread pool tái sử dụng thread → rò bộ nhớ và rò dữ liệu giữa user).
- Tài nguyên không đóng: `InputStream`, `Connection`, `ResultSet`, `Stream` từ `Files.lines/list/walk`, HTTP response body → try-with-resources.
- Load toàn bộ dữ liệu lớn vào RAM: `findAll()`, `readAllBytes()`, `MultipartFile.getBytes()` với file lớn, build JSON/Excel lớn trong memory → streaming/chunk.
- Persistence context phình to trong batch dài → `flush()/clear()` theo chunk.
- Listener/subscriber/scheduled task đăng ký động không hủy; queue nội bộ không capacity (`new LinkedBlockingQueue<>()`).

## Hot path & JVM
- Đối tượng đắt và thread-safe (`Pattern`, `DateTimeFormatter`, `ObjectMapper`, HTTP client) khởi tạo một lần (`static final` hoặc bean).
- Không dùng exception làm luồng điều khiển (chi phí stack trace — xem `15-exception-handling.md`); hạn chế reflection trong hot path.
- JVM trong container: `-XX:MaxRAMPercentage=70..75`, `-XX:+HeapDumpOnOutOfMemoryError`; G1 mặc định, ZGC khi cần p99 thấp với heap lớn. Cấm `System.gc()`.
