#!/bin/bash
# Formats the R files Claude edited. Called from hooks/hooks.json, with the hook's
# JSON on stdin:
#   record  note the edited file, without changing it
#   flush   run air on the noted files
# Always exits 0 and prints nothing.
set -uo pipefail

mode="${1:-}"
input=$(cat)

command -v air >/dev/null 2>&1 || exit 0
[[ -n "${CLAUDE_PLUGIN_DATA:-}" ]] || exit 0

# Print the first string value of a key. Values containing escapes come back empty.
json_string() {
  printf '%s' "$input" | tr '\n' ' ' |
    grep -oE "\"$1\"[[:space:]]*:[[:space:]]*\"[^\"\\\\]*\"" | head -n 1 |
    sed -E 's/^"[^"]*"[[:space:]]*:[[:space:]]*"(.*)"$/\1/'
}

session=$(json_string session_id)
[[ "$session" =~ ^[A-Za-z0-9_-]+$ ]] || exit 0
pending="$CLAUDE_PLUGIN_DATA/pending-format/$session"

case "$mode" in
  record)
    file=$(json_string file_path)
    [[ "$file" == *.[Rr] ]] || exit 0
    mkdir -p "${pending%/*}" 2>/dev/null || exit 0
    printf '%s\n' "$file" >>"$pending" 2>/dev/null
    ;;
  flush)
    [[ -s "$pending" ]] || exit 0
    files=()
    while IFS= read -r file; do
      [[ -f "$file" ]] && files+=("$file")
    done < <(sort -u "$pending")
    rm -f "$pending"
    [[ ${#files[@]} -eq 0 ]] || air format "${files[@]}" >/dev/null 2>&1
    ;;
esac
exit 0
