---
name: task-writer
description: Viết task title + task description cho ticket (Jira/GitLab/xperc) dưới dạng HTML block để copy-paste thẳng vào text editor của tool. Dùng khi người dùng nói "tạo task title", "viết task description", "tạo title và description", "mô tả task", "write task title/description", "tạo mô tả ticket", "viết ticket", hoặc yêu cầu tương đương. Title luôn tiếng Anh ngắn gọn; description viết cho BA/QC đọc hiểu, thiên về business logic, KHÔNG chứa code trừ khi được yêu cầu rõ.
---

# Task Writer

Sinh ra 2 thứ, không hơn:

1. **Task title** — 1 dòng, tiếng Anh, ngắn gọn.
2. **Task description** — 1 khối HTML duy nhất, để người dùng copy nguyên khối paste vào text editor.

## Rules — Title

- Tiếng Anh, imperative hoặc noun phrase, ≤ 12 từ.
- Mô tả **kết quả**, không mô tả cách làm.
- Không prefix ticket ID (`XCOR-xxxxx`), tool tự gắn.
- Không chấm cuối câu.

Ví dụ tốt: `Fix check-in rejected early when a shift rule is out of window`
Ví dụ xấu: `Update CheckInRuleService.validate() to skip OutOfWindowException` (lộ code, dài)

## Rules — Description

- **Ngôn ngữ business**, BA/QC đọc hiểu không cần mở code.
- **CẤM code**: không class/method/field name, không snippet, không stack trace, không tên bảng DB, không endpoint — **trừ khi người dùng yêu cầu rõ** ("thêm code", "kèm technical detail", "cho dev đọc").
  - Dịch sang ngôn ngữ nghiệp vụ: `CheckInRule.priority` → "thứ tự ưu tiên của rule"; `throw BusinessException` → "trả về lỗi cứng".
- Viết bằng tiếng Anh (khớp với title) trừ khi người dùng yêu cầu tiếng Việt.
- Mỗi bullet là một mệnh đề kiểm chứng được. Không viết văn.
- Không bịa: thiếu thông tin (số liệu, giờ giấc, tên shift, hành vi mong đợi) thì **hỏi trước khi viết**, hoặc để `<em>TBD</em>` và nói rõ cho người dùng.

### Budget — NGẮN là mặc định

Description dài là description không ai đọc. Giới hạn cứng, chỉ nới khi người dùng nói rõ ("viết chi tiết", "dài hơn"):

- **Summary**: ≤ 3 câu.
- **Mỗi section `<ul>`/`<ol>`**: ≤ 4 bullet.
- **Mỗi bullet**: 1 câu, ≤ 25 từ. Cắt mệnh đề giải thích thừa.
- **Test Scenarios**: 2 scenario, tối đa 3 (1 case chính + 1 regression). Không liệt kê mọi biến thể.
- **Notes / Out of Scope**: ≤ 3 bullet, mỗi cái 1 dòng. Không có gì thì bỏ hẳn section.
- **Tổng**: ≤ 60 dòng HTML.

Cắt trước khi xuất: số liệu lặp lại ở nhiều section → giữ 1 chỗ; bullet nào chỉ diễn giải lại bullet trên → xoá; câu nào bỏ đi mà QC vẫn test được → bỏ.

## Output format (bắt buộc)

Trả về title dạng text thường, rồi description trong **một fenced code block** để copy sạch.

HTML rules:

- Chỉ dùng: `<p>`, `<strong>`, `<em>`, `<ul>/<li>`, `<ol>/<li>`, `<br>`.
- Không dùng: heading tag, `<div>`, `class`, `style`, inline CSS.
- Escape HTML entity: `'` → `&#39;`, `"` → `&quot;`, `&` → `&amp;`, em dash → `&mdash;`, en dash → `&ndash;`.
- Header của mỗi section là `<p><strong>Tên section</strong></p>`.
- Chèn **2 dòng trống** giữa các block top-level; `<li>` thụt vào bằng 1 tab.
- Kết thúc bằng `<p><br></p>`.

### Section skeleton — Bug

```
Summary → Current Behavior (bug) → Impact → Expected Behavior (after fix)
→ Acceptance Criteria → Test Scenarios → Notes
```

- **Summary**: 1 đoạn, chuyện gì sai, ở đâu, ai bị ảnh hưởng.
- **Current Behavior (bug)**: `<ul>`, hành vi thực tế hiện tại.
- **Impact**: `<ol>`, hậu quả nghiệp vụ (user thấy gì, support tốn gì).
- **Expected Behavior (after fix)**: `<ul>`, hành vi đúng.
- **Acceptance Criteria**: `<ul>`, điều kiện QC tick pass/fail.
- **Test Scenarios**: mỗi scenario là `<p><strong>Scenario N &mdash; tiêu đề</strong></p>` + `<ul>` gồm đúng 3 bullet: **Setup:**, **Actual (before fix):**, **Expected (after fix):**. Luôn có ít nhất 1 scenario kiểm tra hành vi cũ *đúng* vẫn không bị phá.
- **Notes**: những thứ liên quan nhưng **ngoài scope**, ghi rõ `(separate ticket)` / `(separate issue)`. Bỏ section này nếu không có gì.

### Section skeleton — Feature / Change request

```
Summary → Business Context → Scope → Expected Behavior
→ Acceptance Criteria → Test Scenarios → Out of Scope
```

Cùng quy tắc format. `Out of Scope` thay cho `Notes`.

## Reference

Mẫu bug hoàn chỉnh (đúng escaping, đúng spacing, đúng tone): `reference/bug-example.html`.
Đọc file này trước khi viết bug description đầu tiên.

## Workflow

1. Đọc yêu cầu. Nếu có branch/commit/diff liên quan → đọc để hiểu nghiệp vụ, **rồi bỏ hết chi tiết kỹ thuật đi**.
2. Thiếu thông tin quyết định (hành vi mong đợi, số liệu, tên shift/config) → hỏi 1 lần, gọn.
3. Chọn skeleton bug hay feature.
4. Xuất title + code block HTML. Không thêm lời dẫn dài, không giải thích lại nội dung vừa viết.
