# What a Change Rebuilds

`targets` reruns a target when its command, its upstream values, or the code it tracks
changed. Refactoring a pipeline is safe only if you know which of those you touched.
Everything below was checked on toy pipelines with targets 1.12.1.

## What Triggers a Rebuild

| Change | Result |
|--------|--------|
| Edit the body of a function a command calls | The target reruns |
| Edit only comments or spacing in that function | Nothing reruns |
| Edit the command text of a target | The target reruns |
| Rename a target | It is a new target: it reruns, and so does everything that reads it |
| A target reruns but returns the same value | Its downstream targets are **skipped** |
| Add an upstream to a pattern's `map()` | Every branch gets a new name and reruns, and so does a target that reads the whole pattern, **even if every value is the same** |
| Edit a file read through a `format = "file"` target | That target reruns, then what reads it |
| Edit a file a command reads by a literal path, with no file target | **Nothing reruns** |
| Edit a function called as `pkg::fn()` in a command | **Nothing reruns** from that call |
| Edit an S7 method | **Nothing reruns** ([topic-s7-classes.md](topic-s7-classes.md)) |

The **Nothing reruns** rows are how a pipeline silently keeps old results. Give every input file a
`format = "file"` target, and call your own functions by bare name.

## `tar_outdated()` Lists More Than Will Rebuild

`tar_outdated()` lists a changed target **and everything downstream of it**. It cannot know
yet whether the changed target will return the same value. After `tar_make()`, downstream
targets whose inputs came back identical are skipped.

```r
# f() edited from `x + 2` to `5 - 2`: same value for a(), different code.
targets::tar_outdated()
#> "a" "b"          both listed
targets::tar_make()
#> a completed, b skipped
```

So report two separate things: what *may* rebuild (`tar_outdated()`), and what *did*
(`tar_progress()` after the run). Never promise "only X reruns" from `tar_outdated()` alone.

## Keep Descriptive Metadata Away From Expensive Targets

A target near the start of the pipeline reaches almost everything. If it holds both what
the models use (variable names, roles, types) and what only reports use (labels, units,
descriptions), then fixing a typo in a label refits every model.

```r
# Every fit depends on the labels
targets::tar_target(variables, read_variables(variables_file)),
targets::tar_target(fit, fit_model(data, variables))

# Fits depend only on the fields they use
targets::tar_target(variables, read_variables(variables_file)),
targets::tar_target(roles, variables[, c("variable", "role")]),
targets::tar_target(fit, fit_model(data, roles)),
targets::tar_target(results_table, label_results(fit, variables))
```

What a label edit does to the fit:

| The fit reads | Result |
|---------------|--------|
| The whole metadata table | Reruns |
| A target with only the fields it uses | Skipped, but `tar_outdated()` lists it |
| A data column that carries the label as an attribute | Reruns: selecting the column keeps the attribute |
| The same column with the attribute removed in an upstream target | Skipped, but `tar_outdated()` lists it |
| A pattern whose slices contain the label | Each branch whose slice changed reruns **with a new seed**, so its random results change |

- To keep label edits out of `tar_outdated()` too, store the labels in their own file with
  their own `format = "file"` target that no model depends on.
- Split by what changes separately, such as structure and labels. Do not make one target
  per field.

## A Rename Changes Random Results

Each target's random seed comes from its **name**. Renaming a target gives it a new seed,
so a stochastic result changes even though no code did.

A dynamic branch's name is a hash of the upstream target's name and the content of the
slice it maps over. So two changes act differently:

- **Renaming the upstream target** renames every branch. Every branch gets a new seed and
  reruns.
- **Changing some of its values** renames only the branches whose slices changed. The others
  keep their names, seeds and stored results, even if their position moved.

```r
# Before: tar_target(p, 1:2), tar_target(b, p + runif(1), pattern = map(p))
# After:  the upstream is renamed to q, nothing else changes
#   -> both branches of b have new names, new seeds, and new values
# After:  p becomes c(1L, 3L)
#   -> the branch for 1 is skipped; the branch for 3 is new
```

Rules:

- Do not rename a target, or the upstream of a pattern, as a "pure refactor" of a pipeline
  with stochastic fits. Say that results will move, and why.
- Never write "all numbers unchanged" as the acceptance test of a rename.
- A setting stored in every slice (a constant column, a config inside each list element)
  reseeds every branch when it changes. Map over the narrowest stable target you can.

## Prove a Refactor Rebuilds Nothing

The proof is `tar_outdated()` on a built store. Comparing manifests shows *which definition*
changed, but it cannot prove that nothing rebuilds.

1. On the old code, with the store built, run `tar_outdated()`. It should be empty. If not,
   save the list: those targets were outdated before the refactor.
2. On the new code and the same store, run it again. Only targets on the saved list may
   appear. A target with `tar_cue("always")` is listed every time with everything downstream
   of it, so this check says nothing about those targets.
3. Compare the manifests, to find removed targets and to explain anything new on the list.

If there is no built store, say that the definitions match and that the rebuild was not
checked.

```r
# On the old code (for example on the base branch):
saveRDS(
  targets::tar_manifest(fields = NULL, drop_missing = FALSE),
  "/tmp/manifest_before.rds"
)

# On the new code:
before <- readRDS("/tmp/manifest_before.rds")
after <- targets::tar_manifest(fields = NULL, drop_missing = FALSE)

setdiff(before$name, after$name)   # targets removed or renamed
setdiff(after$name, before$name)   # targets added or renamed
shared <- intersect(before$name, after$name)
b <- before[match(shared, before$name), ]
a <- after[match(shared, after$name), ]
for (field in names(b)) {
  changed <- shared[!mapply(identical, b[[field]], a[[field]])]
  if (length(changed) > 0L) cat(field, "changed for:", changed, "\n")
}
```

Compare every field. A short list misses changes such as `tar_cue("always")`, which reruns
the target every time. `drop_missing = FALSE` keeps columns that are empty for all targets,
so both manifests have the same columns. Some fields, such as `description`, can change
without a rebuild.

The manifest does not show edits inside functions, or `tar_option_set(seed = )`, which
outdates every target. `tar_outdated()` shows both. Neither step builds anything. If the
project has several pipelines (`_targets.yaml`), do this for each one.

## `packages =` on One Target Replaces the Global List

```r
targets::tar_option_set(packages = c("dplyr", "parsnip", "bonsai"))
targets::tar_target(fit, fit_model(data), packages = "parsnip")
# fit's workers load parsnip only. dplyr and bonsai are NOT loaded for it.
```

The argument does not add to the global list. A model engine that needs an extension
package then fails only on a worker, far from the cause. Leave `packages` unset on a target
unless you repeat the whole list.

## Before a Long Run

1. `targets::tar_outdated()`: read the list. Is its size what you expect?
2. If a change you thought was small lists every model fit, stop and find out why before
   running. Usual causes: an edited shared function, a renamed target, a setting that
   reaches every branch.
3. State the expected rebuild in your report, separately from what actually reran.
