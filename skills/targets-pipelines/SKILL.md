---
name: targets-pipelines
description: >
  Use when writing, changing or debugging a targets pipeline beyond the basics:
  branching, batching, custom target factories, refactoring without unwanted
  rebuilds, targets that write files, and reading failures. Symptoms: multiple
  similar targets, parameter sweeps, method comparisons, simulation studies;
  "will this change rebuild everything?"; results that moved after a rename;
  targets that don't rebuild after an edit (S7 method, pkg::fn(), an untracked
  file) or all rebuild after a package version bump; tar_make() "succeeds" with
  failed targets; old errors that keep reappearing. Covers: static branching
  (tar_map/tar_combine), dynamic branching (pattern argument), hybrid patterns,
  custom target factories, what triggers a rebuild, side effects and failures,
  S7 and rebuilds, pipeline debugging. Does NOT cover: basic targets usage, HPC
  deployment, package development workflows (see targetopia-packages.md).
compatibility: R>=4.3, targets>=1.9.0, tarchetypes>=0.12.0
---

# Complex targets Pipelines

This skill has two parts. **Rules** that keep a pipeline from silently reusing old results
or hiding a failure: read them before changing any pipeline. **Branching and factories**:
how to create many targets from one definition.

## Rules to Follow Every Time

Each rule was checked on targets 1.12.1. The topic file gives the evidence and examples.

1. **Look at what will rebuild before a long run.** Run `targets::tar_outdated()` and read
   the list. It lists everything downstream of a change, even targets that will be skipped
   because their input comes back identical, so report "may rebuild" and "did rebuild"
   separately. → [topic-rebuilds.md](topic-rebuilds.md)
2. **A rename is not a pure refactor.** A target's random seed comes from its name, and
   dynamic branch names come from what they map over. Renaming a target, or the upstream of
   a pattern, changes stochastic results. Never promise "numbers unchanged" after a rename.
   → [topic-rebuilds.md](topic-rebuilds.md)
3. **Prove "nothing rebuilds" with `tar_outdated()` on a built store.** Comparing every
   field of `tar_manifest()` before and after shows which definitions changed, but it misses
   edits inside functions and some global options. → [topic-rebuilds.md](topic-rebuilds.md)
4. **Three kinds of edit rebuild nothing:** a function called as `pkg::fn()` in a command,
   a file read by a literal path with no `format = "file"` target, and an S7 method. Call
   your own functions by bare name, give every input file a file target, and keep logic out
   of S7 methods. → [topic-rebuilds.md](topic-rebuilds.md),
   [topic-s7-classes.md](topic-s7-classes.md)
5. **Order comes from dependencies only, and a dependency can fail.** A target that
   publishes something takes every check that must pass first as an argument. Set
   `error = "stop"` on those checks, and have the publishing function refuse any that did
   not return `TRUE`. → [topic-side-effects-and-failures.md](topic-side-effects-and-failures.md)
6. **`tar_make()` can return normally with failed targets** (`error = "null"` or
   `"continue"`). After it, check `targets::tar_errored()`. Do not scan `tar_meta()$error`:
   it keeps the errors of targets the pipeline no longer defines.
   → [topic-side-effects-and-failures.md](topic-side-effects-and-failures.md)
7. **Validation is not execution.** `tar_validate()` and `tar_manifest()` pass on a command
   that reads a name that does not exist. Say which check you ran; only a build shows that
   the pieces connect. → [topic-side-effects-and-failures.md](topic-side-effects-and-failures.md)
8. **Target definitions are thin wiring.** Put logic in plain functions and test those.
   Do not write tests that a target exists, has a certain name, or has a certain command
   text; they break on every harmless refactor and catch nothing.
9. **Keep descriptive metadata out of the inputs to expensive targets.** Labels, units and
   display settings change often and affect no fit. Pass models a target that holds only
   the fields they use, and join labels in at the reporting step.
   → [topic-rebuilds.md](topic-rebuilds.md)

## Creating Many Targets

Branching creates multiple targets from a single definition. Choose your approach based on
when iterations are known and what naming you need.

### Quick Reference

| Task | Approach | Key Function/Pattern |
|------|----------|---------------------|
| Variants from known parameters | Static | `tarchetypes::tar_map()` |
| Aggregate static variants | Static | `tarchetypes::tar_combine()` |
| Runtime-determined iterations | Dynamic | `pattern = map(x)` |
| All combinations (cartesian) | Dynamic | `pattern = cross(x, y)` |
| Batched simulation reps | Dynamic | `tarchetypes::tar_rep()` |
| Static variants + batched reps | Hybrid | `tarchetypes::tar_map_rep()` |
| Branch over row groups | Dynamic | `tarchetypes::tar_group_by()` |
| Reusable multi-target pattern | Factory | Custom function + `tar_target_raw()` |

### Decision Tree

```
Need multiple similar targets?
│
├─ NO ──► Single target, or consider a target factory
│         for reusable patterns
│
└─ YES ─► Iterations known before tar_make()?
          │
          ├─ NO ──► DYNAMIC BRANCHING
          │         pattern = map() / cross()
          │         → topic-dynamic-branching.md
          │
          └─ YES ─► Need friendly target names in DAG?
                    │
                    ├─ YES ──► STATIC BRANCHING
                    │          tarchetypes::tar_map()
                    │          → topic-static-branching.md
                    │
                    └─ NO ───► Either works; prefer dynamic
                               for simplicity at scale

Additional decisions:

Static variants + many replications?
  └─► HYBRID: tarchetypes::tar_map_rep()
      → topic-hybrid-branching.md

Encapsulating a reusable multi-target pattern?
  └─► TARGET FACTORY: tar_target_raw()
      → topic-target-factories.md
```

### Approach Comparison

| Aspect | Static | Dynamic | Hybrid |
|--------|--------|---------|--------|
| When defined | Before `tar_make()` | During `tar_make()` | Both |
| Target names | Friendly (`analysis_bayesian`) | Hashed (`analysis_3a7f2b`) | Mixed |
| Scale | <1000 targets | 100k+ targets | Moderate |
| Validation | Full `tar_manifest()` | Must run to see branches | Partial |
| Use case | Method comparison | Simulations, file processing | Methods x replications |

## Static Branching Overview

Use `tarchetypes::tar_map()` when iterations are known at define-time and you want readable target names.

```r
values <- tibble::tibble(
  method = rlang::syms(c("analyze_bayesian", "analyze_freq")),
  method_name = c("bayesian", "freq")
)

tarchetypes::tar_map(
  values = values,
  names = "method_name",
  targets::tar_target(result, method(data)),
  targets::tar_target(summary, summarize_result(result))
)
# Creates: result_bayesian, result_freq, summary_bayesian, summary_freq
```

Aggregate with `tarchetypes::tar_combine()`:

```r
mapped <- tarchetypes::tar_map(
  unlist = FALSE,
  values = values,
  targets::tar_target(result, method(data))
)

tarchetypes::tar_combine(
  all_results,
  mapped[["result"]],
  command = dplyr::bind_rows(!!!.x, .id = "method")
)
```

**Key points:**
- Function names must be symbols: use `rlang::syms()`, not strings
- Use `unlist = FALSE` when you need `tar_combine()` afterward
- `!!!.x` splices the list of upstream results into the command

See [topic-static-branching.md](topic-static-branching.md) for details on `tar_eval()`, `tar_sub()`, and complex value construction.

## Dynamic Branching Overview

Use the `pattern` argument when branch count depends on data or you need massive scale.

```r
list(
  targets::tar_target(datasets, c("trial_A", "trial_B", "trial_C")),
  targets::tar_target(
    analysis,
    analyze_data(datasets),
    pattern = map(datasets)
  )
)
```

**Pattern types:**
- `map(x, y)` - parallel iteration (zip)
- `cross(x, y)` - cartesian product
- `slice(x, index = c(1, 3))` - specific elements
- `head(x, n = 5)` / `tail()` / `sample()` - subsets

**Critical:** Patterns reference *target names*, not R objects or expressions.

```r
# WRONG: Can't reference external objects
my_vec <- 1:5
targets::tar_target(x, process(my_vec), pattern = map(my_vec))

# CORRECT: Reference upstream target by name
list(
  targets::tar_target(params, 1:5),
  targets::tar_target(result, process(params), pattern = map(params))
)
```

**Branch names are hashes, and they leak.** Reading a whole `iteration = "list"` target
gives a list named by branch hash (`analysis_eaadb1c9...`), not by position or by the value
mapped over. `purrr::imap()` over it yields hashes. Use `unname()` and pair results with
their inputs through `purrr::map2()`, or return the input's label inside each branch's value.

See [topic-dynamic-branching.md](topic-dynamic-branching.md) for iteration modes, row grouping, and batching.

## Hybrid Patterns Overview

Combine static branching (for methods/variants) with dynamic branching (for replications):

```r
values <- tibble::tibble(
  method = rlang::syms(c("method_a", "method_b")),
  method_name = c("a", "b")
)

tarchetypes::tar_map_rep(
  name = sim_result,
  command = method(simulate_data()),
  values = values,
  names = "method_name",
  batches = 10,

  reps = 100
)
```

See [topic-hybrid-branching.md](topic-hybrid-branching.md) for complete patterns.

## Target Factories Overview

A target factory is a function that returns pre-configured target objects. Build them with
`tar_target_raw()`: names are strings, commands are quoted expressions.

```r
#' @param name String. Base name for the generated targets.
#' @param file_path String. Path to the input file.
#' @export
analyze_dataset <- function(name, file_path) {
  checkmate::assert_string(name, min.chars = 1L)
  checkmate::assert_string(file_path, min.chars = 1L)
  name_file <- paste0(name, "_file")
  name_data <- paste0(name, "_data")

  list(
    targets::tar_target_raw(name_file, file_path, format = "file"),
    targets::tar_target_raw(
      name_data,
      substitute(load_csv(FILE), env = list(FILE = as.symbol(name_file)))
    ),
    targets::tar_target_raw(
      name,
      substitute(analyze(DATA), env = list(DATA = as.symbol(name_data)))
    )
  )
}

analyze_dataset("trial_a", "data/trial_a.csv")
# Creates: trial_a_file, trial_a_data, trial_a
```

**Key points:**
- **Take target names as strings.** A factory that captures bare symbols with
  `substitute()` cannot be called from another factory without `eval()` or
  `rlang::inject()` tricks. Strings compose. Add a symbol-taking wrapper only for end users,
  as tarchetypes does (`tar_map_rep()` / `tar_map_rep_raw()`).
- **The emitted commands are the factory's output.** Editing a factory rebuilds a target
  only if the command, pattern or settings it emits change. Check with
  `tar_outdated()` and the manifest comparison in [topic-rebuilds.md](topic-rebuilds.md).
- **`!!` inside `tar_target()` is evaluated in the pipeline's environment, not in the
  function that calls it.** In a function, `tar_target(x, !!local_value)` looks for
  `local_value` among the globals. Use `tar_target_raw()` with `substitute()` or
  `rlang::expr()` to inject a local value.
- **One factory, not two copies.** If the same chain of targets is written by hand in one
  place and built by a factory in another, the two drift. Build both with the factory. If
  that renames targets, results move (rule 2): say so.

See [topic-target-factories.md](topic-target-factories.md) for metaprogramming patterns and validation.

## S7 Classes and Generics

`targets` does not see S7 methods. Editing a method's body rebuilds nothing, so targets that
call the generic keep their old results. Put logic that a target's value depends on in
plain functions that branch on `S7::S7_inherits()`.

Bumping the version of a package listed in `imports` rebuilds every target that uses one of
its S7 classes.

Read [topic-s7-classes.md](topic-s7-classes.md) before using S7 generics or objects in a
pipeline, or comparing S7 objects from two stores.

## Debugging and Troubleshooting

### Validation Commands

```r
# Check target definitions before running
targets::tar_manifest()
targets::tar_manifest(fields = c("name", "command", "pattern"))

# Visualize DAG (slow with many targets)
targets::tar_visnetwork(targets_only = TRUE)

# Test pattern logic without running pipeline
targets::tar_pattern(
  cross(method, map(dataset, seed)),
  method = 3,
  dataset = 5,
  seed = 10
)
```

### Common Errors

| Error | Cause | Fix |
|-------|-------|-----|
| "Target 'x' not found" in pattern | Pattern references non-existent target | Check spelling; ensure upstream target exists |
| "object 'x' not found" in command | External object in pattern | Create upstream target; patterns reference target names only |
| Strings not callable | Using `c("func_a", "func_b")` | Use `rlang::syms()` for function names |
| Can't selectively combine | Missing `unlist = FALSE` | Add to `tar_map()` when using `tar_combine()` |
| Cryptic target names | Dynamic branching default | Add metadata to output or use static branching |

### Identifying Failed Branches

```r
# Character vector of which targets failed in the latest tar_make()
failed <- targets::tar_errored()

# tar_meta() filtered on `error` alone also returns targets the pipeline no longer defines. 
targets::tar_meta(names = tidyselect::any_of(failed), fields = "error")

# Read specific branch by index
targets::tar_read(target_name, branches = 1)

# Inspect all branch metadata
targets::tar_branches(target_name)
```

### Debugging Strategies

1. **Start with `tar_manifest()`** - verify target count and commands before running. It
   does not show that the commands can run
2. **Test with subset** - use `pattern = head(x, n = 3)` for initial runs
3. **Include provenance** - add parameter values to branch outputs for traceability
4. **Check upstream first** - use `tar_read()` on dependencies before investigating branching
5. **Find the first failure** - with `error = "null"` or `"continue"` one failed target
   makes its downstream targets fail or return `NULL`. Fix the root, do not count errors
6. **Read the store, not the source** - `tar_read()` shows what a target actually holds.
   The code you are reading may not be the code that built it

## Common Mistakes

| Mistake | Problem | Fix |
|---------|---------|-----|
| `pattern = map(settings$col)` | Can't reference external objects | Create upstream target |
| `method = c("fn_a", "fn_b")` | Strings aren't callable | `rlang::syms(c("fn_a", "fn_b"))` |
| Manual `lapply` + aggregation | Reinventing batching | Use `tar_rep()` or `tar_map_rep()` |
| `tar_make()` without validation | Errors discovered late | `tar_manifest()` first, then `tar_outdated()` |
| Trusting `tar_make()`'s exit under `error = "null"` | Failed targets pass unnoticed | Check `tar_errored()` after it |
| Scanning `tar_meta()$error` | Retired targets' old errors reappear | Use `tar_errored()` |
| Renaming a target "with no other change" | New seed, new branch names, results move | Keep the name, or say results will move |
| `own_pkg::fn()` in a command | Edits to `fn()` rebuild nothing | Call it by bare name |
| One `metadata` or `config` target passed to every model | A label edit refits everything | Pass a target with only the fields the model uses |
| Path typed into a command | File edits rebuild nothing | `format = "file"` target for the path |
| `packages = "x"` on one target | Replaces the global list; engines missing on workers | Leave unset, or repeat the full list |
| Check and publish as unrelated targets | Publish can run before the check fails | Pass the check to the publishing target, which refuses it unless `TRUE` |
| `!!local` in `tar_target()` inside a function | Looked up among globals | `tar_target_raw()` + `substitute()` |
| `tar_make(names = matches("typo"))` | Builds nothing, no error | Check the pattern against `tar_manifest()$name` |
| Fitting logic in an S7 method | Edits don't rebuild targets | Use a plain function ([topic-s7-classes.md](topic-s7-classes.md)) |
| `expand_grid()` with `syms()` inside | `syms()` doesn't expand in grid | Apply `syms()` after grid creation |

## See Also

- **r-metaprogramming**: Expression manipulation for target factories
- **s7-objects**: Defining S7 classes, generics, and methods
- **tidy-evaluation**: Programming with data-masked functions
- [targetopia-packages.md](targetopia-packages.md): Package development workflows

## Reference Files

- [topic-static-branching.md](topic-static-branching.md) - Full static branching guide
- [topic-dynamic-branching.md](topic-dynamic-branching.md) - Full dynamic branching guide
- [topic-hybrid-branching.md](topic-hybrid-branching.md) - Dynamic within static patterns
- [topic-target-factories.md](topic-target-factories.md) - Custom factory functions
- [topic-rebuilds.md](topic-rebuilds.md) - What a change rebuilds, renames and seeds, proving a refactor rebuilds nothing
- [topic-side-effects-and-failures.md](topic-side-effects-and-failures.md) - File and publishing targets, failed targets, what each check proves
- [topic-s7-classes.md](topic-s7-classes.md) - S7 and what triggers a rebuild
- [references/tarchetypes-functions.md](references/tarchetypes-functions.md) - Function reference
- [references/pattern-composition.md](references/pattern-composition.md) - Pattern algebra
- [references/targets-utilities.md](references/targets-utilities.md) - Package author utilities
- [templates/static-branching.R](templates/static-branching.R) - Static branching code template
- [templates/target-factory.R](templates/target-factory.R) - Target factory code template
- [targetopia-packages.md](targetopia-packages.md) - Targetopia package development guide

## External Resources

- [targets documentation](https://docs.ropensci.org/targets)
- [tarchetypes package](https://docs.ropensci.org/tarchetypes)
- [targets manual: dynamic branching](https://books.ropensci.org/targets/dynamic.html)
- [targets manual: static branching](https://books.ropensci.org/targets/static.html)
