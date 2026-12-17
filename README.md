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
