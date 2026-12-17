# agent-toolkit

Personal, harness-agnostic collection of AI coding-agent skills, rules,
subagents and workflows — one source of truth, installable into Claude
Code, Codex, Antigravity, or whatever comes next, on macOS, Linux or
Windows.

> **Status: private, work in progress.** The public/private split and a
> secret/internal-content filter for anything meant to go fully public are
> still being decided — don't assume anything here is safe to make public
> as-is yet.

## Why this exists

Individual harnesses (Claude Code, Codex, Antigravity, ...) each invented
their own place to look for skills/rules/agents, and their own install
convention. This repo keeps exactly one real copy of each item, with an
explicit version + content hash, and lets an agent — not a human running a
script — install from it into whichever harness is asking, by reading
[`INSTALL.md`](./INSTALL.md).

## Structure

```text
agent-toolkit/
├── README.md              # this file
├── INSTALL.md              # the entrypoint an AI agent reads to self-install
├── CONTRIBUTING.md         # how to add a new skill/rule/agent/workflow
├── registry.json           # machine-readable manifest: every item, version, hash, source
├── schema/
│   ├── registry.schema.json
│   └── lock.schema.json    # shape of the .skills-lock.json a CONSUMING project writes
├── install.sh               # macOS/Linux: link | status | doctor
├── install.ps1              # Windows (PowerShell) equivalent
├── skills/<id>/SKILL.md     # one directory per skill (+ optional references/, scripts/, source.json)
├── rules/<id>.md            # always-on conventions, one file each
├── agents/<id>.md           # Claude-Code-style subagent definitions
├── workflows/<id>.js        # Workflow-tool scripts (Claude Code only, see workflows/README.md)
├── hooks/<id>.sh            # Claude Code lifecycle hook scripts (see INSTALL.md §3d — not auto-wired into settings.json)
└── templates/               # starting points for each artifact type, including a remote-skill stub
```

`registry.json` also has a top-level `plugins` array for whole Claude Code
marketplace plugins (ponytail, mattpocock-skills, agent-skills) — these
aren't vendored at all, just pinned for reference; see `INSTALL.md`
§3b for why they install differently from everything else here.

There's also a top-level `mcpServers` array: the MCP servers this user
has configured, recorded as **connection shape only** — transport,
command, and the *names* of required env vars/headers. No host, no
connection string, no token or password is ever stored here; see
`INSTALL.md` §3c. A couple of entries carry a CAVEAT note (an access
level or a target database that doesn't match the entry's own name) —
read those before reusing a config on a new machine.

## Index

Every item below comes straight from `registry.json` — open a type to browse it.

<details>
<summary><strong>Skills (17)</strong></summary>

- [`changelog-entry`](skills/changelog-entry) (1.0.0) — Use when the user asks to add a changelog entry or write release notes.
- [`create-merge-request`](skills/create-merge-request) (1.0.0) — Create a GitLab Merge Request following the daily workflow: sync, push, open Draft MR.
- [`create-ticket`](skills/create-ticket) (1.0.0) — Create an Xperc task-mgmt ticket from a name and an HTML description via the cached token.
- [`daily-report`](skills/daily-report) (1.0.0) — Summarize a day's work across every Claude Code session plus git commits into a dated report.
- [`demo-video`](skills/demo-video) (1.0.0) — Record scripted, captioned demo/walkthrough videos of a web app UI with Playwright.
- [`design-taste-frontend`](skills/design-taste-frontend) (1.0.0) — tasteskill v2 — anti-slop art direction for websites, distilled from 247 curated gallery sites.
- [`find-bug-owner`](skills/find-bug-owner) (1.0.0) — Use git to find the commit and person who introduced a bug, even an already-fixed one.
- [`hoang-team-report-ai`](skills/hoang-team-report-ai) (1.0.0) — Roll up the whole team's Daily Reports from the xperc chat channel into one summary, flagging who's missing a report.
- [`impeccable`](skills/impeccable) (4.8.0) — Design, redesign, critique, polish or harden a frontend interface (web, dashboard, native screen).
- [`nplus-test`](skills/nplus-test) (1.0.0) — Write a test that also catches N+1 queries via hypersistence SQLStatementCountValidator + H2.
- [`read-issue`](skills/read-issue) (1.0.0) — Read a Syrix chat issue (report-problem) via API using the cached token — no browser login.
- [`read-ticket`](skills/read-ticket) (1.0.0) — Read an Xperc task-mgmt ticket via API using the cached token — no browser login.
- [`report-be`](skills/report-be) (1.0.0) — Build an end-of-day Daily Report for the BE leader/team from Xperc tasks + GitLab MRs created that day.
- [`springboot-testing`](skills/springboot-testing) (1.0.0) — Write high-quality Spring Boot unit/integration tests with a spec-driven oracle.
- [`task-writer`](skills/task-writer) (1.0.0) — Write a task title + description as an HTML block, ready to paste into Jira/GitLab/Xperc.
- [`ui-ux-pro-max`](skills/ui-ux-pro-max) (1.0.0) — UI/UX design intelligence for web, mobile and desktop — styles, palettes, fonts, guidelines, icons.
- [`update-desc-ticket`](skills/update-desc-ticket) (1.0.0) — Replace the description of an existing Xperc task-mgmt ticket via API.

</details>

<details>
<summary><strong>Rules (15)</strong></summary>

- [`no-secrets-in-commits`](rules/no-secrets-in-commits.md) (1.0.0) — Never stage or commit a file that looks like it holds a credential.
- [`xcorp-backend-00-hard-rules`](rules/xcorp-backend/00-hard-rules.md) (1.0.0) — Absolute-never list: hardcoded secrets, swallowed exceptions, destructive ops.
- [`xcorp-backend-01-stack-adaptive`](rules/xcorp-backend/01-stack-adaptive.md) (1.0.0) — Version-gated Java 17 / Spring Boot 2.7 / Maven syntax and library rules.
- [`xcorp-backend-10-clean-code`](rules/xcorp-backend/10-clean-code.md) (1.0.0) — Clean Code/Java convention rules (naming, structure, Lombok, logging, comments).
- [`xcorp-backend-15-exception-handling`](rules/xcorp-backend/15-exception-handling.md) (1.0.0) — Exception design, performance, transaction/async and REST error-mapping rules.
- [`xcorp-backend-20-solid-patterns`](rules/xcorp-backend/20-solid-patterns.md) (1.0.0) — Layering + SOLID checklist with violation signals, forbidden anti-patterns.
- [`xcorp-backend-30-security`](rules/xcorp-backend/30-security.md) (1.0.0) — OWASP Top 10 + API Security Top 10 checklist.
- [`xcorp-backend-40-api-performance`](rules/xcorp-backend/40-api-performance.md) (1.0.0) — Mandatory API/job performance budget: query count, pagination, timeouts, resilience.
- [`xcorp-backend-41-database`](rules/xcorp-backend/41-database.md) (1.0.0) — Query/index, JPA/Hibernate, transaction, locking and repository-pattern rules.
- [`xcorp-backend-42-concurrency-memory`](rules/xcorp-backend/42-concurrency-memory.md) (1.0.0) — Thread-safety, executor/async rules, and memory-leak sources to avoid.
- [`xcorp-backend-43-cache-io-storage`](rules/xcorp-backend/43-cache-io-storage.md) (1.0.0) — Cache TTL/key rules, I/O streaming, HTTP client reuse, idempotent messaging.
- [`xcorp-backend-50-testing`](rules/xcorp-backend/50-testing.md) (1.0.0) — Dev-test scope, coverage, and mandatory N+1 detection rules.
- [`xcorp-backend-60-xcorp-schema`](rules/xcorp-backend/60-xcorp-schema.md) (1.0.0) — xcorp's Postgres/Liquibase schema rules: changeset numbering, rollback-with-backup.
- [`xcorp-backend-naming`](rules/xcorp-backend/naming.md) (1.0.0) — Name every symbol by business meaning, never by UI/presentation words.
- [`xcorp-backend-workflow`](rules/xcorp-backend/workflow.md) (1.0.0) — Multi-agent orchestration flow (planner → coder → test-writer → reviewer) for xcorp-backend.

</details>

<details>
<summary><strong>Agents (10)</strong></summary>

- [`business-analyst`](agents/business-analyst.md) (1.0.0) — Analyze business processes, gather stakeholder requirements, find process-improvement opportunities.
- [`changelog-writer`](agents/changelog-writer.md) (1.0.0) — Write a Keep-a-Changelog-style entry for a finished change, before committing.
- [`impeccable-asset-producer`](agents/impeccable-asset-producer.md) (4.8.0) — Produce clean reusable raster assets from approved Impeccable mock references.
- [`impeccable-documenter`](agents/impeccable-documenter.md) (4.8.0) — Record DESIGN.md and its sidecar from a finished Impeccable build.
- [`impeccable-finish-reviewer`](agents/impeccable-finish-reviewer.md) (4.8.0) — Review a finished Impeccable build against its direction contract and quality bar.
- [`impeccable-manual-edit-applier`](agents/impeccable-manual-edit-applier.md) (4.8.0) — Apply leased Impeccable live manual copy-edit batches to source.
- [`xcorp-backend-coder`](agents/xcorp-backend-coder.md) (1.0.0) — Implements an already-approved plan in xcorp-backend — production code only, no tests.
- [`xcorp-backend-planner`](agents/xcorp-backend-planner.md) (1.0.0) — Read-only explorer/planner for xcorp-backend; returns a plan for approval, never writes code.
- [`xcorp-backend-reviewer`](agents/xcorp-backend-reviewer.md) (1.0.0) — Read-only reviewer for uncommitted xcorp-backend changes; reports findings, never edits.
- [`xcorp-backend-test-writer`](agents/xcorp-backend-test-writer.md) (1.0.0) — Writes and runs unit/integration/N+1 tests for xcorp-backend.

</details>

<details>
<summary><strong>Hooks (5)</strong></summary>

- [`xcorp-backend-clean-code-check`](hooks/xcorp-backend/clean-code-check.sh) (1.0.0) — Stop — blocks ending the turn while a changed method is over 100 lines or uses FetchType.EAGER.
- [`xcorp-backend-detect-stack`](hooks/xcorp-backend/detect-stack.sh) (1.0.0) — SessionStart — detects Java/Spring Boot/Maven stack, prints a STACK PROFILE into context.
- [`xcorp-backend-guard-bash`](hooks/xcorp-backend/guard-bash.sh) (1.0.0) — PreToolUse:Bash — blocks destructive commands (rm -r, force push, DROP/TRUNCATE, ...).
- [`xcorp-backend-post-edit-check`](hooks/xcorp-backend/post-edit-check.sh) (1.0.0) — PostToolUse:Edit/Write/MultiEdit — flags anti-patterns in just-changed lines (secrets, N+1, ...).
- [`xcorp-backend-verify-on-stop`](hooks/xcorp-backend/verify-on-stop.sh) (1.0.0) — Stop (opt-in) — runs mvn test-compile/test on uncommitted changes before ending the turn.

</details>

## The five artifact types

| Type | Portable across harnesses? | Notes |
| --- | --- | --- |
| `skill` | Usually yes — it's prose a model reads | Harness only differs in *where* you put the folder |
| `rule` | Usually yes | Always-loaded context; keep short |
| `agent` | Often no | Depends on the harness's subagent mechanism (tools/model frontmatter) |
| `workflow` | Rarely | Depends on a specific orchestration engine (today: Claude Code's `Workflow` tool) |
| `hook` | No — Claude Code only | A shell script reacting to a tool-call lifecycle event; placing the file is not enough, it must also be registered in `settings.json` (`event`/`matcher`/`timeout_seconds` on the item record it) — see `INSTALL.md` §3d |

Each item's `portable` + `harness` fields in `registry.json` state this
explicitly instead of leaving an installer to guess and silently fail.

## Where a skill's content actually lives — `source.type`

- `authored` — written here, this repo is the source of truth.
- `vendored` — copied in from elsewhere on purpose, `origin_url`/`origin_ref`
  record where from and at what point; it will drift from upstream until
  someone re-syncs it by hand.
- `remote` — not copied in at all. The folder is a stub; the real content
  lives at `origin_url`/`origin_ref` and an installing agent fetches it
  from there. See `templates/remote-skill-template/`.

## Installing

Point any coding agent at this repo and ask it to install from it — it
should read [`INSTALL.md`](./INSTALL.md) and do the rest itself. For
yourself, `./install.sh status` shows drift between `registry.json` and
the real file contents; `./install.sh link claude-code --apply` symlinks
everything eligible into `~/.claude/`.

## Contributing

See [`CONTRIBUTING.md`](./CONTRIBUTING.md).
