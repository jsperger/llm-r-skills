# Side Effects, Failures and What a Passing Check Proves

A pipeline that only computes values is easy to reason about. Trouble starts when a target
writes files, when a failure is allowed to pass, or when a check is taken to prove more
than it does. Everything below was checked on toy pipelines with targets 1.12.1.

## Order Comes From Dependencies Only

`targets` runs a target after the targets its command **names**. Nothing else orders work.
Two targets with no path between them can run in either order.

This matters for a target with a side effect: publishing a file, moving a link, sending a
result. If a check must pass first, the check must be an argument of that target.

A dependency alone is not enough. It makes `published` wait for `validated` to **finish**,
not to succeed: under `error = "null"` a failed check returns `NULL` and publishing goes
ahead. So also set `error = "stop"` on the check, and have the publishing function refuse
any check that is not `TRUE`.

```r
# WRONG: validate_export may run after publish, or fail after it.
targets::tar_target(validated, validate_export(export)),
targets::tar_target(published, publish(export, dir = "out"), format = "file")

# CORRECT: publish waits for validated, and writes nothing unless it passed.
# validate_export() returns TRUE or throws an error.
publish <- function(export, checks, dir) {
  if (!all(vapply(checks, isTRUE, logical(1)))) {
    stop("Not publishing: a check did not pass.")
  }
  path <- file.path(dir, "export.csv")
  write.csv(export, path, row.names = FALSE)
  path
}

targets::tar_target(validated, validate_export(export), error = "stop"),
targets::tar_target(
  published,
  publish(export, checks = list(validated), dir = "out"),
  format = "file"
)
```

Inside the side-effect function, order the steps so a failure leaves the old state:
refuse failed checks, write to a new place, check it, and only then switch what readers
see. Clean up last.

## Files

- **Inputs.** Give every input file a `format = "file"` target that returns its path, and
  read the file from that target. A path typed into a command is not tracked.
- **Outputs.** A target that writes files returns their paths and has `format = "file"`.
  If someone deletes or changes the file, the target is outdated and is rebuilt.
- **Same contents, new path.** When only the path changes, the file target reruns and its
  downstream targets are skipped.
- **Links.** A path through a symbolic link is followed on every read. If something can
  repoint the link while a pipeline runs, one build can read two versions. Resolve the link
  once, when the pipeline is defined, and use the real path in the commands:

```r
# In _targets.R, before the target list:
input_dir <- as.character(fs::path_real("data/current"))  # resolved once

targets::tar_target_raw(
  "raw_file",
  substitute(file.path(DIR, "raw.csv"), list(DIR = input_dir)),
  format = "file"
)
```

## Failures Under `error = "null"` or `"continue"`

With `tar_option_set(error = "null")` or `"continue"` the pipeline keeps going after a
target fails, and **`tar_make()` returns normally.** A script that only checks whether
`tar_make()` threw reports success on a broken build.

```r
targets::tar_make()
failed <- targets::tar_errored()
if (length(failed) > 0L) {
  print(targets::tar_meta(names = tidyselect::any_of(failed), fields = "error"))
  stop("Targets failed: ", toString(failed))
}
```

Rules:

- Take the failures of a build from `tar_errored()`. It reports the latest `tar_make()` only.
- Do **not** scan `tar_meta()$error` for failures. A store keeps the metadata of targets
  the pipeline no longer defines, with their old errors, so that scan fails forever.
  For the same reason, old warnings in `tar_meta()` are not this run's warnings.
- A failed target is outdated and reruns in every later `tar_make()`.
- Under `"null"` a failed target stores `NULL`, and its downstream targets run on that
  `NULL`. Under `"continue"` they fail too ("could not load dependency"). Either way one
  root cause shows up as many errors: find the first failure, do not count rows.
- Under `"null"`, code that reads results (a report, a summary) must stop on a `NULL`
  input, not describe it as "no data".

## A `names =` Selection That Matches Nothing Succeeds

```r
targets::tar_make(names = tidyselect::matches("typo"))
# builds nothing, no error
```

When a script takes a target pattern from a user, check it first:

```r
all_names <- targets::tar_manifest(fields = "name")$name
if (!any(grepl(pattern, all_names, perl = TRUE))) {
  stop("No target matches ", pattern)
}
```

## What Each Check Proves

| Check | Proves | Does not prove |
|-------|--------|----------------|
| `tar_validate()` | The target list is well formed | That commands can run. A command that reads an undefined name still validates |
| `tar_manifest()` | Names, commands and patterns are what you intended | That anything runs |
| `tar_outdated()` | What may rebuild | What will rebuild, or that it succeeds |
| `tar_make()` on a small test pipeline | The pieces connect and run | That values are right |
| Unit tests of the functions | The functions are right | That the pipeline wires them correctly |

Say which of these you ran. "It validates" is not "it works".

## Other Facts Worth Knowing

- **One run per store.** A second `tar_make()` on a store another process is building stops
  with an error. Do not work around it.
- **Printed output is not a record.** What a target prints goes to a worker's log, covers
  only targets that ran this time, and cannot be read by a later target. Return anything a
  reader needs as part of the target's value.
- **Define time or run time.** Code at the top level of `_targets.R` runs every time the
  pipeline is inspected (`tar_manifest()`, `tar_outdated()`), not only when it builds.
  Keep it cheap and free of side effects. For a check that only matters during a build,
  use `if (targets::tar_active()) { ... }`.
- **Never destroy a store you did not resolve.** Before `tar_destroy()` or `tar_delete()`,
  print `targets::tar_config_get("store")` and confirm it is the one you mean.
