#!/usr/bin/env bash
# Create an Xperc task from a name + an HTML description, using the cached Xperc token
# (shared with the read-ticket skill). Refreshes the access token itself on 401/403.
# Usage: create.sh "<name>" <description-file | -> [--set key=json ...]
# Env:   DRY_RUN=1 prints the request body and sends nothing.
set -euo pipefail

D="$HOME/.claude/skills/read-ticket"
BASE="https://api2.xperc.com"
SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

NAME="${1:?usage: create.sh \"<name>\" <description-file|-> [--set key=json ...]}"
SRC="${2:?usage: create.sh \"<name>\" <description-file|-> [--set key=json ...]}"
shift 2
if [ "$SRC" = - ]; then DESC="$(cat)"; else DESC="$(cat "$SRC")"; fi
[ -n "$NAME" ] && [ -n "$DESC" ] || { echo "name and description must not be empty" >&2; exit 2; }

TOKEN="$(cat "$D/.xperc-token" 2>/dev/null || true)"
[ -n "$TOKEN" ] || { echo "NO_TOKEN: run bash \"$D/xperc-refresh-token.sh\"" >&2; exit 3; }

claim() { # $1 = jq filter over the JWT payload
  local p; p="$(printf '%s' "$TOKEN" | cut -d. -f2 | tr '_-' '/+')"
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done
  printf '%s' "$p" | base64 -d | jq -r "$1"
}

ME="$(claim .id)"
BODY="$(jq -n --arg n "$NAME" --arg d "$DESC" --argjson me "$ME" --slurpfile def "$SELF/defaults.json" \
  '$def[0] + {name: $n, description: $d, reporterId: $me, assigneeId: $me}')"

while [ $# -gt 0 ]; do
  [ "$1" = --set ] && [ -n "${2:-}" ] || { echo "unexpected argument: $1 (use --set key=json)" >&2; exit 2; }
  k="${2%%=*}"; v="${2#*=}"
  BODY="$(jq --arg k "$k" --arg v "$v" '.[$k] = (try ($v | fromjson) catch $v)' <<<"$BODY")"
  shift 2
done

if [ "${DRY_RUN:-}" = 1 ]; then printf '%s\n' "$BODY"; exit 0; fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

send() {
  curl -s -o "$TMP/res" -w '%{http_code}' -X POST "$BASE/tasks/" \
    -H "authorization: Bearer $TOKEN" -H "company-secret: $(claim .companySecret)" \
    -H 'content-type: application/json' -H 'accept: application/json' \
    -H 'origin: https://xperc.xcorp.app' --data-binary "$BODY"
}

http="$(send)"
if [ "$http" = 401 ] || [ "$http" = 403 ]; then
  new="$(curl -s -X POST "$BASE/auth/users/refresh-token" -H 'Content-Type: application/json' \
    -d "{\"refreshToken\":\"$(cat "$D/.xperc-refresh-token" 2>/dev/null)\"}" | jq -r '.accessToken // empty')"
  [ -n "$new" ] || { echo "REFRESH_EXPIRED: run bash \"$D/xperc-refresh-token.sh\"" >&2; exit 4; }
  ( umask 077; printf '%s' "$new" > "$D/.xperc-token" )
  TOKEN="$new"
  http="$(send)"
fi
[ "$http" = 200 ] || [ "$http" = 201 ] || { echo "HTTP $http: $(head -c 300 "$TMP/res")" >&2; exit 5; }

jq '{id, key: (.key // null), name}' "$TMP/res"
