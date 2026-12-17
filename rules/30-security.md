---
paths:
  - "**/*.java"
  - "**/*.yml"
  - "**/*.yaml"
  - "**/*.properties"
  - "**/*.xml"
  - "**/*.sql"
---
# Security (OWASP Top 10 + OWASP API Security Top 10)

## Input & Injection
- Mọi request DTO có Bean Validation (`@NotNull`, `@Size(max)`, `@Pattern`, `@Positive`…) + `@Valid`. Giới hạn độ dài chuỗi, số phần tử collection, page size (max 100), kích thước body.
- Chỉ query tham số hóa (JPA named param, `?`/`:name` với JdbcTemplate, `#{}` với MyBatis — cấm `${}` với input). Cột sort/filter động → whitelist bằng enum.
- Cấm đưa input thô vào: `Runtime.exec`/`ProcessBuilder`, đường dẫn file, URL gọi ra ngoài, SpEL/template, LDAP/XPath.
- Path traversal: `base.resolve(name).normalize()` rồi kiểm tra `startsWith(base)`; tên file lưu trữ do server sinh (UUID).
- SSRF: URL do user cung cấp → whitelist scheme/domain, chặn IP nội bộ và metadata (`169.254.169.254`, `10/8`, `172.16/12`, `192.168/16`, `localhost`).
- XML: tắt DTD/external entity (XXE). Cấm `ObjectInputStream` với dữ liệu không tin cậy; Jackson cấm `activateDefaultTyping`.
- Log injection: loại CR/LF khỏi giá trị từ user trước khi log.

## Authentication & Authorization
- Deny by default: `anyRequest().authenticated()`; endpoint public liệt kê tường minh.
- AuthZ mức object (chống IDOR/BOLA): mọi truy cập theo ID phải xác minh resource thuộc user/tenant hiện tại ngay trong service/query (`WHERE id = :id AND owner_id = :currentUserId`). Không tin `userId/tenantId/role` từ request.
- Phân quyền chức năng tập trung (`@PreAuthorize` hoặc security config), không so sánh role bằng chuỗi rải rác.
- Password: `PasswordEncoder` (BCrypt cost ≥ 10 hoặc Argon2). Cấm MD5/SHA-1/SHA-256 trần.
- JWT: kiểm tra chữ ký, `exp`, `iss`, `aud`; whitelist thuật toán (cấm `none`); access token ≤ 15 phút; refresh token xoay vòng và thu hồi được; key ≥ 256-bit từ secret store; không chứa PII.
- Chống brute force: rate limit + khóa tạm theo tài khoản/IP cho login, OTP, reset password.
- Mass assignment: chỉ bind request DTO, không bind entity; field nhạy cảm (`role`, `status`, `balance`, `ownerId`) không nhận từ client.

## CSRF, CORS, Header, Cookie
- CSRF bật khi dùng session/cookie. Chỉ tắt cho API stateless dùng Bearer token, có comment lý do.
- CORS liệt kê origin cụ thể; cấm `*` khi `allowCredentials=true`.
- Giữ security headers mặc định của Spring Security (HSTS, X-Content-Type-Options, X-Frame-Options); thêm CSP nếu phục vụ UI.
- Cookie: `HttpOnly`, `Secure`, `SameSite=Lax/Strict`.

## Secret & dữ liệu nhạy cảm
- Secret chỉ lấy từ env/Vault/KMS (`${DB_PASSWORD}`); cấm trong code, yml được commit, log.
- Không log, không trả về: password, token, OTP, số thẻ, CVV, CCCD, dữ liệu y tế. Mask khi hiển thị (`****1234`).
- Dữ liệu nhạy cảm mã hóa at rest (AES-GCM, key từ KMS); TLS cho mọi kết nối ra ngoài; random bảo mật dùng `SecureRandom`; cấm tự viết crypto, cấm DES/ECB.

## Lỗi & hạ tầng
- Response lỗi chỉ gồm `errorCode`, message đã kiểm soát, `traceId`. Không stack trace, SQL, tên class (`server.error.include-stacktrace=never`).
- Actuator: chỉ expose `health,info,prometheus`; còn lại yêu cầu auth; `health.show-details=when-authorized`.
- Upload: giới hạn dung lượng, kiểm tra content type thật (magic bytes), không tin extension, lưu ngoài webroot.
- Redirect: URL đích phải whitelist (chống open redirect).
- Audit log (ai, làm gì, lúc nào, kết quả) cho đăng nhập, đổi quyền, thanh toán, xóa dữ liệu.
- Không thêm dependency có CVE đã biết; ưu tiên version do Boot BOM quản lý.
