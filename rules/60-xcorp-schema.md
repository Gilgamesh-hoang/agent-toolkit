---
paths:
  - "**/db/changelog/**"
  - "**/*.sql"
  - "**/*Entity.java"
---
# Dự án xcorp: schema PostgreSQL & changeset Liquibase

Bản giống nhau ở `xcorp-backend`, `xcorp-batch`, `xperc-consumer` (sửa thì sửa cả 3 repo). Ghi đè `41-database` ở hai
điểm: **ID giữ `BIGSERIAL`** (không chuyển `SEQUENCE` pooled), **cột thời gian mới `timestamptz` ↔ `Instant`**.

## Bối cảnh bắt buộc nắm
- Một DB PostgreSQL dùng chung cho backend, batch, consumer. Changelog chỉ có ở `xcorp-backend`
  (`src/main/resources/db/changelog/`). batch/consumer cần đổi schema → kéo theo task backend; entity ở đó phải khớp.
- `mvn liquibase:update` chạy trong `docker build` (Dockerfile) của **mọi** môi trường, kể cả production, **trước** khi
  pod mới lên (RollingUpdate, pod boot ~17 phút) → trong suốt rollout, code cũ chạy trên schema mới. Liquibase không tự
  rollback khi deploy lỗi.
- `ddl-auto: none`: entity lệch schema chỉ lỗi lúc chạy tới câu SQL, không lỗi lúc khởi động.
- Không chạy Liquibase ở local: `liquibase.yaml` trỏ DB dev thật. Changeset lên môi trường chỉ qua pipeline sau merge.

## 1. Vị trí, định danh, đánh số
- Thêm changeset vào **cuối file version hiện hành** (`schema/v_0.0.2.sql`). Tạo file version mới → nêu đề xuất kèm lý do trước khi làm
  (`includeAll` chạy file theo alphabet; trong file chạy theo thứ tự xuất hiện, không theo số).
- **Cấm** thêm changeset vào `db/changelog/test/` (`test_data.sql` được include trên mọi môi trường, kể cả production).
  Seed/reference data của tính năng đi cùng changeset của tính năng.
- Header: `--changeset <author>:<số>` (+ `runInTransaction:false` khi cần), dòng tiếp theo `--comment: XCOR-n <lý do>`.
- **Số changeset = số cao nhất trên `origin/master`, `origin/staging`, `origin/develop` (sau `git fetch`) + 1**; nhiều
  changeset trong task thì tăng liên tiếp. Lệnh kiểm:
  `git grep -h -oE '^--changeset [^: ]+:[0-9]+' origin/master origin/staging origin/develop -- src/main/resources/db/changelog | sed 's/.*://' | sort -n | tail -1`
  (team agent: `team changeset-check`).
- **Kiểm lại trước MỖI lần tạo/cập nhật MR** (mọi đích): số đã bị changeset khác dùng, hoặc ≤ số cao nhất trên môi
  trường → **dừng, báo** (không tự xử lý). MR khác chưa merge có thể giữ cùng số — lần kiểm sau sẽ thấy khi nó merge.
- Đổi số/author/nội dung changeset **chỉ khi nó chưa merge vào môi trường nào**. Đã merge (kể cả chỉ develop = đã áp
  lên DB dev) → bất biến: đổi id/author thì Liquibase chạy lại như changeset mới; đổi nội dung thì lỗi checksum. Sửa =
  changeset mới.
- Một changeset = một thay đổi logic. DDL và DML (data migration) tách changeset.

## 2. Rollback
- Mọi changeset có `--rollback`: đảo ngược đúng thứ tự, idempotent (`IF EXISTS`), đưa schema về đúng trạng thái trước.
- Changeset làm mất dữ liệu (drop column/table, `UPDATE`/`DELETE` dữ liệu, thu hẹp kiểu) → backup trước vào bảng
  `bk_<xcor_n>_<mô tả>` trong cùng changeset, rollback khôi phục từ backup (mẫu: `tung.nguyen:989` trên develop). Không khôi phục được →
  ghi rõ trong `--comment` và MR, nêu đề xuất kèm lý do trước khi làm.
- Rollback không chạy thử được ở local → review bằng đọc; MR ghi rõ "rollback chưa chạy".

## 3. Khi thay đổi schema phải xét
- **FK**: quan hệ bắt buộc có FK; `ON DELETE` chọn có chủ đích (`CASCADE` phải nêu lý do); cột FK luôn có index. Thêm
  FK vào bảng lớn đã có: `ADD CONSTRAINT … NOT VALID`, rồi `VALIDATE CONSTRAINT` ở changeset riêng.
- **Index**: cho mọi cột dùng trong `WHERE`/`JOIN`/`ORDER BY` của query mới (thứ tự composite theo `41-database`).
  Bảng đã có dữ liệu → `CREATE INDEX CONCURRENTLY IF NOT EXISTS` + `runInTransaction:false`, **mỗi index một
  changeset** (lỗi giữa chừng để lại index INVALID mà `IF NOT EXISTS` sẽ bỏ qua khi chạy lại). Partial index
  (`WHERE col IS NOT NULL`) khi cột phần lớn NULL. Không tạo index trùng/thừa (index `(a,b)` đã phủ `(a)`).
  Comment một dòng: query nào cần index.
- **Constraint**: `NOT NULL` khi nghiệp vụ bắt buộc; `UNIQUE` là chốt chặn chống trùng; `CHECK` cho cột enum dạng
  varchar. Tên: `idx_` / `uq_` / `fk_` / `ck_` + `<bảng>_<cột>`.
- **Default**: default hằng số khi thêm cột là an toàn; default volatile trên bảng đã có dữ liệu làm rewrite bảng.
  Thêm `NOT NULL` cho cột đã có: thêm nullable → backfill theo batch → `SET NOT NULL` (changeset riêng).
- **Kiểu dữ liệu**: ID `BIGSERIAL`/`BIGINT`; thời gian mới `timestamptz` (entity `Instant`), không đổi kiểu cột
  `timestamp` cũ trong task tính năng; tiền `numeric(p,s)`; `varchar(n)` theo giới hạn nghiệp vụ; `boolean` có default.
  `jsonb` chỉ cho thuộc tính không join/không làm khóa; có lọc trên jsonb → GIN hoặc expression index.
- **Cột audit**: bảng mới có `created_at`, `modified_at` (`timestamptz NOT NULL DEFAULT now()`), khớp `AbstractEntity`.
- **Khóa & thời gian chạy**: `ALTER` trên bảng nóng → `SET lock_timeout` trong changeset. Data migration lớn chạy theo
  batch, không `UPDATE` toàn bảng trong một transaction; idempotent khi chạy lại.
- **Entity**: cập nhật entity ở backend và ở batch/consumer nếu chúng map bảng đó, cùng task.
- **Dữ liệu nhạy cảm**: cột chứa PII/secret nêu rõ trong plan; cân nhắc mã hóa/hash; không seed secret vào changeset.

## 4. Tương thích ngược (expand → migrate → contract)
Changeset phải chạy được với **code đang chạy** (bản cũ) và code mới.
| An toàn | Phá vỡ (cấm làm trực tiếp) |
|---|---|
| Thêm bảng, cột nullable/có default, index, FK nullable | Đổi tên / xóa cột, bảng; đổi kiểu, thu hẹp độ dài |
| | Thêm cột `NOT NULL` không default; thêm `CHECK`/`UNIQUE` chặt hơn dữ liệu code cũ ghi |
| | Đổi ý nghĩa giá trị (enum, cờ) bằng data migration |
Thay đổi phá vỡ: expand (thêm mới, code ghi cả hai, backfill) → migrate (code đọc mới) → contract (xóa cũ) ở task/release
sau, khi không còn code nào (kể cả batch/consumer) dùng phần cũ.

## 5. Chuẩn hóa hay tốc độ
- Mặc định chuẩn hóa tới 3NF; mỗi dữ liệu có một nguồn gốc (source of truth).
- Phi chuẩn hóa (cột dư thừa, bảng tổng hợp, `jsonb` gộp, counter cache) chỉ khi chỉ ra query cụ thể cần nó (tần suất,
  khối lượng, độ trễ). Plan phải ghi: nguồn gốc, cơ chế đồng bộ (cùng transaction / event / job), độ trễ lệch chấp
  nhận được. Dữ liệu cần nhất quán tuyệt đối (tiền, số dư, quyền) không phi chuẩn hóa nếu không cập nhật nguyên tử.
- Cân nhắc theo ngữ cảnh: đọc nhiều/ghi ít, kích thước và tốc độ tăng của bảng, yêu cầu nhất quán. Bảng tăng theo
  thời gian (log, audit, timeline) tính retention/partition ngay từ đầu.
- Không đo được `EXPLAIN` trên dữ liệu thật → plan và MR ghi giả định kích thước bảng và query, ghi rõ "chưa đo".
