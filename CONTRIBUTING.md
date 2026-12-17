# Contributing

## Adding a new item

1. Pick the type: `skill` (`skills/<id>/SKILL.md`), `rule`
   (`rules/<id>.md`), `agent` (`agents/<id>.md`), `workflow`
   (`workflows/<id>.js`) or `hook` (`hooks/<id>.sh`). Copy the matching
   file from `templates/`.
2. For a skill, also add `source.json` next to `SKILL.md` — see
   "Where content comes from" below for which `type` to use.
3. Compute its hash the same way `install.sh` does, so `status` reports
   `OK` instead of `DRIFT`:

   ```bash
   # single file (rule/agent/workflow):
   shasum -a 256 path/to/file.md

   # directory (skill):
   ( cd skills/<id> && find . -type f ! -name '.DS_Store' | sort | while IFS= read -r f; do shasum -a 256 "$f" | awk '{print $1}'; done ) | shasum -a 256 | awk '{print $1}'
   ```

4. Add the entry to `registry.json` (validate against
   `schema/registry.schema.json`) with `version: "1.0.0"` and the hash
   from step 3.
5. Add a line for it under the matching `<details>` block in `README.md`'s
   Index section (id, version, path, one-line description) — keep the
   list alphabetical within its block.
6. Run `./install.sh status` — every item should say `OK`.
7. If this item only works because it calls another item by name at
   runtime (a skill that dispatches to specific subagents, say), add
   their ids to its `companions` array so `install.sh link` installs
   them together instead of this one failing on first use elsewhere.

## Bumping an existing item

Recompute the hash (step 3 above), bump `version` (semver: patch for a
wording fix, minor for new behaviour, major for a breaking change to what
it expects from the caller), and update both fields in `registry.json` in
the same commit as the content change. A content change with no version
bump is a bug in the PR — `./install.sh status` will catch it (`DRIFT`
means the stored hash no longer matches, i.e. you forgot this step).

## Where content comes from — `source.type`

- **`authored`** — you wrote it for this repo. `origin_url`/`origin_ref`
  stay `null`.
- **`vendored`** — you copied someone else's skill in because you want a
  local, possibly-modified copy. Set `origin_url` + `origin_ref` to where
  you got it and at what commit/tag, and `license` to its actual license.
  It will silently drift from upstream — that's an accepted tradeoff of
  vendoring, not a bug.
  If you can't actually identify the upstream (found it already installed
  locally, no README/frontmatter attribution, don't remember downloading
  it) — still mark it `vendored`, not `authored`: leave `origin_url`/
  `origin_ref`/`license` as whatever you genuinely know (often `null`),
  and add a plain-English `"note"` field next to them saying what's known
  (install date, any version/license the file states itself) and that the
  real origin isn't traced. A honest "unknown" beats a confident guess.
  A `"note"` field is also fine directly on an `item` entry (not just
  inside `source`) for a caveat that isn't about origin — e.g. a hidden
  dependency on something outside the item's own folder.
- **`remote`** — you found a skill you like but don't want to duplicate.
  Use `templates/remote-skill-template/` to create a *stub*: its
  `SKILL.md` should have the real trigger `description` (copied from
  upstream, so it still fires correctly) but the body just points at
  `source.json`'s `origin_url`/`origin_ref`. Do not copy the real
  instructions into the stub — see `INSTALL.md` step 3 for what an
  installing agent does with a `remote` item.

## Adding a hook

A hook is a shell script Claude Code runs on a tool-call lifecycle event
(`SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`, ...). Unlike the
other types, placing the file at its target directory is **not** enough
for it to run — it must also be registered in a `settings.json`'s
top-level `hooks` object. Record that registration on the item itself so
an installing agent can reproduce it:

- `event` — one of the enum values in `schema/registry.schema.json`.
- `matcher` — the tool-name regex it's scoped to (e.g. `"Bash"`,
  `"Edit|Write|MultiEdit"`), or `null` for an event that isn't
  tool-scoped (`SessionStart`, `Stop`).
- `timeout_seconds` — whatever it was registered with at the source.

Make sure the file keeps its executable bit (`chmod +x` before `git add`
if it loses it) — git stores the mode, so this only needs doing once.
Self-gate the script on the stack it needs (e.g. exit 0 immediately if a
marker file like `pom.xml` is missing) if you want it safe to install
globally rather than per-project — say so in the item's `note` if you
didn't verify that.

## Adding a Claude Code plugin reference

A plugin (a marketplace bundle of many skills/commands, installed via
`/plugin`) is not vendored like a skill — add it to `registry.json`'s
top-level `plugins` array instead (`id`, `plugin_ref`, `version`,
`pinned_commit`, `marketplace.{name,url}`), pulled straight from
`~/.claude/plugins/installed_plugins.json` and `known_marketplaces.json`.
No hash, no `source.type` — there's no local content to drift.

## Rules for every item

- **Third-person, trigger-focused `description`** in a skill's
  frontmatter — state exactly when an agent should reach for it.
- **Progressive disclosure** — keep `SKILL.md` short; put long references,
  heuristics or examples in a `references/` subdirectory.
- **No secrets** — no API keys, tokens, internal URLs, or credentials in
  any file. This applies even in a private repo: don't build the habit of
  relying on visibility to hide a mistake.
- **State `portable` and `harness` honestly.** If you haven't verified an
  item on Codex or Antigravity, don't list it — `false`/omitted is the
  safe default; a wrong "yes" means an installing agent breaks silently
  on a harness you never tested.
