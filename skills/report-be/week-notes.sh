#!/usr/bin/env bash
# Usage: week-notes.sh --from A --to B [--repos p1,p2]   (task da lam trong khoang ngay)
#        week-notes.sh --keys "<key|url> <key|url> ..."  (task cho tuan sau, nguoi dung dan vao)
# In moi task kem title/status/description de viet weekly report.
set -uo pipefail
D="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

note() { # $1 = key, $2 = progress label (co the rong)
  echo "=== $1 ${2:-}"
  bash "$D/read-task.sh" "$1" 2>&1 | jq -r '"name: \(.name)\nstatus: \(.status)\nprogress: \(.progress)\ndescription: \((.description // "")[0:400])"' 2>/dev/null \
    || echo "(khong doc duoc ticket)"
}

if [ "${1:-}" = "--keys" ]; then
  for k in $2; do
    key="$(printf '%s' "$k" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+' | head -1)"
    [ -n "$key" ] && note "$key"
  done
  exit 0
fi

out="$(bash "$D/daily-report.sh" report "$@")" || { printf '%s\n' "$out"; exit $?; }
printf '%s\n' "$out" | grep -E '^(JWT_EXPIRED|ERROR|WARN)' || true
printf '%s\n' "$out" | grep -oE '[A-Z][A-Z0-9]+-[0-9]+ \([0-9]+%\)' | sort -u | while read -r key pct; do
  note "$key" "$pct"
done
