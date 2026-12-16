#!/bin/bash
# Tests for config/agent.lintr: keeps the lints that are real bugs, drops the
# object_usage_linter messages that are mostly false for an agent.
#
# Usage: tests/diagnostics/test-agent-lintr.sh
# Exit:  0 if every test passes, 1 otherwise.
#
# Overridable, to confirm the noise tests fail against the unfiltered profile:
#   git show 7a10126:config/agent.lintr > /tmp/old.lintr
#   AGENT_LINTR=/tmp/old.lintr tests/diagnostics/test-agent-lintr.sh

set -uo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
agent_lintr="${AGENT_LINTR:-$repo_root/config/agent.lintr}"

if ! Rscript -e 'library(lintr)' &>/dev/null; then
  echo "error: Rscript and the lintr package are required to run these tests" >&2
  exit 1
fi

tmp_root=$(mktemp -d "${TMPDIR:-/tmp}/agent-lintr-tests.XXXXXX")
trap 'rm -rf "$tmp_root"' EXIT

passed=0
failed=0

# expect <yes|no> <label> <pattern> <text>
expect() {
  local found=no
  grep -qF -- "$3" <<<"$4" && found=yes
  if [[ "$found" == "$1" ]]; then
    printf '  ok   %s\n' "$2"
    passed=$((passed + 1))
  else
    printf '  FAIL %s (pattern: %s)\n%s\n' "$2" "$3" "$4"
    failed=$((failed + 1))
  fi
}

# shellcheck disable=SC2016  # R's $, not the shell's
lint() {
  Rscript -e '
    args <- commandArgs(trailingOnly = TRUE)
    options(lintr.linter_file = args[1])
    for (l in lintr::lint(args[2], parse_settings = TRUE)) cat(l$linter, l$message, "\n")
  ' "$agent_lintr" "$1" 2>&1
}

# shellcheck disable=SC2016
code='summarise_arm <- function(data) {
  unused_total <- 0
  if (data$x[1] == NA) helper_from_another_file(data)
  dplyr::filter(data, some_column > 1)
}'

echo "== script outside a package =="
mkdir -p "$tmp_root/scripts"
printf '%s\n' "$code" >"$tmp_root/scripts/a.R"
out=$(lint "$tmp_root/scripts/a.R")
expect no "data-masked column is not reported" "some_column" "$out"
expect no "function from another file is not reported" "helper_from_another_file" "$out"
expect yes "unused local variable is reported" "unused_total" "$out"
expect yes "other correctness linters still run" "equals_na_linter" "$out"

echo "== package that is not installed =="
mkdir -p "$tmp_root/pkg/R"
printf 'Package: notInstalledPkg123\nVersion: 0.0.1\n' >"$tmp_root/pkg/DESCRIPTION"
printf '%s\n' "$code" >"$tmp_root/pkg/R/a.R"
out=$(lint "$tmp_root/pkg/R/a.R")
expect no "unresolvable function is not reported" "helper_from_another_file" "$out"
expect yes "unused local variable is reported" "unused_total" "$out"

echo "== installed package =="
# lintr itself stands in for an installed package under development.
printf 'Package: lintr\nVersion: 0.0.1\n' >"$tmp_root/pkg/DESCRIPTION"
out=$(lint "$tmp_root/pkg/R/a.R")
expect yes "undefined function is reported" "helper_from_another_file" "$out"
expect no "data-masked column is not reported" "some_column" "$out"

echo
echo "$passed passed, $failed failed"
[[ "$failed" -eq 0 ]]
