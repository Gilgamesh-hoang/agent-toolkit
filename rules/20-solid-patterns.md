---
paths:
  - "**/*.java"
---
# SOLID, Design Pattern & Kiến trúc lớp

## Phân lớp (mặc định; theo cấu trúc sẵn có nếu khác)
- `controller` → `service/application` → `domain` → `repository/infrastructure`. Phụ thuộc chỉ đi một chiều; không vòng phụ thuộc giữa package/bean.
- Controller: nhận + validate request, gọi một use case, map response. KHÔNG business logic, KHÔNG gọi repository, KHÔNG `@Transactional`.
- Service: business logic + ranh giới transaction. Entity không ra khỏi tầng service → map sang DTO.
- Ưu tiên package-by-feature (`order/`, `payment/`) cho project mới hoặc khi project đã dùng.

## SOLID — tiêu chí kiểm tra được
| Nguyên tắc | Làm | Dấu hiệu vi phạm |
|---|---|---|
| SRP | Mỗi class một lý do thay đổi; service theo use case/aggregate | > 7 dependency; class `...Manager/...Util` ôm nhiều miền |
| OCP | Mở rộng bằng implementation mới (Strategy) | `if/else`/`switch` theo loại lặp ở nhiều nơi; thêm loại phải sửa class cũ |
| LSP | Subtype giữ nguyên hợp đồng; ưu tiên composition | Override ném `UnsupportedOperationException`; `instanceof` kiểm tra subtype |
| ISP | Interface nhỏ theo nhu cầu client | Interface > 7–10 method; implementation để trống method |
| DIP | Phụ thuộc abstraction tại biên hệ thống (payment, storage, mail, external API, thời gian) | `new` dependency trong class; gọi SDK ngoài trực tiếp trong service; `LocalDateTime.now()` rải rác (inject `Clock`) |

YAGNI: không tạo interface cho class chỉ có một implementation và không phải biên hệ thống, trừ khi convention project yêu cầu.

## Pattern
- Chỉ áp dụng khi giải quyết vấn đề thật; chọn theo bảng vấn đề → pattern → cách làm với Spring trong skill
  `java-design-patterns` (nạp khi thiết kế có nhiều nhánh theo loại, tích hợp ngoài, side effect sau nghiệp vụ, vòng đời
  trạng thái, truy vấn động, chống gửi lặp).
- Side effect sau nghiệp vụ chạy sau commit (`@TransactionalEventListener(AFTER_COMMIT)`); event ra broker gắn với thay đổi DB → Transactional Outbox.
- Khi áp dụng pattern: ghi tên pattern + lý do trong báo cáo hoàn thành.

## Anti-pattern cấm
God class/service; Service Locator (`ApplicationContext.getBean`); Singleton tự viết (dùng bean); static util giữ state; kế thừa chỉ để tái sử dụng code; lộ entity ra API.
