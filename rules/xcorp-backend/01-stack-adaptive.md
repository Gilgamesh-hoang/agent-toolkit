---
paths:
  - "**/*.java"
  - "**/pom.xml"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
---
# Quy tắc theo phiên bản (đối chiếu STACK PROFILE)

Bản xcorp: rút gọn cho stack hiện tại **Java 17 + Spring Boot 2.7**. STACK PROFILE báo Java/Boot khác (nâng cấp, module
mới) → nạp skill `stack-versions` (bảng đủ Java 8–21+, Boot 2.x/3.x/3.2+, virtual threads) trước khi code/review.
Phiên bản cho phép tính năng tốt hơn → ưu tiên dùng cho code mới.

## Java 17
- Được dùng: `var` (chỉ khi kiểu hiển nhiên từ vế phải), `List/Set/Map.of`, `String.isBlank/strip/lines`, `java.net.http.HttpClient`, `record` cho DTO/value object/projection, `sealed` cho hierarchy đóng, pattern matching `instanceof`, switch expression, text block cho SQL/JSON dài.
- KHÔNG: pattern matching `switch`/record pattern, `SequencedCollection`, virtual threads (Java 21+).

## Spring Boot 2.x
- `javax.*` (persistence, validation, servlet) — KHÔNG `jakarta.*`. Security 5: bean `SecurityFilterChain` (≥2.7), không `WebSecurityConfigurerAdapter`. Redis `spring.redis.*`. Tracing Sleuth.
- Tránh API đã deprecated để dễ nâng cấp lên Boot 3.

## Maven
- Dependency do Spring Boot BOM quản lý: KHÔNG khai báo `<version>`. Version khác đặt trong `<properties>`.
- Multi-module: version dependency chung đặt ở `dependencyManagement` của parent.
- Không tự thêm plugin/dependency (cần thì nêu đề xuất kèm lý do); không dùng `SNAPSHOT` của bên thứ ba.

## Thư viện sẵn có
- Lombok, MapStruct, Flyway/Liquibase, Testcontainers, Resilience4j, ShedLock…: có thì dùng đúng rule tương ứng; chưa có thì không tự thêm.
- Không trộn MVC và WebFlux. Trong WebFlux cấm blocking (JDBC, `block()`, file I/O) trên event loop; bắt buộc thì dùng `Schedulers.boundedElastic()`.
