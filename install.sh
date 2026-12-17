#!/usr/bin/env bash
# agent-toolkit installer/linker for macOS & Linux.
#
#   ./install.sh link [claude-code|codex] [--apply]   # symlink items for one machine (dry run by default)
#   ./install.sh status                                # check registry.json's stored hashes against real content
#   ./install.sh doctor <path/to/.skills-lock.json>     # check a vendored (copied) install for drift
#
# Symlinking is the default and recommended path on your own machine: a
# symlinked item can never drift, because there is only ever one copy.
# Vendoring (copying into a project that must be self-contained, e.g. for a
# teammate without this repo) is NOT automated here — copy by hand, then
# write a .skills-lock.json entry (see schema/lock.schema.json and
# INSTALL.md step 5) so `doctor` can watch it for drift later.
#
# A linked "hook" item only places the script file — it does NOT register it
# in any settings.json. Read registry.json's event/matcher/timeout_seconds
# fields for that item and merge the hooks block yourself (see INSTALL.md §3d).
#
# See INSTALL.md for the full step-by-step flow an agent should follow when
# given only this repo's URL.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REGISTRY="$REPO_ROOT/registry.json"

sha256_of() {
  if [[ "$1" == "-" ]]; then
    if command -v shasum >/dev/null 2>&1; then shasum -a 256 | awk '{print $1}'
    else sha256sum | awk '{print $1}'
    fi
  else
    if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1" | awk '{print $1}'
    else sha256sum "$1" | awk '{print $1}'
    fi
  fi
}

# Hash of a directory: sha256 of the sorted concatenation of each file's own
# sha256. Must match whatever produced the "hash" field in registry.json —
# see the recipe in CONTRIBUTING.md if you need to recompute one.
sha256_of_dir() {
  local dir="$1"
  ( cd "$dir" && find . -type f ! -name '.DS_Store' | sort | while IFS= read -r rel; do sha256_of "$rel"; done ) | sha256_of -
}

list_items() {
  python3 - "$REGISTRY" <<'PY'
import json, sys
data = json.load(open(sys.argv[1]))
for it in data["items"]:
    print("\t".join([
        it["id"], it["type"], it["path"], it["version"], it["hash"],
        str(it.get("portable", True)), ",".join(it.get("harness", [])),
        ",".join(it.get("companions", [])),
    ]))
PY
}

# find_item <id>: prints the matching list_items line, or nothing. Plain
# loop instead of an associative array — bash 3.2 (macOS's default /bin/bash)
# has no associative arrays, and this list is small enough that it doesn't matter.
find_item() {
  local want="$1" line id
  for line in "${ITEMS[@]}"; do
    id="${line%%$'\t'*}"
    [[ "$id" == "$want" ]] && { echo "$line"; return 0; }
  done
  return 1
}

target_dir() {
  local type="$1" provider="$2"
  case "$provider:$type" in
    claude-code:skill) echo "$HOME/.claude/skills" ;;
    claude-code:rule) echo "$HOME/.claude/rules" ;;
    claude-code:agent) echo "$HOME/.claude/agents" ;;
    claude-code:workflow) echo "$HOME/.claude/workflows" ;;
    claude-code:hook) echo "$HOME/.claude/hooks" ;;
    codex:skill) echo "$HOME/.codex/skills" ;;
    *) echo "" ;;
  esac
}

# link_one <tab-separated list_items line> <provider> <apply>
link_one() {
  local line="$1" provider="$2" apply="$3"
  local id type path version hash portable harness companions
  IFS=$'\t' read -r id type path version hash portable harness companions <<<"$line"
  if [[ -n "$harness" ]] && [[ ",$harness," != *",$provider,"* ]]; then
    echo "SKIP    $id (not listed for $provider: $harness)"
    return
  fi
  local dir; dir="$(target_dir "$type" "$provider")"
  if [[ -z "$dir" ]]; then
    echo "SKIP    $id (no known target dir for $provider/$type)"
    return
  fi
  local src="$REPO_ROOT/$path"
  local name; [[ "$type" == "skill" ]] && name="$id" || name="$(basename "$path")"
  local link="$dir/$name"
  if [[ -L "$link" ]] && [[ "$(readlink "$link")" == "$src" ]]; then
    echo "OK      $id -> $link"
  elif [[ -e "$link" ]]; then
    echo "EXISTS  $id -> $link (not our symlink, left untouched)"
  else
    echo "LINK    $id -> $link"
    if [[ "$apply" == 1 ]]; then
      mkdir -p "$dir"
      ln -s "$src" "$link"
    fi
  fi
  if [[ -n "$companions" ]]; then
    local companion_id companion_line
    IFS=',' read -ra _companion_ids <<<"$companions"
    for companion_id in "${_companion_ids[@]}"; do
      if companion_line="$(find_item "$companion_id")"; then
        link_one "$companion_line" "$provider" "$apply"
      else
        echo "WARN    $id names companion '$companion_id' which is not in registry.json"
      fi
    done
  fi
}

do_link() {
  local provider="$1" apply="$2"
  ITEMS=()
  while IFS= read -r line; do ITEMS+=("$line"); done < <(list_items)
  local line
  for line in "${ITEMS[@]}"; do
    link_one "$line" "$provider" "$apply"
  done
}

do_status() {
  while IFS=$'\t' read -r id type path version hash portable harness companions; do
    local src="$REPO_ROOT/$path" actual
    if [[ -d "$src" ]]; then actual="sha256:$(sha256_of_dir "$src")"; else actual="sha256:$(sha256_of "$src")"; fi
    if [[ "$actual" == "$hash" ]]; then
      echo "OK      $id ($version)"
    else
      echo "DRIFT   $id: registry.json has $hash but content hashes to $actual — bump version and update registry.json"
    fi
  done < <(list_items)
}

do_doctor() {
  local lockfile="$1"
  python3 - "$REGISTRY" "$lockfile" <<'PY'
import json, sys
reg = {i["id"]: i for i in json.load(open(sys.argv[1]))["items"]}
lock = json.load(open(sys.argv[2]))
for id_, entry in lock.items():
    cur = reg.get(id_)
    if not cur:
        print(f"ORPHAN   {id_}: no longer in registry.json")
        continue
    if entry.get("hash") == cur["hash"]:
        print(f"OK       {id_} ({entry.get('version')})")
    else:
        print(f"OUTDATED {id_}: locked {entry.get('version')}/{entry.get('hash')} -> latest {cur['version']}/{cur['hash']}")
for id_ in reg:
    if id_ not in lock:
        print(f"MISSING  {id_}: in registry.json but not recorded as installed here")
PY
}

case "${1:-}" in
  link)
    provider="${2:-claude-code}"
    apply=0
    [[ "${3:-}" == "--apply" ]] && apply=1
    [[ "$apply" == 0 ]] && echo "DRY RUN — pass --apply to create symlinks"
    do_link "$provider" "$apply"
    ;;
  status)
    do_status
    ;;
  doctor)
    [[ -n "${2:-}" ]] || { echo "usage: $0 doctor <path-to-.skills-lock.json>" >&2; exit 1; }
    do_doctor "$2"
    ;;
  *)
    echo "usage: $0 {link [claude-code|codex] [--apply] | status | doctor <lockfile>}" >&2
    exit 1
    ;;
esac
