# S7 Classes and Generics in Pipelines

`targets` decides what to rebuild by reading function code and hashing other objects. S7
keeps some code where that process can't see it, so a pipeline can silently reuse old
results. For S7 itself, see the **s7-objects** skill.

The behavior below was checked with targets 1.12.1 and S7 1.0.1. It applies both to code
loaded with `tar_source()` and to packages tracked with `tar_option_set(imports = "mypkg")`,
except where noted.

## What Triggers a Rebuild

| Change | Targets that rebuild |
|--------|----------------------|
| Edit a plain function | Those that call it, directly or through other plain functions |
| Edit the body of an S7 **method** | **None** |
| Edit a helper called only by a method, validator, getter, setter, or constructor | **None** |
| Edit a class definition (properties, validator) | All that use the class or an object of it |
| `imports`: bump the package version | All that use one of its S7 classes or objects |
| `imports`: reinstall the same source and version with `R CMD INSTALL` | None |
| `tar_source()`: any edit, even a comment, to a file that defines a class with a validator, getter, setter, or constructor | All that use the class or an object of it |
| Edit a function called as `mypkg::fn()` in a command | **None** from that call |

## Method Edits Don't Rebuild Targets

The body of an S7 generic is just `S7_dispatch()`. Methods are stored in a registry that
`targets` does not read, so fixing a bug in a method leaves every target that calls the
generic up to date with the old result.

Put logic that a target's value depends on in plain functions, and branch on the class:

```r
# Edits to the method are not tracked
method(fit_model, TreeSpec) <- function(spec) {
  # fitting code
}

# Edits to fit_model(), fit_tree(), and fit_linear() are all tracked
fit_model <- function(spec) {
  if (S7::S7_inherits(spec, TreeSpec)) {
    fit_tree(spec)
  } else if (S7::S7_inherits(spec, LinearSpec)) {
    fit_linear(spec)
  } else {
    cli::cli_abort("{.arg spec} must be a {.cls TreeSpec} or {.cls LinearSpec}.")
  }
}
```

Check the most specific class first, because `S7_inherits()` is also `TRUE` for child
classes. With the same name and arguments, no calling code has to change. Moving the logic
to a helper that the *method* calls is not enough, because the method is still the only
thing that refers to it.

S7 generics are fine for anything that doesn't affect a target's value, such as printing.

If a method can't be moved yet, then after editing it, reinstall the package, mark the
targets that use it with `targets::tar_invalidate()`, and run `tar_make()`.

### Test that edits are tracked

```r
test_that("editing the fitting code outdates the target that calls it", {
  targets::tar_dir({
    write_code <- function(increment) {
      writeLines(
        c(
          sprintf("fit_tree <- function(x) x + %s", increment),
          "fit_model <- function(x) fit_tree(x)"
        ),
        "functions.R"
      )
    }
    write_code(1)
    targets::tar_script({
      source("functions.R")
      list(targets::tar_target(fit, fit_model(1)))
    })
    targets::tar_make(reporter = "silent")
    expect_length(targets::tar_outdated(reporter = "silent"), 0)

    write_code(2)
    expect_equal(targets::tar_outdated(reporter = "silent"), "fit")
  })
})
```

To check a package tracked with `imports`, use the same steps on a copy of it: install the
copy in a temporary library, run a small pipeline, edit the fitting code, reinstall at the
same version, and check `tar_outdated()`. A version bump would hide the problem by
rebuilding the target anyway. Run the test against the method-based code first to confirm
that it fails there.

Keep the default `callr_function`. With `callr_function = NULL`, `tar_outdated()` misses
the edit.

## Version Bumps Rebuild S7 Targets

This applies to packages listed in `imports`. Functions are compared as text, but an S7
class is serialized, and that includes its package's name and version. A version bump with
no code change therefore rebuilds every target that uses one of the package's classes,
including through a function that calls `S7_inherits(x, TreeSpec)`. The rebuilt S7 objects
have new hashes, so targets that use them rebuild too. This stops at a target whose value
comes out the same, such as a number.

- Bump the version of a package with S7 classes when you want the rebuild, not partway
  through a long analysis.
- Run `targets::tar_outdated()` before a long `tar_make()`, and tell the user how many
  targets will rebuild. Method edits won't appear in the list.
- Packages without S7 classes can be bumped freely.

`tar_source()` has a similar effect one file at a time. It keeps source text, so the
functions in a class definition carry the text of their whole file. Keep class definitions
in a file of their own, so that other edits don't rebuild everything.

## Comparing Objects From Two Stores

Each stored S7 object has its own copy of its class, held in an environment, and
`identical()` compares environments by address. It is therefore always `FALSE` for objects
read from two stores, or read twice from one. `all.equal()` can be `TRUE` when the objects
differ. Copy both `plain_value()` and `same_object()` from the
[testing-s7-objects skill](../testing-s7-objects/SKILL.md#comparing-objects)
to compare class names, underlying data, and properties, including S7 objects inside lists and other properties.

## Workers and `tar_source()`

With `crew` workers, S7 code loaded by `tar_source()` only partly works. Methods on your own
S7 generics reach the worker, but methods on S3 generics such as `format()` or `print()` do
not:

```
Found no format() method for class "Spec"
```

Put the S7 code in an installed package, call `S7::S7_on_load()` in its `.onLoad()`, and
list the package in `tar_option_set(packages = )`.

## Tracking a Package

- `packages = "mypkg"` attaches a package but tracks nothing in it. Add
  `imports = "mypkg"` to rebuild when its functions change.
- Call tracked functions without a prefix in commands: `fit_model(spec)`, not
  `mypkg::fit_model(spec)`.
- The pipeline runs the installed package, so reinstall after editing. `load_all()` does
  not reach it.
