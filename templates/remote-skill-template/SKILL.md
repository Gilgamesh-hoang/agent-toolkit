---
name: your-remote-skill-name
description: >-
  STUB ONLY — do not fill this in as if the skill lived here. Copy the real
  description from the upstream SKILL.md so this stub still triggers
  correctly, then see source.json for where to fetch the real content.
metadata:
  author: "<upstream author, from their repo>"
  version: "<upstream version at the ref you pinned>"
  domain: "product-strategy | design-prototyping | quality-engineering | cognitive-learning | tooling-automation"
  license: "<upstream license>"
---

# <Skill name> (remote — fetched from upstream, not vendored here)

This directory is a pointer, not the real skill. Read `source.json` next to
this file: `origin_url` + `origin_ref` say where to fetch the actual
`SKILL.md` and any `references/`/`scripts/` from. Install flow:

1. Clone/fetch `origin_url` at `origin_ref` (shallow clone or sparse
   checkout of the skill's subpath if the upstream repo holds more than
   one skill).
2. Install the fetched content, not this stub.
3. Record the installed version/hash against `origin_ref` in the consuming
   project's `.skills-lock.json` — not against this stub's own hash.

Do not vendor the upstream content into this repo unless you deliberately
switch `source.type` to `"vendored"` and accept that it will now drift from
upstream until someone re-syncs it by hand.
