#!/usr/bin/env bash
# java-harness | Stop: compile (hoặc test) khi có thay đổi chưa commit. Mặc định TẮT.
# Bật: export JAVA_HARNESS_VERIFY=compile   (test-compile, nhanh)
#      export JAVA_HARNESS_VERIFY=test      (chạy toàn bộ test, chậm)
MODE="${JAVA_HARNESS_VERIFY:-off}"
[ "$MODE" = "off" ] && exit 0
INPUT="$(cat)"
printf '%s' "$INPUT" | grep -qE '"stop_hook_active"[[:space:]]*:[[:space:]]*true' && exit 0   # tránh vòng lặp

ROOT="${CLAUDE_PROJECT_DIR:-$PWD}"; cd "$ROOT" 2>/dev/null || exit 0
[ -f pom.xml ] || exit 0
git status --porcelain 2>/dev/null | grep -qE '\.(java|xml|yml|yaml|properties|sql)$' || exit 0

MVN="mvn"; [ -x ./mvnw ] && MVN="./mvnw"
GOAL="test-compile"; [ "$MODE" = "test" ] && GOAL="test"
OUT="$($MVN -B -q $GOAL 2>&1)"; RC=$?
if [ $RC -ne 0 ]; then
  { echo "java-harness: '$MVN -B -q $GOAL' THẤT BẠI. Sửa trước khi kết thúc:"; printf '%s\n' "$OUT" | grep -E 'ERROR|FAIL|Tests run:' | head -40; } >&2
  exit 2
fi
exit 0
