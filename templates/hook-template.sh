#!/usr/bin/env bash
# <harness>-hook | <Event>: one-line description of what this blocks or reports.
# Self-gate on the stack/marker this hook needs (e.g. a pom.xml or package.json)
# so it's safe to install globally instead of only per-project.
set -u

# Claude Code pipes a JSON payload on stdin; read only the fields you need.
INPUT="$(cat)"
if command -v jq >/dev/null 2>&1; then
  FILE="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty')"
else
  FILE="$(printf '%s' "$INPUT" | grep -oE '"file_path"[[:space:]]*:[[:space:]]*"[^"]+"' | head -1 | sed -E 's/.*"([^"]+)"$/\1/')"
fi

# ... your check here ...

# exit 0  = let the turn/tool-call proceed normally.
# exit 2  = block; stderr is sent back to the agent as the reason.
exit 0
