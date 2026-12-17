#!/usr/bin/env bash
# java-harness | PostToolUse(Edit|Write|MultiEdit): quét nhanh anti-pattern trong file vừa sửa.
# exit 2 + stderr → Claude nhận phản hồi và tự sửa.
# False positive có chủ đích: thêm comment "harness:ignore <lý do>" trên cùng dòng (với annotation: trên dòng annotation).
# File đã có ở base: chỉ quét dòng thay đổi (vi phạm cũ ngoài diff không báo — xem review-checklist "Code cũ").
INPUT="$(cat)"
if command -v jq >/dev/null 2>&1; then
  FILE="$(printf '%s' "$INPUT" | jq -r '.tool_input.file_path // empty')"
else
  FILE="$(printf '%s' "$INPUT" | grep -oE '"file_path"[[:space:]]*:[[:space:]]*"[^"]+"' | head -1 | sed -E 's/.*"([^"]+)"$/\1/')"
fi
[ -n "$FILE" ] && [ -f "$FILE" ] || exit 0

OUT=""
add() { OUT="${OUT}- $1"$'\n'; }

# Code cũ: chỉ báo vi phạm trên dòng THAY ĐỔI so với base (merge-base HEAD với ${HARNESS_BASE:-origin/master}),
# gồm cả thay đổi chưa commit. File mới / chưa track / không xác định được base → quét cả file.
CHANGED=ALL
compute_changed() {
  local dir rel mb base="${HARNESS_BASE:-origin/master}"
  dir="$(dirname "$FILE")"
  git -C "$dir" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return
  rel="$(git -C "$dir" ls-files --full-name -- "$FILE" 2>/dev/null)"
  [ -n "$rel" ] || return                                           # untracked / ignored → file mới
  mb="$(git -C "$dir" merge-base HEAD "$base" 2>/dev/null)" || return
  git -C "$dir" cat-file -e "$mb:$rel" 2>/dev/null || return        # file thêm trong branch
  CHANGED="$(git -C "$dir" diff -U0 "$mb" -- "$FILE" 2>/dev/null \
    | sed -nE 's/^@@ -[0-9,]+ \+([0-9]+)(,([0-9]+))? @@.*/\1 \3/p' \
    | awk '{ n = ($2 == "") ? 1 : $2; if (n > 0) printf "%d-%d ", $1, $1 + n - 1 }')"
}
compute_changed
filt() { # stdin: số dòng → chỉ giữ dòng nằm trong vùng thay đổi
  if [ "$CHANGED" = ALL ]; then cat; else
    awk -v r="$CHANGED" 'BEGIN { n = split(r, a, " "); for (i = 1; i <= n; i++) { split(a[i], b, "-"); s[i] = b[1]; e[i] = b[2] } }
      { for (i = 1; i <= n; i++) if ($1 >= s[i] && $1 <= e[i]) { print; break } }'
  fi
}
changed_has() { # $1 regex: có dòng THAY ĐỔI khớp (bỏ dòng harness:ignore)
  [ -n "$(grep -nE -- "$1" "$FILE" 2>/dev/null | grep -v 'harness:ignore' | cut -d: -f1 | filt | head -1)" ]
}
chk() { # $1 regex, $2 thông điệp, $3 cờ grep tùy chọn (-i)
  local hits
  hits="$(grep -nE $3 -- "$1" "$FILE" 2>/dev/null | grep -v 'harness:ignore' | cut -d: -f1 | filt | head -5 | paste -sd, -)"
  [ -n "$hits" ] && add "[dòng $hits] $2"
}
awkchk() { # $1 awk program in số dòng, $2 thông điệp
  local hits; hits="$(awk "$1" "$FILE" 2>/dev/null | filt | head -5 | paste -sd, -)"
  [ -n "$hits" ] && add "[dòng $hits] $2"
}

case "$FILE" in
  */src/test/*) IS_TEST=1 ;;
  *) IS_TEST=0 ;;
esac

case "$FILE" in
*.java|*.xml|*.yml|*.yaml|*.properties) chk $'^[ ]*\t' "Indent bằng tab → dùng space (4 space cho Java)." ;;
esac

case "$FILE" in
*.java)
  chk '(password|passwd|secret|api_?key|access_?token)[A-Za-z_]*[[:space:]]*=[[:space:]]*"[^"$]{4,}"' "Nghi hardcode secret → lấy từ env/secret store." -i
  [ "$IS_TEST" = 1 ] && chk 'Thread\.sleep\(' "Test không dùng Thread.sleep → Awaitility."
  if [ "$IS_TEST" = 0 ]; then
    chk 'System\.(out|err)(\.|::)print|\.printStackTrace\(' "Dùng SLF4J logger, không System.out/printStackTrace."
    chk 'catch[[:space:]]*\([^)]*\)[[:space:]]*\{[[:space:]]*\}' "catch rỗng nuốt exception."
    chk 'catch[[:space:]]*\((final[[:space:]]+)?(Throwable|Error|OutOfMemoryError|StackOverflowError)[[:space:]]' "Không catch Throwable/Error (OOM, StackOverflow phải để JVM xử lý)."
    chk 'throw[[:space:]]+new[[:space:]]+[A-Za-z_.]*(Exception|Error)\([^;]*getMessage\(\)\)[[:space:]]*;' "Ném lại chỉ với e.getMessage() làm mất cause → truyền exception gốc làm cause."
    awkchk '/harness:ignore/ {L=0; next}
      /log(ger)?\.(error|warn)\(/ {L=NR; next}
      /^[[:space:]]*throw[[:space:]]/ { if (L && NR-L<=2) print NR; L=0; next }
      /^[[:space:]]*\}/ {L=0}' "Log rồi ném lại → log trùng; chỉ log một lần tại biên (@RestControllerAdvice/handler)."
    awkchk 'function bal(t,  a,b) { a=gsub(/\{/,"{",t); b=gsub(/\}/,"}",t); return a-b }
      !f && match($0, /finally[[:space:]]*\{/) { r=substr($0, RSTART); f=1; d=bal(r)
        if (r ~ /(^|[^A-Za-z_])(return|throw)([[:space:]]|;)/ && !/harness:ignore/) print NR
        if (d<=0) f=0; next }
      f { if ($0 ~ /(^|[^A-Za-z_])(return|throw)([[:space:]]|;)/ && !/harness:ignore/) print NR; d+=bal($0); if (d<=0) f=0 }' "return/throw trong finally nuốt exception gốc."
    changed_has 'catch[[:space:]]*\([^)]*InterruptedException' && ! grep -q 'interrupt()' "$FILE" \
      && add "Catch InterruptedException nhưng không gọi Thread.currentThread().interrupt()."
    chk 'Executors\.new(Cached|Fixed)ThreadPool|new Thread\(' "Không tự tạo thread/pool → bean ThreadPoolTaskExecutor (bounded queue, named threads)."
    chk '\.parallelStream\(\)' "parallelStream dùng common ForkJoinPool → cấm trong code ứng dụng."
    awkchk '/harness:ignore/ {next} { line=$0; while (match(line, /(supply|run)Async[[:space:]]*\(/)) { i=RSTART+RLENGTH; d=1; c=0;
        while (i<=length(line) && d>0) { ch=substr(line,i,1); if (ch=="(") d++; else if (ch==")") d--; else if (ch=="," && d==1) c=1; i++ }
        if (!c) { print NR; break } line=substr(line,i) } }' "CompletableFuture *Async không truyền executor (dùng common pool) → truyền executor riêng."
    chk 'FetchType\.EAGER' "Association phải LAZY; dùng JOIN FETCH/@EntityGraph khi cần."
    chk 'SELECT[[:space:]]+\*' "Không SELECT * → chọn cột/projection." -i
    chk '"[^"]*(SELECT |UPDATE |DELETE |INSERT |WHERE |ORDER BY )[^"]*"[[:space:]]*\+' "Nghi nối chuỗi SQL/JPQL → SQL injection; dùng parameter binding."
    chk 'MessageDigest\.getInstance\("(MD5|SHA-?1)"\)|Cipher\.getInstance\("(DES[^"]*|AES|AES/ECB[^"]*)"\)' "Thuật toán crypto yếu (MD5/SHA-1/DES/ECB)."
    chk 'log(ger)?\.(trace|debug|info|warn|error)\([^;]*(password|passwd|secret|token|cvv|cardNumber)' "Nghi log dữ liệu nhạy cảm." -i
    chk 'Thread\.sleep\(' "Không Thread.sleep trong main code → retry/backoff/scheduler."
    chk 'allowedOrigins\("\*"\)|allowedOriginPatterns\("\*"\)|@CrossOrigin\([^)]*"\*"' "CORS mở cho mọi origin → liệt kê origin cụ thể."
    chk 'csrf\([^)]*disable|csrf\(\)\.disable' "CSRF bị tắt: chỉ hợp lệ với API stateless Bearer token → comment lý do + harness:ignore."
    chk 'activateDefaultTyping|enableDefaultTyping|ObjectInputStream' "Rủi ro deserialization (RCE)."
    chk 'new ObjectMapper\(\)' "Inject ObjectMapper bean, không tạo mới (sai cấu hình + tốn chi phí)."
    chk '\.findAll\(\)' "findAll() không giới hạn → điều kiện + phân trang."
    chk 'static[[:space:]]+(final[[:space:]]+)?(Map|List|Set|HashMap|ArrayList|HashSet)<[^;]*=[[:space:]]*new[[:space:]]+(HashMap|ArrayList|HashSet|LinkedList)' "Static mutable collection → rủi ro memory leak + thread-safety."
    chk 'new LinkedBlockingQueue<[^>]*>\(\)' "Queue không giới hạn → đặt capacity."
    chk '\.getBean\(' "Service Locator → dùng constructor injection."
    chk '@SneakyThrows' "Cấm @SneakyThrows."
    chk '(double|float|Double|Float)[[:space:]]+[A-Za-z]*(amount|price|balance|total|money|fee|cost)' "Tiền dùng BigDecimal, không double/float." -i
    chk '@Async[[:space:]]*$' "@Async phải chỉ định executor: @Async(\"ioExecutor\")."
    awkchk '/@Autowired/ && !/harness:ignore/ {a=NR; next} a && NR==a+1 && /;[[:space:]]*$/ && !/\(/ {print NR} {a=0}' "Field injection → constructor injection (field private final)."
    awkchk '/@Transactional/ {t=1; next} t && /^[[:space:]]*@/ {next} t {if ($0 ~ /(private|final)[[:space:]]/ && $0 ~ /\(/) print NR; t=0}' "@Transactional trên method private/final không có tác dụng (proxy)."
    grep -q '@Entity' "$FILE" && changed_has '@(Data|EqualsAndHashCode|ToString)([[:space:]]|\(|$)' \
      && add "@Data/@EqualsAndHashCode/@ToString trên @Entity → lỗi lazy load, vòng lặp, hashCode thay đổi."
    changed_has 'ThreadLocal<' && ! grep -q '\.remove()' "$FILE" && add "ThreadLocal không remove() trong finally → leak/rò dữ liệu giữa request."
  fi ;;
*.yml|*.yaml|*.properties)
  if [ "$IS_TEST" = 0 ]; then
    chk '(password|secret|api-key|apikey|token)[[:space:]]*[:=][[:space:]]*[^$[:space:]{#"'"'"'][^[:space:]]*' "Secret dạng plaintext → dùng \${ENV_VAR}." -i
    chk '(password|secret|token)[[:space:]]*[:=][[:space:]]*["'"'"'][^$"'"'"']+["'"'"']' "Secret dạng plaintext → dùng \${ENV_VAR}." -i
  fi
  chk 'ddl-auto[[:space:]]*[:=][[:space:]]*(update|create|create-drop)' "ddl-auto update/create chỉ cho profile local/test; schema qua migration."
  chk 'show-sql[[:space:]]*[:=][[:space:]]*true' "show-sql=true chỉ cho local."
  chk 'open-in-view[[:space:]]*[:=][[:space:]]*true' "open-in-view phải false."
  chk 'include-stacktrace[[:space:]]*[:=][[:space:]]*(always|on[-_]param)' "Không trả stack trace cho client."
  chk 'include[[:space:]]*[:=][[:space:]]*["'"'"']?\*' "Actuator expose * → chỉ health,info,prometheus." ;;
*) ;;  # file khác: chỉ có check indent ở trên
esac

if [ -n "$OUT" ]; then
  {
    if [ "$CHANGED" = ALL ]; then echo "java-harness: vi phạm tiềm ẩn trong $FILE"
    else echo "java-harness: vi phạm tiềm ẩn trên dòng thay đổi (so với ${HARNESS_BASE:-origin/master}) trong $FILE"; fi
    printf '%s' "$OUT"
    echo "→ Sửa theo .claude/rules/ và CLAUDE.md. Nếu là false positive có chủ đích: thêm comment 'harness:ignore <lý do>' trên dòng đó."
  } >&2
  exit 2
fi
exit 0
