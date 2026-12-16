#!/usr/bin/env bash
# =====================================================================
# daily-report.sh — Engine tao Daily/Weekly Report (skill "report-be")
#
# Nguon du lieu:
#   1) api2.xperc.com  -> danh sach task da lam + progress (theo tung ngay)
#   2) GitLab REST API -> danh sach MR do minh tao trong khoang ngay
#                         (ho tro nhieu repo, moi repo co the co token rieng)
#
# CHI in report ra stdout — KHONG gui di dau ca (khong Slack/email).
#
# Cach dung:
#   bash daily-report.sh report [--date YYYY-MM-DD | --from A --to B] [--repos <p1,p2>]
#   bash daily-report.sh scan   [--date YYYY-MM-DD | --from A --to B] [--repos <p1,p2>]
#                                # dem so MR (co tag ticket) tung repo: "path|N" / "path|ERR:<http>"
#   bash daily-report.sh repos              # liet ke repo trong config
#   bash daily-report.sh last               # in lua chon repo cua lan report truoc (LAST_REPOS)
#   bash daily-report.sh set-jwt <jwt>      # thay JWT api2.xperc.com (in han su dung JWT moi)
#   bash daily-report.sh set-token <glpat>  # thay GitLab token mac dinh
#
# Report mode:
#   - 1 ngay  (--date, mac dinh hom nay): "[Daily Report]"  + "Hôm nay/Ngày mai"
#   - khoang  (--from/--to)             : "[Weekly Report]" + "Tuần này/Tuần sau"
#
# Config: $HOME/.claude/report-be/config (override bang env REPORT_BE_CONFIG)
# Exit codes: 0 ok | 2 config/arg | 3 JWT het han (401/403) | 9 khac
# =====================================================================

set -uo pipefail
export PYTHONIOENCODING=utf-8

CONFIG_FILE="${REPORT_BE_CONFIG:-$HOME/.claude/report-be/config}"

die() { echo "ERROR: $1" >&2; exit "${2:-9}"; }

# ---- Python >=3 (bat buoc de parse JSON + render report) ------------
PY=""
for c in python3 python; do
  if command -v "$c" >/dev/null 2>&1 && "$c" -c 'import sys;sys.exit(0 if sys.version_info[0]>=3 else 1)' >/dev/null 2>&1; then
    PY="$c"; break
  fi
done

urlencode() { printf '%s' "$1" | "$PY" -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.stdin.read().strip(),safe=""))'; }

# Decode exp (epoch) tu JWT truyen qua stdin; in rong neu khong decode duoc
jwt_exp_ts() {
  printf '%s' "$1" | "$PY" -c '
import sys, json, base64
try:
    part = sys.stdin.read().strip().split(".")[1]
    part += "=" * (-len(part) % 4)
    print(int(json.loads(base64.urlsafe_b64decode(part)).get("exp", 0)))
except Exception:
    print("")'
}

# ---- Load config ----------------------------------------------------
[ -f "$CONFIG_FILE" ] || die "Khong tim thay config: $CONFIG_FILE (chay install.sh cua skill report-be truoc)" 2

XPERC_JWT=""; XPERC_USER_ID=""
XPERC_TASK_URL_PREFIX="https://xperc.xcorp.app/en/task-mgmt/tasks/"
GITLAB_HOST="https://gitlab.com"; GITLAB_AUTHOR_ID=""; GITLAB_TOKEN=""
LAST_REPOS=""
REPO_PATHS=(); REPO_TOKENS=()
while IFS= read -r line || [ -n "$line" ]; do
  line="${line%$'\r'}"   # chiu duoc file CRLF
  case "$line" in
    ''|\#*) continue ;;
    XPERC_JWT=*)             XPERC_JWT="${line#XPERC_JWT=}" ;;
    XPERC_USER_ID=*)         XPERC_USER_ID="${line#XPERC_USER_ID=}" ;;
    XPERC_TASK_URL_PREFIX=*) XPERC_TASK_URL_PREFIX="${line#XPERC_TASK_URL_PREFIX=}" ;;
    GITLAB_HOST=*)           GITLAB_HOST="${line#GITLAB_HOST=}" ;;
    GITLAB_AUTHOR_ID=*)      GITLAB_AUTHOR_ID="${line#GITLAB_AUTHOR_ID=}" ;;
    GITLAB_TOKEN=*)          GITLAB_TOKEN="${line#GITLAB_TOKEN=}" ;;
    LAST_REPOS=*)            LAST_REPOS="${line#LAST_REPOS=}" ;;
    GITLAB_REPO=*)
      # Cu phap: GITLAB_REPO=<group/project>[|<token rieng>]
      entry="${line#GITLAB_REPO=}"
      rp="${entry%%|*}"; rt=""
      [ "$entry" != "$rp" ] && rt="${entry#*|}"
      [ -n "$rp" ] && { REPO_PATHS+=("$rp"); REPO_TOKENS+=("$rt"); } ;;
  esac
done < "$CONFIG_FILE"

# ---- set-jwt / set-token (thay secret trong config) -----------------
replace_kv() { # $1=key $2=value -> ghi de trong CONFIG_FILE
  local key="$1" val="$2" tmp found=0
  tmp="$(mktemp)"
  while IFS= read -r l || [ -n "$l" ]; do
    case "$l" in
      "$key="*) echo "$key=$val"; found=1 ;;
      *) echo "$l" ;;
    esac
  done < "$CONFIG_FILE" > "$tmp"
  [ "$found" = 1 ] || echo "$key=$val" >> "$tmp"
  cat "$tmp" > "$CONFIG_FILE"; rm -f "$tmp"
  chmod 600 "$CONFIG_FILE" 2>/dev/null || true
}

CMD="${1:-}"; shift || true
case "$CMD" in
  set-jwt)
    [ -n "${1:-}" ] || die "Thieu JWT moi" 2
    replace_kv "XPERC_JWT" "$1"
    echo "Da cap nhat XPERC_JWT."
    if [ -n "$PY" ]; then
      exp_ts="$(jwt_exp_ts "$1")"
      if [ -n "$exp_ts" ] && [ "$exp_ts" -gt 0 ] 2>/dev/null; then
        echo "JWT moi het han: $(date -d "@$exp_ts" '+%Y-%m-%d %H:%M') ($(( (exp_ts - $(date +%s)) / 86400 )) ngay nua)"
      fi
    fi
    exit 0 ;;
  set-token)
    [ -n "${1:-}" ] || die "Thieu token moi" 2
    replace_kv "GITLAB_TOKEN" "$1"
    echo "Da cap nhat GITLAB_TOKEN (mac dinh)."
    echo "Token rieng cua tung repo: sua truc tiep dong GITLAB_REPO=<path>|<token> trong $CONFIG_FILE"
    exit 0 ;;
  repos)
    [ ${#REPO_PATHS[@]} -gt 0 ] || die "Chua co GITLAB_REPO nao trong config" 2
    printf '%s\n' "${REPO_PATHS[@]}"; exit 0 ;;
  last)
    printf '%s\n' "$LAST_REPOS"; exit 0 ;;
  report|scan) : ;;
  *) die "Lenh khong hop le: '${CMD:-<trong>}' (report|scan|repos|last|set-jwt|set-token)" 2 ;;
esac

# ======================= REPORT / SCAN ===============================
# ---- Parse args -----------------------------------------------------
DATE=""; FROM=""; TO=""; REPOS_FILTER=""
while [ $# -gt 0 ]; do
  case "$1" in
    --date)  DATE="${2:-}"; shift 2 ;;
    --from)  FROM="${2:-}"; shift 2 ;;
    --to)    TO="${2:-}"; shift 2 ;;
    --repos) REPOS_FILTER="${2:-}"; shift 2 ;;
    *) die "Tham so khong hop le: $1" 2 ;;
  esac
done

[ -n "$PY" ] || die "Can python 3 (python hoac python3) trong PATH" 2
[ -n "$GITLAB_AUTHOR_ID" ]  || die "GITLAB_AUTHOR_ID trong rong trong config" 2
[ ${#REPO_PATHS[@]} -gt 0 ] || die "Chua co GITLAB_REPO nao trong config" 2

# ---- Xac dinh khoang ngay: --date XOR --from/--to -------------------
if [ -n "$DATE" ] && { [ -n "$FROM" ] || [ -n "$TO" ]; }; then
  die "Dung --date HOAC --from/--to, khong dung ca hai" 2
fi
if [ -n "$FROM" ] || [ -n "$TO" ]; then
  [ -n "$FROM" ] || die "Co --to thi phai co --from" 2
  [ -n "$TO" ]   || TO="$(date +%F)"
else
  [ -n "$DATE" ] || DATE="$(date +%F)"
  FROM="$DATE"; TO="$DATE"
fi
for d in "$FROM" "$TO"; do
  [[ "$d" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || die "Ngay khong hop le: '$d' (can YYYY-MM-DD)" 2
  date -d "$d" +%F >/dev/null 2>&1 || die "Ngay khong ton tai: $d" 2
done
[[ "$FROM" > "$TO" ]] && die "--from ($FROM) phai <= --to ($TO)" 2
MODE="daily"; [ "$FROM" != "$TO" ] && MODE="range"

# Danh sach ngay trong khoang (toi da 31 ngay)
DAYS=(); d="$FROM"; i=0
while :; do
  DAYS+=("$d")
  [ "$d" = "$TO" ] && break
  d="$(date -d "$d + 1 day" +%F)"; i=$((i+1))
  [ "$i" -le 31 ] || die "Khoang ngay qua dai (>31 ngay)" 2
done

# Ranh gioi khoang theo gio LOCAL -> doi sang UTC cho GitLab
NEXT_AFTER_TO="$(date -d "$TO + 1 day" +%F)"
CREATED_AFTER="$(date -u -d "$FROM 00:00:00" +%Y-%m-%dT%H:%M:%SZ)"
CREATED_BEFORE="$(date -u -d "$NEXT_AFTER_TO 00:00:00" +%Y-%m-%dT%H:%M:%SZ)"

# ---- Chon repo: --repos <p1,p2> hoac mac dinh tat ca ----------------
SEL_PATHS=(); SEL_TOKENS=()
if [ -n "$REPOS_FILTER" ]; then
  IFS=',' read -r -a _want <<< "$REPOS_FILTER"
  for w in "${_want[@]}"; do
    w="$(printf '%s' "$w" | sed 's/^ *//;s/ *$//')"
    [ -n "$w" ] || continue
    found=0
    for i in "${!REPO_PATHS[@]}"; do
      if [ "${REPO_PATHS[$i]}" = "$w" ]; then
        SEL_PATHS+=("$w"); SEL_TOKENS+=("${REPO_TOKENS[$i]}"); found=1; break
      fi
    done
    [ "$found" = 1 ] || die "Repo '$w' khong co trong config (xem: bash $0 repos)" 2
  done
  [ ${#SEL_PATHS[@]} -gt 0 ] || die "--repos rong" 2
else
  SEL_PATHS=("${REPO_PATHS[@]}"); SEL_TOKENS=("${REPO_TOKENS[@]}")
fi

TMPD="$(mktemp -d)"; trap 'rm -rf "$TMPD"' EXIT

# ---- Fetch MR cua 1 repo (dung chung cho report + scan) -------------
LAST_HTTP=""
fetch_mr_json() { # $1=repo_path $2=token $3=outfile ; 0=ok, 1=loi (LAST_HTTP)
  local enc mrresp mcode
  enc="$(urlencode "$1")"
  mrresp="$(curl -s -w $'\n%{http_code}' -G \
    --header "PRIVATE-TOKEN: $2" \
    --data-urlencode "author_id=$GITLAB_AUTHOR_ID" \
    --data-urlencode "created_after=$CREATED_AFTER" \
    --data-urlencode "created_before=$CREATED_BEFORE" \
    --data-urlencode "per_page=100" \
    "$GITLAB_HOST/api/v4/projects/$enc/merge_requests")"
  mcode="$(printf '%s' "$mrresp" | tail -n1)"
  if [ "$mcode" = "200" ]; then
    printf '%s' "$mrresp" | sed '$d' > "$3"
    return 0
  fi
  LAST_HTTP="$mcode"
  return 1
}

# =========================== SCAN ====================================
# In "path|N" (N = so MR co tag ticket trong khoang) hoac "path|ERR:<http>"
if [ "$CMD" = "scan" ]; then
  for i in "${!SEL_PATHS[@]}"; do
    rp="${SEL_PATHS[$i]}"; rt="${SEL_TOKENS[$i]}"
    [ -n "$rt" ] || rt="$GITLAB_TOKEN"
    if [ -z "$rt" ]; then echo "$rp|ERR:NO_TOKEN"; continue; fi
    if fetch_mr_json "$rp" "$rt" "$TMPD/scan_$i.json"; then
      n="$("$PY" -c '
import sys, json, re
try:
    arr = json.load(open(sys.argv[1], encoding="utf-8"))
    if not isinstance(arr, list):
        print(0)
    else:
        print(sum(1 for m in arr if re.search(r"\[[A-Za-z]+-\d+\]", m.get("title") or "")))
except Exception:
    print(0)' "$TMPD/scan_$i.json")"
      echo "$rp|$n"
    else
      echo "$rp|ERR:$LAST_HTTP"
    fi
  done
  echo "OK_SCAN"
  exit 0
fi

# =========================== REPORT ==================================
[ -n "$XPERC_JWT" ]     || die "XPERC_JWT trong rong trong config" 2
[ -n "$XPERC_USER_ID" ] || die "XPERC_USER_ID trong rong trong config" 2

WARNS=()

# Canh bao JWT sap het han (<2 ngay)
exp_ts="$(jwt_exp_ts "$XPERC_JWT")"
if [ -n "$exp_ts" ] && [ "$exp_ts" -gt 0 ] 2>/dev/null; then
  now_ts="$(date +%s)"
  if [ "$exp_ts" -gt "$now_ts" ] && [ $((exp_ts - now_ts)) -lt $((2 * 86400)) ]; then
    left_h=$(( (exp_ts - now_ts) / 3600 ))
    WARNS+=("JWT api2.xperc.com sap het han: $(date -d "@$exp_ts" '+%Y-%m-%d %H:%M') (con ~${left_h}h). Chuan bi JWT moi: bash $0 set-jwt <JWT>")
  fi
fi

# ---- 1) Task + progress tu api2.xperc.com (tung ngay trong khoang) --
SUM_FILES=()
for d in "${DAYS[@]}"; do
  resp="$(curl -s -w $'\n%{http_code}' \
    --header "accept: application/json, text/plain, */*" \
    --header "authorization: Bearer $XPERC_JWT" \
    --header "origin: https://xperc.xcorp.app" \
    "https://api2.xperc.com/user-report-trackings/summary/item?date=$d&userId=$XPERC_USER_ID")"
  code="$(printf '%s' "$resp" | tail -n1)"
  if [ "$code" = "401" ] || [ "$code" = "403" ]; then
    echo "JWT_EXPIRED: JWT goi api2.xperc.com da het han (HTTP $code)."
    echo "=> Lay JWT moi roi chay: bash \"$0\" set-jwt <JWT_MOI>"
    exit 3
  fi
  if [ "$code" = "200" ]; then
    printf '%s' "$resp" | sed '$d' > "$TMPD/summary_$d.json"
    SUM_FILES+=("$TMPD/summary_$d.json")
  else
    WARNS+=("ngay $d: task API loi (HTTP $code) -> bo qua ngay nay")
  fi
done
[ ${#SUM_FILES[@]} -gt 0 ] || die "Khong lay duoc du lieu task cua bat ky ngay nao trong khoang $FROM..$TO" 9

# ---- 2) MR tao trong khoang tu GitLab (tung repo) -------------------
MR_FILES=()
for i in "${!SEL_PATHS[@]}"; do
  rp="${SEL_PATHS[$i]}"; rt="${SEL_TOKENS[$i]}"
  [ -n "$rt" ] || rt="$GITLAB_TOKEN"
  if [ -z "$rt" ]; then
    WARNS+=("repo $rp: khong co token (GITLAB_TOKEN mac dinh cung trong) -> bo qua repo nay")
    continue
  fi
  if fetch_mr_json "$rp" "$rt" "$TMPD/mr_$i.json"; then
    MR_FILES+=("$TMPD/mr_$i.json")
  else
    WARNS+=("repo $rp: GitLab API loi (HTTP $LAST_HTTP) -> muc PR co the thieu MR cua repo nay")
  fi
done

# ---- 3) Render report -----------------------------------------------
if [ "$MODE" = "range" ]; then
  echo "===== WEEKLY REPORT $FROM..$TO ====="
else
  echo "===== DAILY REPORT $FROM ====="
fi
"$PY" - "$XPERC_TASK_URL_PREFIX" "$MODE" "${#SUM_FILES[@]}" "${SUM_FILES[@]}" ${MR_FILES[@]+"${MR_FILES[@]}"} <<'PYEOF'
import sys, json, re

prefix = sys.argv[1]
mode = sys.argv[2]                      # "daily" | "range"
k = int(sys.argv[3])
summary_files = sys.argv[4:4 + k]       # theo thu tu ngay tang dan
mr_files = sys.argv[4 + k:]

# Progress cua 1 task = progressShift MOI NHAT theo (date, time) tren TOAN khoang.
# (START dau ngay bao 0% se bi END sau do de len — dung logic check-in.)
order = []
progress = {}
best_stamp = {}
for sf in summary_files:
    with open(sf, encoding="utf-8") as f:
        data = json.load(f)
    for det in data.get("details") or []:
        key = ((det.get("task") or {}).get("key") or "").strip()
        if not key:
            continue
        if key not in progress:
            order.append(key)
            progress[key] = 0
            best_stamp[key] = ("", "")
        for ps in det.get("progressShifts") or []:
            if ps.get("progress") is None:
                continue
            stamp = (ps.get("date") or "", ps.get("time") or "")
            if stamp >= best_stamp[key]:
                best_stamp[key] = stamp
                progress[key] = int(ps.get("progress"))

# MR trong khoang: chi giu MR co tag ticket [ABC-123] trong title (bo MR sync nhanh)
mrs = []
for path in mr_files:
    with open(path, encoding="utf-8") as f:
        arr = json.load(f)
    if not isinstance(arr, list):
        continue
    for m in arr:
        title = m.get("title") or ""
        if not re.search(r"\[[A-Za-z]+-\d+\]", title):
            continue
        mrs.append((m.get("created_at") or "", m.get("web_url") or ""))
mrs.sort()
mr_urls = [u for _, u in mrs if u]

if mode == "range":
    title, head_now, head_next = "[Weekly Report]", "Tuần này :", "Tuần sau :"
else:
    title, head_now, head_next = "[Daily Report]", "Hôm nay :", "Ngày mai :"

lines = [title]
if order:
    lines.append(head_now)
    for kk in order:
        lines.append("* {}{} ({}%)".format(prefix, kk, progress[kk]))
else:
    lines.append(head_now + " No")

pending = [kk for kk in order if progress[kk] < 100]
if not pending:
    lines.append(head_next + " No")
elif len(pending) == 1:
    lines.append("{} {}{}".format(head_next, prefix, pending[0]))
else:
    lines.append(head_next)
    for kk in pending:
        lines.append("* {}{}".format(prefix, kk))

lines.append("Issue : No")

if not mr_urls:
    lines.append("PR: No")
elif len(mr_urls) == 1:
    lines.append("PR: {}".format(mr_urls[0]))
else:
    lines.append("PR:")
    for u in mr_urls:
        lines.append("* {}".format(u))

print("\n".join(lines))
PYEOF
rc=$?
[ $rc -eq 0 ] || die "Render report that bai (python exit $rc)" 9
echo "===== END REPORT ====="

# Nho lua chon repo cho lan sau (LAST_REPOS trong config)
sel_joined=""
for p in "${SEL_PATHS[@]}"; do sel_joined="${sel_joined}${sel_joined:+,}$p"; done
replace_kv "LAST_REPOS" "$sel_joined"

if [ ${#WARNS[@]} -gt 0 ]; then
  for w in "${WARNS[@]}"; do echo "WARN: $w"; done
fi
echo "OK_REPORT"
exit 0
