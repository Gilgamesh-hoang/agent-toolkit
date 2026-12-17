# Tuyệt đối không

Áp dụng cho mọi thay đổi. Chỉ được làm khác khi người dùng yêu cầu rõ ràng — khi đó phải nêu rủi ro trước khi làm.

## Security
- Hardcode secret (password, API key, token, private key) trong code, config được commit, test fixture.
- Log hoặc trả về password, token, OTP, số thẻ, CVV, CCCD, PII.
- Nối chuỗi SQL/JPQL/native query, command, path với dữ liệu đầu vào.
- Tắt cơ chế bảo vệ (authZ, CSRF, validation, TLS verify) mà không có lý do được ghi rõ.

## Chất lượng & exception
- Sửa/xóa assertion, `@Disabled`, `-DskipTests` để "cho qua" build.
- Nuốt exception (catch rỗng, chỉ log rồi bỏ qua ở tầng giữa); `catch (Throwable|Error)`; ném lại làm mất `cause`.
- Trả `null` cho collection; dùng exception làm luồng điều khiển.

## Dữ liệu
- Sửa migration đã áp dụng; `ddl-auto=update/create` ngoài profile local/test.
- Ghi/xóa dữ liệu môi trường thật để thử nghiệm; chạy DML hàng loạt không có `WHERE` hoặc không giới hạn.

## Vận hành
- Chạy lệnh phá hủy: `git push --force`, `git reset --hard`, `git clean -f`, `DROP/TRUNCATE`, `flyway clean`, `mvn deploy`.
- Tự nâng version Java/Spring Boot/plugin hoặc thêm dependency: cần thì nêu đề xuất kèm lý do, không tự làm.
- Đoán khi không chắc: nêu giả định hoặc hỏi.
