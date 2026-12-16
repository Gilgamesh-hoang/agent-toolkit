---
name: create-ticket
description: Create an Xperc task-mgmt ticket from a name and an HTML description via API using the cached token, with the user's default project, type, priority, status, sprint, version and parent task. Use when the user says /create-ticket, "tạo ticket", "tạo task trên xperc", "create ticket", or gives a title and description and asks to create it.
---

# Create Ticket

Creates one task on Xperc (`POST https://api2.xperc.com/tasks/`). Reporter and assignee are the
token's own user. The other fields come from `defaults.json` next to this file.

```bash
bash "$HOME/.claude/skills/create-ticket/create.sh" "<name>" <description-file | -> [--set key=json ...]
```

- `name`: one line, English, no ticket id prefix (same rules as the `task-writer` skill).
- description: HTML as produced by `task-writer`. Write it to a file in the scratchpad directory
  and pass the path, or pipe it on stdin with `-`. Never paste long HTML as a shell argument.
- Output: `{id, key, name}` of the created task. Report the id to the user.

## Defaults and overrides

`defaults.json` holds `projectId`, `typeId`, `priorityId`, `statusId`, `sprintId`, `versionIds`
and `parentTaskId`. The sprint, version and parent task belong to a release and go stale: when
the user names a different one, pass `--set sprintId=13300`, `--set versionIds=[7300]`,
`--set parentTaskId=null` (value is parsed as JSON, otherwise sent as a string). When it is
a lasting change, edit `defaults.json` instead.

## Rules

- Create only what the user asked for: one call per ticket, and run it only after the user
  invoked this skill or explicitly asked to create the ticket.
- Check the title and description first (title ≤ 12 words, HTML limited to the `task-writer`
  tags). Use `DRY_RUN=1` before the call to print the body without sending anything.
- An accidental duplicate cannot be undone from here: do not retry a call that returned a task id.

## Errors (stderr)

- `NO_TOKEN` or `REFRESH_EXPIRED`: the message ends with a `bash …/xperc-refresh-token.sh`
  command. Tell the user to run that exact command themselves, then stop. Never ask for or type
  the password, and never print the token.
- `HTTP 4xx`: show the line as-is. A 400 usually means a stale sprint, version or parent id in
  `defaults.json`.
- The token files live in the `read-ticket` skill folder (shared on purpose, it refreshes them).
