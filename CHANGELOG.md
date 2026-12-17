# CHANGELOG

## [0.7.0]

### Changed

- `targets-pipelines`: now opens with nine rules that keep a pipeline from silently
  reusing old results, hiding a failure or rebuilding more than it needs to, each checked on targets 1.12.1. Two new topic
  files: what a change rebuilds (renames and seeds, `tar_outdated()` against what reruns,
  comparing `tar_manifest()` before and after a refactor, keeping label edits from
  refitting models) and side effects and failures
  (file and publishing targets, `tar_errored()` under `error = "null"`, what each check
  proves). Target factories are shown taking names as strings. The advice to find failures
  by filtering `tar_meta()` on `error` is replaced: it also returns targets the pipeline no
  longer defines.

## [0.6.0]

### Added

- **Skill**: `s7-objects` - Defining classes, generics, and methods with S7. Written for
  S7 1.0 and later, with a table of what to use in place of older patterns.
  Includes property validation and rules that relate multiple properties.
- **Skill**: `testing-s7-objects` - Testing S7 objects with testthat edition 3 and
  comparing values across serialization and pipeline stores.
- `targets-pipelines`: a guide to using S7 in pipelines. Editing an S7 method rebuilds
  nothing, so targets keep results from the old code, while bumping a package's version
  rebuilds every target that uses its S7 classes. The guide explains how to avoid both and
  how to test that edits are tracked.

## [0.5.0]

### Changed

- **Code examples no longer assign to built-in names** such as `var`, `data`, `names`,
  `split`, or `methods`, following the advice added to `designing-tidy-r-functions` in
  0.4.0. The one exception is `var <- enquo(var)`, the usual rlang idiom for defusing an
  argument in place, which the skill now lists as fine.

### Fixed

- `metaprogramming`: the quosure operations example called `enquo()` on an expression,
  which is an error. It now uses `quo()`.
- `ggplot2`: the custom connection example for `stat_connect()` used an undefined `x`.

## [0.4.0]

### Changed

- **Formatting now waits until Claude has finished editing.** The `air` hook used to run
  after every edit, rewriting the file between Claude's edits. Claude then had to re-read
  it, and edits that targeted reformatted text could fail. Edited files are now noted and
  formatted when Claude finishes responding, before any `git` command it runs, and when
  the session ends. In a four-step editing task, formatting after each edit caused an
  extra read in 6 of 6 runs and a failed edit in one; the deferred hook caused neither.
- **Only files Claude edited are formatted.** The hook used to run `air format .`, which
  reformatted the whole project. `air.toml` exclusions still apply.
- **Quieter lint profile.** `config/agent.lintr` no longer runs `object_usage_linter`,
  which mostly reported data frame columns and functions defined in other files. On 30
  files from a real project this cut diagnostics from 242 to 1. The trade-off is that
  mistyped names, unused variables, and calls with wrong arguments are no longer
  reported. A project's own `.lintr` still always wins.
- **`/r-lsp-diagnose` is now a skill** rather than a legacy command file. It is run the
  same way, and Claude does not invoke it on its own.
- **Manifests** follow the current plugin reference. The version is set only in
  `plugin.json` (the marketplace entry had drifted to 0.2.0), and paths that repeated the
  default locations are gone.
- **Skill frontmatter** uses only supported fields: `dependencies` is now
  `compatibility`, and `version` is under `metadata`.
- The `r-languageserver` skill describes the new formatting and lint behavior.
- **Code examples no longer use `df`** as a data frame name. It shadows `stats::df()` and
  contradicted the naming advice in `designing-tidy-r-functions`, which now also says not
  to shadow built-in names.

### Fixed

- `/r-lsp-diagnose` told Claude to run the `--fix` script through `$CLAUDE_PLUGIN_ROOT`,
  which is not set in the Bash tool. The path is now filled in.
- A missing `air` no longer causes a hook error after every edit.

### Added

- **Tests**: `test-format-hook.sh` and `test-agent-lintr.sh`.

## [0.3.0]

### Added

- **Agent lint profile**: `config/agent.lintr` - a correctness-only linter set
  (object usage, missing packages, `== NA`, `T`/`F` symbols, and similar) applied
  automatically when the project has no `.lintr`/`.lintr.R` of its own. Style-severity
  lints are dropped: the `air` hook already fixes style after every edit, so they only
  added diagnostic noise to sessions. A project's own lintr config always wins.
- **LSP startup profile**: `config/agent.Rprofile`, delivered via `.lsp.json`
  `env.R_PROFILE_USER` - wires up the agent lint profile, sources the user's real
  `~/.Rprofile`, and disables the server's styler formatting capabilities (synchronous,
  blocks the event loop, and would fight the `air` hook). Anything your `~/.Rprofile`
  prints is discarded, since it would otherwise corrupt the LSP protocol stream. An
  error in it is not caught: a broken `~/.Rprofile` stops the language server from
  starting, the same way it stops any other R session.
- **LSP settings**: `.lsp.json` now enables `lint_cache` and a 15 s
  `diagnostics_cache_ttl`.
- **Version gate**: `lsp-test-harness.sh` (and therefore `/r-lsp-diagnose`) now
  fails with an actionable message on the languageserver < 0.3.17 + lintr >= 3.3.0
  pairing, which silently ignores `.lintr` files — including the agent lint profile
  (upstream languageserver #726). Also gates on lintr >= 3.3.0.
- **Tests**: `tests/diagnostics/test-agent-profile.sh` - regression tests for
  `agent.Rprofile` delivery, reproducing the callr child-process environment that hid
  the delivery bug below; plus version-gate tests for the harness using a fake-Rscript
  sandbox to simulate the broken version pairing.

### Changed

- **`r-languageserver` skill** updated for the tuned setup: documents the
  correctness-only diagnostics profile (treat every diagnostic as real; never chase
  style — the `air` hook owns formatting), warns that the format hook leaves the
  server one formatting pass behind disk (re-Read before trusting LSP line numbers
  after a reformat; the next edit resyncs), and steers symbol lookup toward per-file
  `documentSymbol` over `workspaceSymbol`, which the server returns unfiltered.

### Fixed

- The agent lint profile now actually reaches the subprocess where linting runs.
  languageserver lints in callr child processes, and callr rewrites `R_PROFILE_USER`
  there, so locating `agent.lintr` relative to that env var silently fell back to
  lintr's default (noisy) linters in real sessions. The profile now self-locates via
  `CLAUDE_PLUGIN_ROOT`, with `R_PROFILE_USER` as the fallback for non-Claude launches.
  Verified against live wire-tapped Claude Code sessions.

## [0.2.0]

### Added

- **Skill**: `r-languageserver` - Guidance for navigating R code with the language server: finding definitions, references, and call hierarchies, and running impact analysis before refactoring. Helps Claude discover and operate LSP functionality that the plugin alone did not surface, and directs it to prefer semantic LSP navigation over text search (which false-matches names in comments, strings, and docstrings) for symbol lookups.
- **Command**: `/r-lsp-diagnose` - Diagnose R language server connectivity and configuration issues and suggest fixes.
- **Script**: `lsp-test-harness.sh` - Diagnostic harness (invoked by `/r-lsp-diagnose`) that exercises core LSP functionality and reports issues as JSON; supports `--fix`.
- **Tests**: `tests/diagnostics/` - Deterministic tests for the shipped shell tooling, covering degraded environments (missing `jq`, `R`, `timeout`) that cannot be reproduced on a healthy machine. See `tests/diagnostics/README.md`.

### Fixed

- `lsp-test-harness.sh` no longer aborts before emitting JSON when `jq` is missing, when `CLAUDE_PROJECT_DIR` is unset (i.e. any invocation outside a Claude session), or on bash 3.2, which is what `/bin/bash` resolves to on macOS.
- `lsp-test-harness.sh` no longer reports "languageserver package not installed" on machines with no R at all, and no longer advises `install.packages()` where there is no R to run it in.
- The LSP startup check now falls back to `gtimeout`, or to no timeout, instead of reporting a spurious startup failure on macOS, which ships neither `timeout` nor `gtimeout`.
- `/r-lsp-diagnose` no longer runs `lsp-test-harness.sh --fix` unconditionally. The `` !`...` `` form expands before the model sees the prompt, so the "if user confirms" guard was prose the shell never read, and every invocation attempted CRAN installs.

## [0.1.2]

- Baseline release: R programming skills packaged as a Claude Code plugin with `air` formatting hook and `languageserver` LSP support.
