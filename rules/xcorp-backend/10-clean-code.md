---
paths:
  - "**/*.java"
---
# Clean Code & Java Convention

## Định dạng
- Project có formatter/Checkstyle/Spotless → tuân theo tuyệt đối. Không có → Java Code Conventions: indent 4 space, dòng ≤ 120 ký tự, `{` cùng dòng, luôn có `{}` cho if/for/while.
- Indent **chỉ dùng space, không dùng tab** (mọi file Java/YAML/XML, kể cả file cũ đang có tab: dòng thêm/sửa dùng space; không đổi tab của dòng cũ không chạm).
- Cấm wildcard import và import thừa. Thứ tự member: hằng số → field → constructor → public method → private method.

## Đặt tên
| Đối tượng | Quy tắc | Ví dụ |
|---|---|---|
| Class/Interface/Record/Enum | PascalCase, danh từ | `OrderService`, `PaymentGateway` |
| Method | camelCase, động từ | `calculateTotal()`, `findActiveUsers()` |
| Boolean | tiền tố `is/has/can/should` | `isExpired`, `hasPermission()` |
| Hằng số | `static final`, UPPER_SNAKE_CASE | `MAX_PAGE_SIZE` |
| Package | lowercase, không `_` | `com.acme.order.application` |
| Implementation | theo công nghệ/đặc điểm; chỉ dùng `Impl` nếu project đã dùng | `JpaOrderRepository`, `StripePaymentGateway` |
| DTO | theo vai trò | `CreateOrderRequest`, `OrderResponse`, `OrderSummaryView` |
- Cấm viết tắt khó hiểu (`usr`, `calc`, `tmp`) và tên chung chung (`data`, `info`, `Manager`, `Helper`, `process()`); ngoại lệ phổ biến: `id`, `dto`, `url`. Tên theo ý nghĩa nghiệp vụ, không theo từ ngữ UI — xem `naming.md`.

## Hàm & class (ngưỡng mặc định)
- Method ≤ 30 dòng logic, ≤ 4 tham số (hơn → parameter object/record), lồng ≤ 3 cấp (dùng guard clause), cyclomatic complexity ≤ 10.
- Class ≤ ~300 dòng và ≤ 7 dependency inject; vượt → tách theo trách nhiệm.
- Một method làm một việc; tách query (trả dữ liệu, không side effect) và command (đổi trạng thái).
- Cấm tham số boolean điều khiển luồng (`send(msg, true)`) → tách method hoặc dùng enum.
- Cấm magic number/string → hằng số, enum hoặc `@ConfigurationProperties` + `@Validated`.
- Khai báo kiểu đi cùng nơi nó thuộc về, không đi cùng hành vi: không khai báo `record` hay nested class bên trong `@Service`, `@Component`, hay `@RestController` — đặt trong package `dto/` của domain, dù chỉ một service dùng. Một `record` lồng bên trong một POJO/DTO/value type khác thì không sao.

## Null & bất biến
- Không trả `null` cho collection/array → trả rỗng. `Optional` chỉ làm kiểu trả về; không làm field, tham số, phần tử collection; không gọi `get()` trần (dùng `orElseThrow`).
- Field `private final`; constructor injection (cấm `@Autowired` field/setter); collection trả ra ngoài phải unmodifiable/copy.
- Validate tại biên: Bean Validation cho request; `Objects.requireNonNull` cho tham số bắt buộc trong domain.

## Exception
- Toàn bộ quy tắc ở `15-exception-handling.md` (thiết kế, hiệu năng, transaction/async, response lỗi).

## Logging (SLF4J)
- Placeholder `log.info("Order {} paid", orderId)`, không nối chuỗi; exception là tham số cuối.
- ERROR = cần người can thiệp; WARN = bất thường tự phục hồi; INFO = sự kiện nghiệp vụ chính; DEBUG = chẩn đoán. Không log INFO trong vòng lặp nóng.
- Không log PII/secret/payload lớn; luôn có traceId qua MDC.

## Comment
- Comment giải thích *tại sao*, không mô tả *cái gì*. Javadoc cho public API của module/thư viện và thuật toán phức tạp.
- Cấm code bị comment; TODO phải có mã ticket.

## Lombok (nếu project dùng)
- Cho phép: `@Getter`, `@RequiredArgsConstructor`, `@Builder`, `@Slf4j`, `@Value`.
- Cấm: `@Data`/`@EqualsAndHashCode`/`@ToString` trên `@Entity`; `@SneakyThrows`; `@Setter` tràn lan trên domain object.

## Stream & collection
- Stream không side effect; chuỗi > 5 bước hoặc khó đọc → tách method có tên hoặc dùng vòng lặp.
- Khai báo theo interface (`List`, `Map`); đặt capacity khi biết trước kích thước.
