#!/usr/bin/env bash
# Fetch a Syrix chat issue (report-problem) by id or syrix.ai link, using the cached Xperc token
# kept next to this script. Auto-refreshes the access token on 401/403. Never asks for a password.
# Usage: fetch.sh 6afc39ffbee67c36b96e0eb8 | fetch.sh 'https://syrix.ai/issues?issue=6afc39ffbee67c36b96e0eb8'
#        fetch.sh --media <id|url> [seconds between frames]
#          downloads every attachment of the issue; for a video it also extracts JPEG frames.
set -euo pipefail

D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GW="${SYRIX_GW:-https://gw.xperc.com/chat}"
REFRESH_URL="https://api2.xperc.com/auth/users/refresh-token"
TOKEN="$(cat "$D/.xperc-token" 2>/dev/null || true)"
[ -n "$TOKEN" ] || { echo "NO_TOKEN: chạy bash \"$D/xperc-refresh-token.sh\"" >&2; exit 3; }

call() { # $1 = path, writes body to $2, prints HTTP status
  curl -s -o "$2" -w '%{http_code}' "$GW$1" \
    -H "authorization: Bearer $TOKEN" -H 'origin: https://syrix.ai' -H 'accept: application/json'
}

get() { # $1 = path, $2 = output file; refreshes the token once on 401/403, exits on non-200
  local http new
  http="$(call "$1" "$2")"
  if [ "$http" = 401 ] || [ "$http" = 403 ]; then
    new="$(curl -s -X POST "$REFRESH_URL" -H 'Content-Type: application/json' \
      -d "{\"refreshToken\":\"$(cat "$D/.xperc-refresh-token" 2>/dev/null)\"}" | jq -r '.accessToken // empty')"
    [ -n "$new" ] || { echo "REFRESH_EXPIRED: chạy bash \"$D/xperc-refresh-token.sh\"" >&2; exit 4; }
    ( umask 077; printf '%s' "$new" > "$D/.xperc-token" )
    TOKEN="$new"
    http="$(call "$1" "$2")"
  fi
  [ "$http" = 200 ] || { echo "HTTP $http: $(head -c 300 "$2")" >&2; exit 5; }
}

# The `issue=` param wins: a pasted report URL (`…/workspace/<id>/chat?id=<id>`) carries other 24-hex ids.
issue_id() {
  local a="$1"
  case "$a" in *issue=*) a="${a##*issue=}"; a="${a%%&*}" ;; esac
  printf '%s' "$a" | grep -oE '[0-9a-f]{24}' | head -1 || true
}

MEDIA=0
if [ "${1:-}" = --media ]; then MEDIA=1; shift; fi
ID="$(issue_id "${1:?usage: fetch.sh [--media] <id|url> [seconds between frames]}")"
[ -n "$ID" ] || { echo "Không tìm thấy issue id trong: $1" >&2; exit 2; }

if [ "$MEDIA" = 1 ]; then
  OUT="$(mktemp -d /tmp/read-issue.XXXXXX)"
  # Presigned attachment URLs only come back fresh from the detail call, so fetch it here.
  get "/report-problem/$ID" "$OUT/issue.json"
  i=0
  while IFS=$'\t' read -r name url; do
    [ -n "$url" ] || continue
    i=$((i + 1))
    F="$OUT/${i}_$(basename "$name")"
    curl -sS -f -o "$F" "$url" || { echo "Không tải được attachment $i: $name" >&2; continue; }
    echo "file: $F"
    if printf '%s' "$F" | grep -qiE '\.(png|jpe?g|heic|gif|webp)$'; then
      # Phone screenshots are huge; a <=1400px copy keeps Read cheap.
      if command -v sips >/dev/null && sips -s format jpeg -Z 1400 "$F" --out "$F.preview.jpg" >/dev/null 2>&1; then
        echo "preview: $F.preview.jpg"
      fi
    elif printf '%s' "$F" | grep -qiE '\.(mp4|mov|webm|mkv|avi|m4v)$'; then
      command -v ffmpeg >/dev/null || { echo "ffmpeg chưa cài (brew install ffmpeg) — không tách được frame" >&2; continue; }
      DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$F")"
      # ponytail: default interval keeps a video at <= ~60 frames; pass $2 to sample denser
      EVERY="${2:-$(awk -v d="$DUR" 'BEGIN { print int(d / 60) + 1 }')}"
      ffmpeg -v error -i "$F" -vf "fps=1/$EVERY,scale='min(1280,iw)':-2" -q:v 4 "$OUT/${i}_frame_%03d.jpg"
      echo "duration: ${DUR}s, one frame every ${EVERY}s (${i}_frame_N is at about (N-1)*${EVERY}s)"
      ls "$OUT"/${i}_frame_*.jpg
    fi
  done < <(jq -r '.attachments[]? | [(.name // .fileName), .url] | @tsv' "$OUT/issue.json")
  [ "$i" -gt 0 ] || echo "Issue không có attachment."
  exit 0
fi

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

get "/report-problem/$ID" "$TMP/issue.json"
[ "$(call "/report-problem/$ID/history" "$TMP/history.json")" = 200 ] || echo '[]' > "$TMP/history.json"

jq -n --slurpfile i "$TMP/issue.json" --slurpfile h "$TMP/history.json" '
  def who: if . == null then null else (.fullName // .displayName // .email) end;
  def history: if type == "array" then . else (.content // []) end;
  $i[0] as $i | {
    id: $i.id, status: $i.status, priority: $i.priority, tags: $i.tags, archived: $i.archived,
    workspace: $i.workspaceName, reportedFrom: $i.url,
    reporter: ($i.reporter | who), assignee: ($i.assignee | who), modifiedBy: ($i.modifiedBy | who),
    createdAt: $i.createdAt, editedAt: (if $i.edited then $i.editedAt else null end),
    appVersion: $i.appVersion, userAgent: $i.userAgent,
    description: $i.description,
    attachments: [($i.attachments // [])[] | {name: (.name // .fileName), type: .contentType, size}],
    history: [($h[0] | history)[] | ({at: .createdAt, type, by: (.actor | who), from, to} | with_entries(select(.value != null)))]
  }'
