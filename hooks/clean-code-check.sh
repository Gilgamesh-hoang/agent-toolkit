#!/usr/bin/env bash
# Stop hook: block the turn from ending while changed production Java breaks hard rules.
# Heuristic only (brace counting, no parser); loop-save and magic numbers are left to the reviewer agent.
# Method length is judged against HEAD: a method already over the limit there is only flagged if this change made it longer.
set -u

MAX_METHOD_LINES=100

payload=$(cat)
# Already continuing because of this hook: let the turn end instead of looping.
case "$payload" in
  *'"stop_hook_active":true'* | *'"stop_hook_active": true'*) exit 0 ;;
esac

cd "${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null)}" 2>/dev/null || exit 0

# Prints one line per method longer than the limit: length, first line, last line, normalised declaration.
long_methods_of() {
  awk -v max="$MAX_METHOD_LINES" '
    {
      line = $0
      gsub(/"([^"\\]|\\.)*"/, "", line)
      sub(/\/\/.*/, "", line)
      opens = gsub(/\{/, "{", line)
      closes = gsub(/\}/, "}", line)
    }
    !in_method && $0 ~ /^[[:space:]]+(public|private|protected)[^;=]*\(/ && $0 !~ /;[[:space:]]*$/ {
      in_method = 1; start = NR; base = depth; opened = 0
      signature = $0; gsub(/^[[:space:]]+|[[:space:]]+$/, "", signature); gsub(/[[:space:]]+/, " ", signature)
    }
    {
      depth += opens - closes
      if (in_method && depth > base) opened = 1
      if (in_method && opened && depth <= base) {
        length_in_lines = NR - start + 1
        if (length_in_lines > max) printf "%d\t%d\t%d\t%s\n", length_in_lines, start, NR, signature
        in_method = 0
      }
    }
  '
}

changed_files=$(
  {
    git diff --name-only --diff-filter=ACM HEAD -- 'src/main/java/*.java'
    git ls-files --others --exclude-standard -- 'src/main/java/*.java'
  } 2>/dev/null | sort -u
)
[ -z "$changed_files" ] && exit 0

violations=""
while IFS= read -r file; do
  [ -f "$file" ] || continue

  eager=$(grep -nE 'FetchType\.EAGER' "$file")
  [ -n "$eager" ] && violations+="[$file] FetchType.EAGER (use LAZY + EntityGraph):"$'\n'"$eager"$'\n'

  current_long=$(long_methods_of < "$file")
  head_long=$(git show "HEAD:$file" 2>/dev/null | long_methods_of)
  long_methods=""
  while IFS=$'\t' read -r length_in_lines first_line last_line signature; do
    [ -z "$signature" ] && continue
    head_length=$(awk -F'\t' -v sig="$signature" '$4 == sig { print $1; exit }' <<< "$head_long")
    if [ -z "$head_length" ]; then
      long_methods+="  lines $first_line-$last_line ($length_in_lines lines, new)"$'\n'
    elif [ "$length_in_lines" -gt "$head_length" ]; then
      long_methods+="  lines $first_line-$last_line ($length_in_lines lines, was $head_length at HEAD)"$'\n'
    fi
  done <<< "$current_long"
  [ -n "$long_methods" ] && violations+="[$file] method longer than $MAX_METHOD_LINES lines (extract methods):"$'\n'"$long_methods"
done <<< "$changed_files"

if [ -n "$violations" ]; then
  {
    echo "Clean code violations in changed files; fix them before finishing:"
    printf '%s' "$violations"
  } >&2
  exit 2
fi
exit 0
