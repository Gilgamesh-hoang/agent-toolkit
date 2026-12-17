---
paths:
  - "**/*.java"
---
# Dev test — phạm vi test của developer backend

Developer tự test phần mình viết trước khi bàn giao. Test chức năng end-to-end theo nghiệp vụ thuộc QA; không thay thế phần dưới đây.

## Bắt buộc khi viết code mới/sửa logic
| Loại | Khi nào | Công cụ |
|---|---|---|
| Unit test | Mọi logic nghiệp vụ trong service/domain | JUnit 5 + Mockito + AssertJ |
| Controller slice | Mọi endpoint mới/sửa: validation (400), chưa xác thực (401), không đủ quyền (403), mapping lỗi | `@WebMvcTest` (+ Spring Security test) |
| Repository/query | Query mới hoặc sửa query: đúng kết quả, đúng phân trang/sắp xếp | `@DataJpaTest` + Testcontainers (DB thật, nếu project có); không H2 cho query đặc thù DB |
| Số query (chống N+1) | API danh sách / luồng đọc nhiều bản ghi | `SQLStatementCountValidator` qua một `DataSource` thật — chi tiết và mẫu dưới "N+1 là bắt buộc" |
| Đồng thời | Cập nhật có tranh chấp (tồn kho, số dư, trạng thái) | `ExecutorService` + `CountDownLatch`: kết quả đúng, xung đột → 409/retry |
| Smoke test API | Sau khi xong, nếu chạy được ứng dụng | Gọi endpoint: happy path + 1 lỗi validation + 1 lỗi phân quyền |

## Case tối thiểu cho mỗi use case
Happy path · validation lỗi · không tìm thấy · không đủ quyền / truy cập tài nguyên của người khác · biên (rỗng, null, max size, trang cuối) · lỗi từ hệ thống ngoài (timeout/5xx → mapping đúng) nếu có call ngoài.

## Quy tắc
- Cấu trúc Given/When/Then; tên `should<KếtQuả>_when<ĐiềuKiện>`; một hành vi mỗi test.
- Deterministic: inject `Clock`; cấm `Thread.sleep` (dùng Awaitility); không phụ thuộc thứ tự test hay dữ liệu môi trường; dữ liệu test tự tạo, tự dọn.
- Mock ở biên (repository, client ngoài), không mock chính class đang test, không mock value object.
- Coverage code mới tầng service/domain ≥ 80% line; ưu tiên assert hành vi hơn phủ dòng.
- Chạy test liên quan trước khi bàn giao: `./mvnw -B -q -pl <module> -am test -Dtest=<Class>`; thay đổi rộng → chạy toàn module.
- Cấm sửa/làm yếu assertion để pass, `@Disabled` không có ticket, bỏ qua test bằng `-DskipTests`.
- Ngoài phạm vi dev test (ghi rõ nếu spec yêu cầu): load test p95/p99, test end-to-end đa hệ thống.

## Ai viết test
- Không viết test trong main session (Opus); luôn chuyển cho subagent `test-writer` (`.claude/agents/test-writer.md`, chạy Sonnet để tiết kiệm chi phí). Gửi kèm class/feature cần test và ngữ cảnh liên quan; review báo cáo của nó, không tự viết lại.

## N+1 là bắt buộc (mọi tầng)
- Mỗi khi có yêu cầu viết test — controller, service, hay repository — detect N+1 là bắt buộc, không tùy chọn.
- Code chạm DB (qua tầng persistence thật) → test PHẢI chạy trên một `DataSource` thật và assert số lượng SQL bằng `SQLStatementCountValidator` (`assertSelectCount(n)`), không chỉ assert dữ liệu trả về. H2 dùng được ở đâu thì dùng; Testcontainers Postgres cho entity có cột `jsonb`.
- Test full-mock (repository/service mock bằng Mockito, MockMvc + service mock) KHÔNG tính là coverage — phải có thêm một test kiểu integration chạy qua đường query thật. Chỉ bỏ qua N+1 cho code thật sự không chạm DB, và phải nói rõ điều đó trong một dòng.
- Dùng skill `nplus-test` làm nền. Template chạy được: `CheckinProfileCopyNPlusOneTest` / `CheckinProfileAssignmentNPlusOneTest` (`@SpringBootTest` + `@ActiveProfiles("test")` trên Testcontainers Postgres, `ProxyDataSource` đăng ký `.countQuery()` qua `@TestConfiguration BeanPostProcessor`, `SQLStatementCountValidator.reset()` ngay trước lời gọi, `assertSelectCount(n)` gắn vào một hằng số đặt tên). Luôn assert thêm việc dữ liệu thật sự được ghi/đọc — một `SELECT count` đơn thuần không chứng minh gì nếu thao tác không làm gì cả.

## Phạm vi: chỉ chạm file test của chính mình
- Chỉ biên dịch và chạy file test mình tạo ra hoặc được yêu cầu rõ ràng.
- KHÔNG sửa/di chuyển/đổi tên/xóa file test khác để build pass — kể cả khi nó đang hỏng.
- `./mvnw test` lỗi biên dịch vì một test không liên quan/hỏng sẵn (thường gặp ở working tree WIP) → không sửa file đó. Chạy test của mình độc lập (xem dưới) và báo cáo file bị hỏng cho người dùng.

## Chạy một test độc lập (bỏ qua một test module đang hỏng)
Cả module test biên dịch chung một khối, nên một file hỏng chặn `mvn test`. Để chạy riêng test của mình mà không đụng gì khác:

```bash
# 1. Xuất maven test classpath một lần
./mvnw -q dependency:build-classpath -Dmdep.outputFile=/tmp/cp.txt

# 2. Biên dịch CHỈ file test của mình (main classes phải build sẵn: ./mvnw compile)
CP=$(cat /tmp/cp.txt)
javac -d /tmp/tc -cp "target/classes:$CP" \
  src/test/java/<path>/YourTest.java

# 3. Chạy qua junit-platform console launcher
CONSOLE=$(find ~/.m2 -name 'junit-platform-console-standalone-*.jar' | head -1)
java -jar "$CONSOLE" -cp "/tmp/tc:target/classes:$CP" \
  -c <fully.qualified.YourTest>
```

- Ưu tiên `./mvnw test -Dtest=YourTest` bình thường trước; chỉ dùng cách chạy độc lập ở trên khi một file không liên quan làm hỏng biên dịch test.
- Không tắt lỗi compiler toàn cục (vd `-Dmaven.compiler.failOnError=false`) để né file hỏng — nó âm thầm bỏ luôn class test của mình.
