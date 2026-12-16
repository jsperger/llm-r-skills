#!/bin/bash
# Deferred formatting for the R files Claude edits. Called from hooks/hooks.json:
#
#   record  PostToolUse (Write|Edit): note the edited file; never touch it.
#   flush   Stop, SessionEnd, and before git commands: run air on what was noted.
#
# Formatting straight from PostToolUse rewrites the file between Claude's edits, so
# the text Claude remembers no longer matches disk: it has to Read the file again,
# and edits whose old_string was reformatted fail. Waiting until Claude is done
# avoids that. The git flush keeps unformatted code out of commits made mid-turn.
#
# A formatter must never get in Claude's way: always exits 0, prints nothing.
set -uo pipefail

mode="${1:-}"
input=$(cat)

command -v air >/dev/null 2>&1 || exit 0
[[ -n "${CLAUDE_PLUGIN_DATA:-}" ]] || exit 0

# Print the first string value of a key in the hook's JSON. No jq needed: a quote
# inside a JSON string is escaped, so the pattern cannot match inside file content.
# Values containing escapes (quotes, backslashes) come back empty and are skipped.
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
    case "$file" in
      *.R | *.r) ;;
      *) exit 0 ;;
    esac
    mkdir -p "${pending%/*}" 2>/dev/null || exit 0
    printf '%s\n' "$file" >>"$pending" 2>/dev/null
    ;;
  flush)
    [[ -s "$pending" ]] || exit 0
    # Claim the list first, so an edit recorded while air runs starts a new one.
    claimed="$pending.$$"
    mv "$pending" "$claimed" 2>/dev/null || exit 0
    files=()
    while IFS= read -r file; do
      [[ -f "$file" ]] && files+=("$file")
    done < <(sort -u "$claimed")
    rm -f "$claimed"
    # One call: air formats the valid files even when another fails to parse, and
    # applies each file's own air.toml, exclusions included.
    if [[ ${#files[@]} -gt 0 ]]; then
      air format "${files[@]}" >/dev/null 2>&1
    fi
    ;;
esac
exit 0
