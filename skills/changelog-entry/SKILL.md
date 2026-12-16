---
name: changelog-entry
description: >-
  Use when the user asks to add a changelog entry, write release notes, or
  says "cập nhật CHANGELOG", "ghi lại thay đổi", "bump version note". Writes
  one Keep-a-Changelog-style entry under the right heading without rewriting
  unrelated history.
metadata:
  author: "agent-toolkit"
  version: "1.0.0"
  domain: "tooling-automation"
  license: "MIT"
---

# Changelog Entry

1. Read the existing `CHANGELOG.md` (ask where it lives if none is found).
2. Find or create the `## [Unreleased]` section at the top.
3. Add one bullet under the matching category (`Added`, `Changed`, `Fixed`,
   `Removed`) — imperative mood, one line, no invented scope.
4. Never touch entries under an already-released version heading.
5. If the user names a version/date to cut a release, rename `[Unreleased]`
   to `## [x.y.z] - YYYY-MM-DD` and start a fresh empty `[Unreleased]` above it.
