# Contributing

## Adding a new item

1. Pick the type: `skill` (`skills/<id>/SKILL.md`), `rule`
   (`rules/<id>.md`), `agent` (`agents/<id>.md`) or `workflow`
   (`workflows/<id>.js`). Copy the matching file from `templates/`.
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
5. Add it to the table in `README.md` if it's worth someone browsing to.
6. Run `./install.sh status` — every item should say `OK`.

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
- **`remote`** — you found a skill you like but don't want to duplicate.
  Use `templates/remote-skill-template/` to create a *stub*: its
  `SKILL.md` should have the real trigger `description` (copied from
  upstream, so it still fires correctly) but the body just points at
  `source.json`'s `origin_url`/`origin_ref`. Do not copy the real
  instructions into the stub — see `INSTALL.md` step 3 for what an
  installing agent does with a `remote` item.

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
