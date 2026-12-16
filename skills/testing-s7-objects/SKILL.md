---
name: testing-s7-objects
description: >
  Use when writing testthat tests for R S7 classes, validators, or methods,
  comparing nested S7 objects or targets outputs, or debugging identical(),
  all.equal(), or expect_equal() after serialization.
compatibility: R>=4.3, S7>=1.0.0, testthat>=3.0.0
---

# Testing S7 Objects

Use testthat edition 3 because edition 2 can report equal S7 objects even when
their properties differ.

## Validation and dispatch

These tests use the [Interval class](../s7-objects/SKILL.md#classes) and assume
S7 and testthat are attached. Keep other inputs valid so each failure exercises
one rule. Match the condition class to catch unexpected errors from the validator.

```r
test_that("each endpoint must be a single non-missing value", {
  for (bad in list(numeric(), c(1, 2), NA_real_)) {
    expect_error(Interval(start = bad, end = 3), class = "S7_error_validation_failed")
  }
})

test_that("bounds may coincide but cannot cross", {
  x <- Interval(start = 1, end = 1)
  expect_error(x@end <- 0, class = "S7_error_validation_failed")
  expect_equal(x@end, 1)
  expect_error(Interval(start = 3, end = 1), class = "S7_error_validation_failed")
})
```

Exercise methods through the generic so the test covers dispatch. For an unsupported
signature on an S7 generic, expect `S7_error_method_not_found`.

## Comparing Objects

Since S7 1.0, each object holds a reference to its class, stored as an environment. Objects
saved separately each get their own copy when read back, so `identical()` is `FALSE` even
when everything in them matches. `ignore.environment = TRUE` doesn't help.

| Check | Result for S7 objects |
|-------|-----------------------|
| `identical(a, b)` | `FALSE` if they were read from different files, or one file read twice |
| `all.equal(a, b)` | `TRUE` even when property values differ. Don't use it |
| `identical(props(a), props(b))` | Wrong if a property is an S7 object, or if the class extends a base type or S3 class, whose data isn't a property |
| `testthat::expect_equal(a, b)` | Compares property values, including nested S7 objects |

`expect_equal()` has one gap. For reloaded objects whose class extends `class_character` or
`class_logical`, it stops with ``Can't find method for generic `==(e1, e2)` ``. Use
`same_object()`, below, for those.

```r
test_that("serialization preserves both endpoints", {
  original <- Interval(start = 1, end = 3)
  restored <- unserialize(serialize(original, NULL))
  expect_equal(restored, original)
  expect_equal(restored@end, 3)
})
```

Outside tests, compare the class names, properties, and underlying data, and repeat for S7
objects inside them:

```r
plain_value <- function(x) {
  if (S7_inherits(x)) {
    has_data <- !typeof(x) %in% c("object", "S4")
    list(
      class = class(x),
      props = lapply(props(x), plain_value),
      data = if (has_data) plain_value(S7_data(x))
    )
  } else if (is.list(x)) {
    list(attributes = attributes(x), values = lapply(unclass(x), plain_value))
  } else {
    x
  }
}

same_object <- function(a, b) identical(plain_value(a), plain_value(b))
```

For functions and environments, test the behavior or state you care about separately.

Test a comparison like this with `unserialize(serialize(x, NULL))`. Two names for the same
object in memory pass any check.
