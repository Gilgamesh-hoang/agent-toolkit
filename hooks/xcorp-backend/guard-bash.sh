#!/usr/bin/env bash
# java-harness | PreToolUse(Bash): chặn lệnh nguy hiểm. exit 2 = chặn, lý do gửi lại cho Claude.
INPUT="$(cat)"
if command -v jq >/dev/null 2>&1; then CMD="$(printf '%s' "$INPUT" | jq -r '.tool_input.command // empty')"; else CMD="$INPUT"; fi
[ -z "$CMD" ] && exit 0

block() { echo "java-harness: CHẶN lệnh nguy hiểm ($1). Nếu thật sự cần, đề nghị người dùng tự chạy." >&2; exit 2; }
m()  { printf '%s' "$CMD" | grep -qE  -- "$1"; }
mi() { printf '%s' "$CMD" | grep -qiE -- "$1"; }

m  'rm[[:space:]]+-[a-zA-Z]*[rR][a-zA-Z]*[[:space:]]+(/|~|\$HOME|\.|\*|\.\.)([[:space:]]|$)' && block "rm -r phạm vi rộng"
m  'git[[:space:]]+push[^|;&]*(--force([[:space:]]|$)|[[:space:]]-f([[:space:]]|$))'         && block "git push --force"
m  'git[[:space:]]+reset[[:space:]]+--hard'                                                    && block "git reset --hard"
m  'git[[:space:]]+clean[[:space:]]+-[a-zA-Z]*f'                                               && block "git clean -f"
m  '(mvn|mvnw)[^|;&]*[[:space:]](deploy|release:perform)([[:space:]]|$)'                       && block "mvn deploy/release"
m  'flyway[:-]?[^|;&]*clean|liquibase[^|;&]*drop-?all'                                         && block "xóa toàn bộ schema"
mi '(drop[[:space:]]+(table|database|schema)|truncate[[:space:]]+(table[[:space:]]+)?[a-z_])' && block "DROP/TRUNCATE"
m  'chmod[[:space:]]+-R[[:space:]]+777'                                                        && block "chmod -R 777"
m  '(curl|wget)[^|]*\|[[:space:]]*(sudo[[:space:]]+)?(ba|z)?sh'                                && block "pipe script từ internet vào shell"
exit 0
