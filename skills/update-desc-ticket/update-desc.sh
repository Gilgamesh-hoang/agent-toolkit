#!/usr/bin/env bash
# Replace the description of an Xperc task, using the cached Xperc token (shared with the
# read-ticket skill). Refreshes the access token itself on 401/403.
# Usage: update-desc.sh <task id> <description-file | ->
# Env:   DRY_RUN=1 prints the request body and sends nothing.
set -euo pipefail

D="$HOME/.claude/skills/read-ticket"
BASE="https://api2.xperc.com"

ID="${1:?usage: update-desc.sh <task id> <description-file|->}"
SRC="${2:?usage: update-desc.sh <task id> <description-file|->}"
case "$ID" in ''|*[!0-9]*) echo "task id must be the numeric id (for example 783062), not the key" >&2; exit 2;; esac
if [ "$SRC" = - ]; then DESC="$(cat)"; else DESC="$(cat "$SRC")"; fi
[ -n "$DESC" ] || { echo "description must not be empty" >&2; exit 2; }

BODY="$(jq -n --arg v "$DESC" '{type: "description", value: $v}')"
if [ "${DRY_RUN:-}" = 1 ]; then printf '%s\n' "$BODY"; exit 0; fi

TOKEN="$(cat "$D/.xperc-token" 2>/dev/null || true)"
[ -n "$TOKEN" ] || { echo "NO_TOKEN: run bash \"$D/xperc-refresh-token.sh\"" >&2; exit 3; }

claim() {
  local p; p="$(printf '%s' "$TOKEN" | cut -d. -f2 | tr '_-' '/+')"
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done
  printf '%s' "$p" | base64 -d | jq -r "$1"
}

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

send() {
  curl -s -o "$TMP/res" -w '%{http_code}' -X PATCH "$BASE/tasks/$ID" \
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
[ "$http" = 200 ] || { echo "HTTP $http: $(head -c 300 "$TMP/res")" >&2; exit 5; }

jq '{id, name, descriptionLength: (.description | length)}' "$TMP/res"
