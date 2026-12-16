#!/bin/bash
# Tests that lintr can load config/agent.lintr and applies only the linters it lists.
#
# Usage: tests/diagnostics/test-agent-lintr.sh
# Exit:  0 if every test passes, 1 otherwise.

set -uo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)

if ! Rscript -e 'library(lintr)' &>/dev/null; then
  echo "error: Rscript and the lintr package are required to run these tests" >&2
  exit 1
fi

tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/agent-lintr-tests.XXXXXX")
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

# lint <code>: print the names of the linters that report something
lint() {
  printf '%s\n' "$1" >"$tmp_root/code.R"
  # shellcheck disable=SC2016
  Rscript -e '
    args <- commandArgs(trailingOnly = TRUE)
    options(lintr.linter_file = args[1])
    lints <- lintr::lint(args[2], parse_settings = TRUE)
    cat(vapply(lints, function(lint) lint$linter, character(1)))
  ' "$repo_root/config/agent.lintr" "$tmp_root/code.R" 2>&1
}

check "a listed linter reports" "equals_na_linter" "$(lint 'is_missing <- x == NA')"
check "style is not reported" "" "$(lint 'badName=1;y<-2')"
check "data frame columns are not reported" "" \
  "$(lint 'keep_adults <- function(people) dplyr::filter(people, age >= 18)')"

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
