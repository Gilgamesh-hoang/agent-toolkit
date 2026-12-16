---
name: find-bug-owner
description: Dùng git để tìm commit và người gây ra một bug, kể cả bug đã fix và đã commit. Dùng khi người dùng gõ /find-bug-owner (có hoặc không có tham số, "trong task này"), hoặc hỏi "ai gây ra bug này", "người chịu trách nhiệm cho bug", "bug này do ai", "commit nào gây lỗi", "who introduced this bug". Tham số nhận mã/link ticket, commit hash, file:dòng, hoặc mô tả lỗi.
---

# Find Bug Owner

Trace a bug to the commit that introduced it. Report in the user's language.

Everything here is read-only: no checkout, no branch change, no ticket comment, no message to anyone. The answer names a person, so it must rest on evidence and stay in the chat.

## 1. Pick the task

An explicit argument wins: ticket key or link, commit hash (treat as the fix), `file:line`, or a description of the symptom.

With no argument, or "trong task này":

1. The ticket being discussed in this conversation.
2. The ticket key in `git branch --show-current`.
3. The uncommitted diff (`git diff HEAD`), treated as the fix in progress.

Say which task you picked. If 1 and 2 name different tickets, or nothing is found, ask.

For a ticket, read it with the `read-ticket` skill when available, including screenshots and videos.

## 2. Find the fix

```bash
git log --all --no-merges -i -E --grep='<KEY>([^0-9]|$)' --date=short --format='%h | %an | %ad | %s'
```

- The same patch cherry-picked onto several branches is one fix (compare with `git show <hash> | git patch-id --stable`).
- Not every commit carrying the key is a fix. Read the diffs and ignore tests, formatting and unrelated changes.
- With several fix commits, "before the fix" means the parent of the earliest one that touched the faulty code.
- No commit found: `git fetch`, search again, then ask for the hash.
- Not fixed yet: locate the faulty code from the symptom first, and use `HEAD` wherever `<fix>^` appears below.

State the root cause in one or two sentences before looking at authors. If you cannot point to the wrong line or behaviour, say so and stop; naming someone on a guess is worse than no answer.

## 3. Trace the origin on the pre-fix code

Blaming the current code returns whoever fixed it, so always start from `<fix>^`. Take line numbers from the old side of `git show -U0 <fix>`.

| What the fix did | How to find the origin |
|---|---|
| Changed or removed lines | `git blame -w -M -C --date=short -L <start>,<end> <fix>^ -- <file>` |
| Only added lines (something was missing) | There is no old line to blame. Find who created the code that should have had it: `git log <fix>^ --follow --diff-filter=A -- <file>`, and `git log <fix>^ -S'<symbol>' -- <file>` to learn whether it existed and was removed |
| Logic that changed over several commits | `git log -L <start>,<end>:<file> <fix>^` |
| It used to work and no line explains why | Compare with an older revision. `git bisect` moves the checkout, so ask first and run it in a temporary worktree |

If blame lands on a rename, move, format or merge commit, look past it (`--ignore-rev <hash>`, or `git show` and follow the code to its source).

A search can return several candidates for one origin. Rebased or amended copies (same author, author date and subject) count once. Before saying a commit created a file, check `git show --name-status <hash> -- <file>` shows `A`; `M` means it only edited it.

## 4. Separate two roles

- **Introduced**: the commit that wrote the faulty or incomplete code.
- **Exposed**: a later commit that made it visible, such as a new feature that first exercised that path. Often a different person. Omit the row when there is none.

For "exposed", check that the commit really changed the triggering behaviour; a commit merely touching the same file does not count.

## 5. Report

**Task** and **root cause**, then:

| Vai trò | Tác giả | Ngày | Commit | Ticket |
|---|---|---|---|---|
| Gây ra lỗi | | | | |
| Làm lỗi lộ ra | | | | |
| Đã sửa | | | | |

Then, briefly:

- **Bằng chứng**: the git commands that produced each row.
- **Độ chắc chắn**: cao (blame points at the exact faulty line) / vừa (omission or several candidates) / thấp (history squashed, code copied in, mixed fix). Say why.
- **Suy luận và chưa kiểm**: anything git did not show. A cause in another repository (for example the frontend) is "chưa kiểm" there; do not guess a name.

Keep the tone neutral. Git shows who wrote a line, not who is at fault: the author may have followed the spec of that time. Use author names only, not email addresses.
