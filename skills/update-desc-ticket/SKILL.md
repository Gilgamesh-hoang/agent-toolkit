---
name: update-desc-ticket
description: Replace the description of an existing Xperc task-mgmt ticket via API using the cached token. Use when the user says /update-desc-ticket, "update description", "sửa description ticket", "cập nhật mô tả task", or gives a task id plus new description HTML and asks to update it.
---

# Update Ticket Description

Replaces the whole description of one task (`PATCH https://api2.xperc.com/tasks/<id>` with
`{"type":"description","value":"<html>"}`). Nothing else on the task changes.

```bash
bash "$HOME/.claude/skills/update-desc-ticket/update-desc.sh" <task id> <description-file | ->
```

- `task id` is the **numeric** id (for example `783062`), not the `XCOR-…` key. When the user
  gives only a key, read the ticket first with the `read-ticket` skill and take `id` from it.
- description: the **full** new HTML (this replaces the old one). Write it to a file in the
  scratchpad directory and pass the path, or pipe it on stdin with `-`.
- Output: `{id, name, descriptionLength}`. Report the id to the user.

## Rules

- The old description is overwritten and there is no undo here: when the user wants to add a
  section, read the current description with `read-ticket` first and send old content plus the
  addition, never only the addition.
- HTML limited to the `task-writer` tags (`p`, `strong`, `em`, `ul`, `ol`, `li`, `br`).
- One call per ticket. Use `DRY_RUN=1` to print the body without sending anything.

## Errors (stderr)

- `NO_TOKEN` or `REFRESH_EXPIRED`: the message ends with a `bash …/xperc-refresh-token.sh`
  command. Tell the user to run that exact command themselves, then stop. Never ask for or type
  the password, and never print the token.
- `HTTP 404`: wrong id or no access. Other `HTTP xxx`: show the line as-is.
- The token files live in the `read-ticket` skill folder (shared on purpose, it refreshes them).
