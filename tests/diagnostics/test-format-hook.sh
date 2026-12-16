#!/bin/bash
# Tests when the hooks in hooks/hooks.json format the R files Claude edits.
#
# Usage: tests/diagnostics/test-format-hook.sh
# Exit:  0 if every test passes, 1 otherwise.

set -uo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)

for tool in air git jq; do
  if ! command -v "$tool" &>/dev/null; then
    echo "error: $tool is required to run these tests" >&2
    exit 1
  fi
done

tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/format-hook-tests.XXXXXX")
trap 'rm -rf "$tmp_root"' EXIT
export CLAUDE_PLUGIN_DATA="$tmp_root/data"

passed=0
failed=0

# check <label> <expected> <actual>
check() {
  if [[ "$2" == "$3" ]]; then
    printf '  ok   %s\n' "$1"
    passed=$((passed + 1))
  else
    printf '  FAIL %s\n       expected: %s\n       actual:   %s\n' "$1" "$2" "$3"
    failed=$((failed + 1))
  fi
}

# fire <event> [edited-file]: run the commands hooks.json registers for an event
fire() {
  local input command
  input=$(jq -n --arg file "${2:-}" \
    '{session_id: "test", tool_input: {file_path: $file}}')
  jq -r --arg event "$1" --arg root "$repo_root" '
    .hooks[$event][]?.hooks[]
    | [.command, .args[]]
    | map(sub("\\$\\{CLAUDE_PLUGIN_ROOT\\}"; $root))
    | @sh
  ' "$repo_root/hooks/hooks.json" |
    while IFS= read -r command; do
      bash -c "$command" <<<"$input"
    done
}

project="$tmp_root/my project"
git init -q "$project"
cd "$project" || exit 1
git config user.name test
git config user.email test@example.com

echo "== end of turn =="
echo 'x<-1' | tee edited.R >untouched.R
fire PostToolUse "$project/edited.R"
check "an edit leaves the file as written" 'x<-1' "$(cat edited.R)"
fire Stop
check "the edited file is formatted at Stop" 'x <- 1' "$(cat edited.R)"
check "a file Claude did not edit is left alone" 'x<-1' "$(cat untouched.R)"

echo "== git command during a turn =="
check "the hook is limited to git commands" 'Bash(git *)' \
  "$(jq -r '.hooks.PreToolUse[]?.hooks[].if' "$repo_root/hooks/hooks.json")"
echo 'y<-1' >committed.R
fire PostToolUse "$project/committed.R"
fire PreToolUse
git add committed.R
git commit -qm test
check "the committed file is formatted" 'y <- 1' "$(git show HEAD:committed.R)"

echo "== end of session =="
echo 'z<-1' >interrupted.R
fire PostToolUse "$project/interrupted.R"
fire SessionEnd
check "a leftover edit is formatted at SessionEnd" 'z <- 1' "$(cat interrupted.R)"

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
