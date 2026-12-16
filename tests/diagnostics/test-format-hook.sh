#!/bin/bash
# Tests for scripts/format-edited-r-files.sh, the deferred air formatter.
#
# The property that matters: recording an edit must not change the file, because
# a rewrite between edits is what forces Claude to re-Read it. A fake air on PATH
# rewrites files visibly and logs its calls, so neither air nor jq is needed.
#
# Usage: tests/diagnostics/test-format-hook.sh
# Exit:  0 if every test passes, 1 otherwise.

set -uo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
hook="${FORMAT_HOOK:-$repo_root/scripts/format-edited-r-files.sh}"

tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/format-hook-tests.XXXXXX")
trap 'rm -rf "$tmp_root"' EXIT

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

# A minimal PATH: only what the script needs, so a machine's real air and jq
# cannot leak in.
bin="$tmp_root/bin"
no_air="$tmp_root/no-air"
mkdir -p "$bin" "$no_air"
for tool in bash cat tr grep head sed mkdir mv rm sort; do
  ln -s "$(command -v "$tool")" "$bin/$tool"
  ln -s "$(command -v "$tool")" "$no_air/$tool"
done
cat >"$bin/air" <<'AIR'
#!/bin/bash
shift
echo "$#" >>"$AIR_LOG"
for f in "$@"; do echo formatted >"$f"; done
AIR
chmod +x "$bin/air"

export AIR_LOG="$tmp_root/air.log"
export CLAUDE_PLUGIN_DATA="$tmp_root/plugin data"

# run <mode> <json> [path]
run() {
  printf '%s' "$2" | PATH="${3:-$bin}" /bin/bash "$hook" "$1" 2>&1
}
edit_json() {
  printf '{"session_id":"%s","hook_event_name":"PostToolUse","tool_input":{"file_path":"%s","new_string":"%s"}}' \
    "$1" "$2" "${3:-x}"
}
stop_json() { printf '{"session_id":"%s","hook_event_name":"Stop"}' "$1"; }

work="$tmp_root/my project"
mkdir -p "$work"
a="$work/a.R"
b="$work/b.r"
other="$work/untouched.R"
md="$work/notes.md"
reset() {
  for f in "$a" "$b" "$other" "$md"; do echo raw >"$f"; done
  : >"$AIR_LOG"
}

echo "== record leaves files alone; flush formats them =="
reset
out=$(run record "$(edit_json s1 "$a")")
check "record: exit 0" 0 "$?"
check "record: silent" "" "$out"
check "record: file unchanged" raw "$(cat "$a")"
run record "$(edit_json s1 "$a")" >/dev/null
run record "$(edit_json s1 "$b")" >/dev/null
run record "$(edit_json s1 "$md")" >/dev/null
out=$(run flush "$(stop_json s1)")
check "flush: exit 0" 0 "$?"
check "flush: silent" "" "$out"
check "flush: edited .R formatted" formatted "$(cat "$a")"
check "flush: edited .r formatted" formatted "$(cat "$b")"
check "flush: R file Claude did not edit is untouched" raw "$(cat "$other")"
check "flush: non-R file is untouched" raw "$(cat "$md")"
check "flush: one air call, duplicates removed" 2 "$(cat "$AIR_LOG")"
run flush "$(stop_json s1)" >/dev/null
check "second flush: nothing left to do" 2 "$(cat "$AIR_LOG")"

echo "== sessions do not flush each other =="
reset
run record "$(edit_json s1 "$a")" >/dev/null
run flush "$(stop_json s2)" >/dev/null
check "other session's flush leaves the file alone" raw "$(cat "$a")"
run flush "$(stop_json s1)" >/dev/null

echo "== awkward input =="
reset
run record "$(edit_json s1 "$a" "\\\"file_path\\\":\\\"$other\\\"")" >/dev/null
run flush "$(stop_json s1)" >/dev/null
check "file_path inside edited content is not mistaken for the path" raw "$(cat "$other")"
check "the real path is still used" formatted "$(cat "$a")"
reset
run record "$(edit_json s1 "$a")" >/dev/null
run record "$(edit_json s1 "$b")" >/dev/null
rm -f "$b"
run flush "$(stop_json s1)" >/dev/null
check "deleted file is skipped, the rest formatted" formatted "$(cat "$a")"
check "deleted file is not recreated" no "$([[ -e "$b" ]] && echo yes || echo no)"
run record "$(edit_json ../../evil "$a")" >/dev/null
check "session id cannot escape the data directory" no \
  "$([[ -e "$tmp_root/evil" || -e "$CLAUDE_PLUGIN_DATA/../evil" ]] && echo yes || echo no)"
out=$(run flush 'not json')
check "malformed input: exit 0" 0 "$?"
check "malformed input: silent" "" "$out"

echo "== air not installed =="
reset
out=$(run record "$(edit_json s3 "$a")" "$no_air")
check "record without air: exit 0" 0 "$?"
check "record without air: silent" "" "$out"
out=$(run flush "$(stop_json s3)" "$no_air")
check "flush without air: exit 0" 0 "$?"

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
