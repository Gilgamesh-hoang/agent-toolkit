# Installing this (for an AI agent)

You are an AI coding agent (Claude Code, Codex, Antigravity, or similar)
that was handed a link to this repo and asked to install something from
it. There is no human running a script for you — follow these steps
yourself.

## 1. Know your environment

- **Which harness are you?** You already know this about yourself. If
  genuinely unsure, ask the user.
- **Which OS?** `uname -s` (macOS/Linux) — if that fails, assume Windows
  and use PowerShell (`$PSVersionTable`).

## 2. Get the repo

If the user already gave you a local path, use it. Otherwise:

```bash
git clone <repo-url> /tmp/agent-toolkit
```

Ask the user if it should live somewhere more permanent than `/tmp`.

## 3. Read `registry.json`

Every skill/rule/agent/workflow is one entry: `id`, `type`, `path`,
`version`, `hash`, `portable`, `harness`, `source`. Before installing an
item, check:

- **`source.type == "remote"`** — the directory at `path` is a stub, not
  the real content. Open `source.json` next to its `SKILL.md`, read
  `origin_url` + `origin_ref`, fetch the real content from there, and
  install *that* — not the stub. Record the installed hash against that
  upstream ref, not against the stub.
- **`portable == false`, or `harness` doesn't list you** — skip it and
  tell the user why (usually: it depends on a mechanism only Claude Code
  has, like subagent `tools:`/`model:` frontmatter, or a specific MCP
  tool).
- **`companions`** — ids of other items this one calls by name at
  runtime (e.g. a skill that dispatches to specific subagents) and that
  must be installed alongside it or it breaks at the first call. Claude
  Code itself has no link between a skill and the agents it invokes —
  `companions` is this repo's own bookkeeping for that. Install every
  companion the same way you installed the item that named it;
  `install.sh`/`install.ps1 link` already does this automatically.

## 3b. Plugins (`registry.json`'s `plugins` array — Claude Code only)

These are whole Claude Code marketplace plugins (bundles of many skills),
not vendored here at all — there's no local content or hash to check,
only a pinned marketplace + version for reference. `install.sh`/`.ps1`
cannot install these: `/plugin` is a Claude Code **slash command**, typed
inside an interactive session, not something a shell script can run. For
each entry, tell the user to run, inside Claude Code:

```
/plugin marketplace add <marketplace.url>
/plugin install <plugin_ref>
```

e.g. for the `ponytail` entry: `/plugin marketplace add
https://github.com/DietrichGebert/ponytail.git` then `/plugin install
ponytail@ponytail`. `pinned_commit` is only a record of what commit this
repo last saw installed — `/plugin install` always takes the
marketplace's current head, it cannot be pointed at a specific commit.

## 3c. MCP servers (`registry.json`'s `mcpServers` array — reference only, never auto-install)

These record the **shape** of an MCP server config (transport, command,
which env vars or headers it needs) — never a real host, connection
string, password or token. Do not write real values into this repo at
any point, including in a PR, a commit message, or a "helpful" example.

To actually connect one: add it to `~/.claude.json`'s `mcpServers` (or a
project's `.mcp.json`) using `args_template`/`auth_via` as the shape, then
fill in the real value from wherever that entry's `note` says to get it
(a team vault, your own account settings, etc.) — ask the user if it
doesn't say. If a `note` carries a CAVEAT (e.g. an access level or a
database that doesn't match its own name), surface that to the user
before suggesting they reuse the config, don't silently copy it.

## 3d. Hooks (`type: "hook"` items — Claude Code only)

A hook is a shell script bound to a Claude Code lifecycle event. Linking
or copying the file (step 4 below) only puts it on disk — it does
**nothing** until it's also registered in a `settings.json`'s top-level
`hooks` object. Read the item's `event`, `matcher` and `timeout_seconds`
fields and merge an entry shaped like this into the target
`settings.json` (project-level `.claude/settings.json`, or
`~/.claude/settings.json` for a global install):

```json
{
  "hooks": {
    "<event>": [
      {
        "matcher": "<matcher, omit this key entirely if null>",
        "hooks": [
          { "type": "command", "command": "bash \"<path to the installed .sh>\"", "timeout": <timeout_seconds> }
        ]
      }
    ]
  }
}
```

Merge into the existing `hooks` object — don't overwrite entries for
other events or other matchers already there. If an item has a `note`
flagging it as not currently wired anywhere upstream (i.e. its origin
never actually registered it), tell the user and let them decide before
adding it. Check the script is still executable after copying/symlinking
(`chmod +x` if not — git preserves the mode on a symlink's target, but a
raw copy on some systems may not).

## 4. Install, by type and by harness

| type | Claude Code target | Codex target | Antigravity |
| --- | --- | --- | --- |
| skill | `~/.claude/skills/<id>/` | `~/.codex/skills/<id>/` | add `{"path": "<repo>/skills/<id>"}` to the project's `.agents/skills.json` `entries` |
| rule | `~/.claude/rules/<basename>` or project `.claude/rules/` | per the project's `AGENTS.md` convention | — |
| agent | `~/.claude/agents/<basename>` or project `.claude/agents/` | not supported | — |
| workflow | project `.claude/workflows/<basename>` | not supported | — |
| hook | `~/.claude/hooks/<basename>` or project `.claude/hooks/`, **plus** a `settings.json` entry — see §3d | not supported | — |

Prefer a **symlink** — it can never drift from this repo:

```bash
mkdir -p ~/.claude/skills
ln -s "<repo>/skills/<id>" "~/.claude/skills/<id>"
```

```powershell
New-Item -ItemType SymbolicLink -Path "$HOME\.claude\skills\<id>" -Target "<repo>\skills\<id>"
```

`install.sh link claude-code --apply` (or `install.ps1 -Command link
-Apply` on Windows) does exactly this for every eligible item in
`registry.json` in one go — use it instead of doing each one by hand when
the user wants "everything".

If you can't symlink (no permission, or the user wants the target project
to be self-contained without this repo as a dependency), **copy** the
directory/file instead, then do step 5.

## 5. Record a lock entry (copies only — skip for symlinks)

Create/update `.skills-lock.json` wherever you copied to (project root, or
`~/.claude/`), one entry per copied item, using the `version`/`hash`
exactly as they appear in `registry.json` right now:

```json
{
  "<id>": { "version": "1.0.0", "hash": "sha256:...", "installed_at": "2026-12-16T00:00:00Z" }
}
```

Schema: `schema/lock.schema.json`.

## 6. Report back

Tell the user, per item: installed or skipped (and why), symlink or copy,
and where. If anything in `registry.json` failed schema validation
(`schema/registry.schema.json`) or had a `status`-reported hash mismatch,
say so instead of installing it silently.

## Checking for drift later

- Symlinked items: never drift by construction.
- Copied items: re-fetch/open this repo's current `registry.json` and run
  `install.sh doctor <path-to-.skills-lock.json>` (or the Windows
  equivalent manually, following `schema/lock.schema.json`) against the
  lockfile you wrote in step 5. `OUTDATED` means the upstream item moved
  on since you copied it.
