#!/usr/bin/env bash
# Fetch an Xperc task (detail + comments) by key or URL, using the cached Xperc token
# (see "Token files" below). Auto-refreshes the access token on 401/403. Never asks for a password.
# Usage: fetch.sh XCOR-26986 | fetch.sh https://xperc.xcorp.app/task-mgmt/tasks/XCOR-26986
#        fetch.sh --media <attachment url> [seconds between frames]
#          downloads one attachment (S3 links are private, so it goes through the API);
#          for a video it also extracts JPEG frames. Prints the local paths.
set -euo pipefail

# Token files: shared with daily-task-report when that skill is set up, else kept next to this script.
D="$HOME/.claude/skills/daily-task-report"
[ -s "$D/.xperc-token" ] || D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BASE="https://api2.xperc.com"
TOKEN="$(cat "$D/.xperc-token" 2>/dev/null || true)"
[ -n "$TOKEN" ] || { echo "NO_TOKEN: chạy bash \"$D/xperc-refresh-token.sh\"" >&2; exit 3; }

secret() {
  local p; p="$(printf '%s' "$TOKEN" | cut -d. -f2 | tr '_-' '/+')"
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done
  printf '%s' "$p" | base64 -d | jq -r '.companySecret'
}

call() { # $1 = path, writes body to $2, prints HTTP status
  curl -s -o "$2" -w '%{http_code}' "$BASE$1" \
    -H "authorization: Bearer $TOKEN" -H "company-secret: $(secret)" \
    -H 'origin: https://xperc.xcorp.app' -H 'accept: application/json'
}

get() { # $1 = path, $2 = output file; refreshes the token once on 401/403, exits on non-200
  local http new
  http="$(call "$1" "$2")"
  if [ "$http" = 401 ] || [ "$http" = 403 ]; then
    new="$(curl -s -X POST "$BASE/auth/users/refresh-token" -H 'Content-Type: application/json' \
      -d "{\"refreshToken\":\"$(cat "$D/.xperc-refresh-token" 2>/dev/null)\"}" | jq -r '.accessToken // empty')"
    [ -n "$new" ] || { echo "REFRESH_EXPIRED: chạy bash \"$D/xperc-refresh-token.sh\"" >&2; exit 4; }
    ( umask 077; printf '%s' "$new" > "$D/.xperc-token" )
    TOKEN="$new"
    http="$(call "$1" "$2")"
  fi
  [ "$http" = 200 ] || { echo "HTTP $http: $(head -c 300 "$2")" >&2; exit 5; }
}

if [ "${1:-}" = --media ]; then
  URL="${2:?usage: fetch.sh --media <attachment url> [seconds between frames]}"
  OUT="$(mktemp -d /tmp/read-ticket.XXXXXX)"
  F="$OUT/$(basename "${URL%%\?*}")"
  get "/tasks/download-attachment?url=$(jq -rn --arg u "$URL" '$u|@uri')" "$F"
  echo "file: $F"
  if printf '%s' "$F" | grep -qiE '\.(mp4|mov|webm|mkv|avi|m4v)$'; then
    DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$F")"
    # ponytail: default interval keeps a video at <= ~60 frames; pass $3 to sample denser
    EVERY="${3:-$(awk -v d="$DUR" 'BEGIN { print int(d / 60) + 1 }')}"
    ffmpeg -v error -i "$F" -vf "fps=1/$EVERY,scale='min(1280,iw)':-2" -q:v 4 "$OUT/frame_%03d.jpg"
    echo "duration: ${DUR}s, one frame every ${EVERY}s (frame_N is at about (N-1)*${EVERY}s)"
    ls "$OUT"/frame_*.jpg
  fi
  exit 0
fi

KEY="$(printf '%s' "${1:?usage: fetch.sh <KEY|URL>}" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+' | head -1)"
[ -n "$KEY" ] || { echo "Không tìm thấy task key trong: $1" >&2; exit 2; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

get "/tasks/key/$KEY" "$TMP/task.json"

ID="$(jq -r '.id' "$TMP/task.json")"
call "/tasks/$ID/comments/?size=100&sort=createdAt,asc" "$TMP/comments.json" >/dev/null || true

jq -n --slurpfile t "$TMP/task.json" --slurpfile c "$TMP/comments.json" '
  def who: if . == null then null else (.fullName // .name // .userName // .email) end;
  # HTML -> plain text; keeps image/video URLs and list bullets, drops inline styles
  def text: if . == null then null else
    gsub("<img[^>]*src=\"(?<s>[^\"]*)\"[^>]*>"; "[img: \(.s)]")
    | gsub("<(video|source)[^>]*src=\"(?<s>[^\"]*)\"[^>]*>"; "[video: \(.s)]")
    | gsub("<li[^>]*>"; "\n- ") | gsub("<(br|/p|/div|/h[1-6]|/tr|/ul|/ol)[^>]*>"; "\n")
    | gsub("<[^>]+>"; "") | gsub("&nbsp;"; " ") | gsub("&lt;"; "<") | gsub("&gt;"; ">")
    | gsub("&quot;"; "\"") | gsub("&#39;"; [39] | implode) | gsub("&amp;"; "&") | gsub("\n[ \t]*\n+"; "\n") end;
  $t[0] as $t | {
    key: $t.key, name: $t.name,
    type: $t.type.name, status: $t.status.name, priority: $t.priority.name,
    project: $t.project.name, sprint: $t.sprint.name, epic: $t.epic.name,
    assignee: ($t.assignee | who), reporter: ($t.reporter | who),
    storyPoint: $t.storyPoint, progress: $t.progress,
    startDate: $t.startDate, dueDate: $t.dueDate, createdAt: $t.createdAt,
    parent: ($t.parentTask | if . then "\(.key) \(.name)" else null end),
    childTasks: [($t.childTasks // [])[] | "\(.key) \(.name)"],
    linkedTasks: [($t.linkedTasks // [])[] | "\(.type.name // "link"): \(.linkedTask.key) \(.linkedTask.name)"],
    labels: [($t.labels // [])[] | .name],
    attachments: [($t.attachments // [])[] | {name: (.fileName // .name), from: .type, url}],
    description: ($t.description | text),
    comments: [(($c[0].content // []))[] | {by: (.user | who), at: .createdAt, comment: (.comment | text)}]
  }'
