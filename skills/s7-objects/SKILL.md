---
name: s7-objects
description: >
  Use when defining or changing R classes, generics, or methods with S7, using
  S7 in a package, or updating S7 code written before version 1.0. Triggers:
  new_class, new_generic, new_property, method<-, S7_dispatch, super, convert,
  S7_inherits, @ on an S7 object, methods_register, "Can't find method for",
  "object properties are invalid", or S7 objects that fail identical() after
  being saved and reloaded. Not for S3, S4, or R6 classes. For S7 in targets
  pipelines, also see targets-pipelines.
compatibility: R>=4.3, S7>=1.0.0
---

# S7 Classes, Generics, and Methods

S7 is its own object system. Classes and generics are ordinary R objects, so they are
passed around unquoted: `S7_inherits(x, Interval)`, not `inherits(x, "Interval")`.

## S7 Is Not S3 or S4

| Task | S7 | Not |
|------|----|-----|
| Define a class | `Pet := new_class(properties = list(...))` | `structure(class = )`, `setClass()` |
| Create an object | `Pet(name = "Rex")` | `new("Pet", ...)` |
| Read or set a property | `x@name`, `x@name <- "Max"` | `x$name`, `slot(x, "name")` |
| Define a generic | `speak := new_generic("x")` | `UseMethod()`, `setGeneric()` |
| Register a method | `method(speak, Pet) <- function(x) ...` | `speak.Pet <- `, `setMethod()` |
| Call the parent's method | `speak(super(x, to = Pet))` | `NextMethod()`, `callNextMethod()` |
| Test the class | `S7_inherits(x, Pet)` | `is(x, "Pet")` |
| Re-check an object | `validate(x)` (automatic on create and set) | `validObject()` |

`@` on an S7 object checks types and can run getters, setters, and validators. It is not
S4 slot access.

## What Changed in S7 1.0

Check `packageVersion("S7")` and the version in `DESCRIPTION`. Code written for 0.2.x
mostly still runs, but these have better replacements or behave differently:

| Before 1.0 | 1.0 and later |
|------------|---------------|
| `Pet <- new_class("Pet", ...)` | `Pet := new_class(...)` also works and takes the name from the left side |
| `methods_register()` in `.onLoad()` | `S7_on_load()`, plus `S7_on_unload()` and `S7_on_build()` |
| A subclass of a class with a custom constructor needs its own constructor | The default one forwards `...` to the parent. New properties come after `...`, so name them |
| No way to refer to a class not yet defined or in a suggested package | `new_external_class("pkg", "Class")` |
| Hand-written getters and setters to deprecate a name | `deprecated_property()`, `deprecated_class()`, `deprecated_generic()` |
| Matching the text of validation errors | Condition class `S7_error_validation_failed` |
| `new_object(.parent = )`, `set_props(object = )` | First arguments are now `_parent` and `_object`. Pass them by position |
| Reading `attr(x, "S7_class")` | `S7_class(x)` |
| `convert()` between sibling classes or up to an abstract class | Both are errors. Siblings need an explicit `convert()` method |
| `identical()` on objects read from separate files | Always `FALSE`. See [Comparing Objects](#comparing-objects) |

Property names can't start with `_`. Names such as `names`, `dim`, and `class` are now allowed.

**`:=` or `<-`?** The two forms are equivalent, so match the project. `:=` is the style in
S7's own documentation and keeps the two names from drifting apart. However, the R
language server (0.3.22) does not index names defined with `:=`, so go-to-definition and
document symbols miss them. Use text search for those.

## Classes

```r
Interval := new_class(
  properties = list(
    start = class_double,
    end = class_double
  ),
  validator = function(self) {
    if (length(self@start) != 1 || length(self@end) != 1) {
      "@start and @end must be length 1"
    } else if (self@end < self@start) {
      sprintf("@end (%s) must be >= @start (%s)", self@end, self@start)
    }
  }
)

x <- Interval(start = 1, end = 3)

LabelledInterval := new_class(
  parent = Interval,
  properties = list(label = class_character)
)
```

- The class object is the constructor. Call it with named arguments.
- Inheritance is from a single parent, which must be defined first. Use `abstract = TRUE`
  for a parent that should never be instantiated.
- Inside a package, `package` is filled in automatically, and `class(x)` starts with
  `"mypkg::Interval"`. Don't compare against the unprefixed name.
- A validator returns `NULL` or a character vector of problems.
- Types are strict: `class_double` rejects `1L`, and `class_integer` rejects `1`. Use
  `class_numeric` to accept both.

### Changing several properties

Every `@<-` revalidates the object, so changing one property at a time can fail at an
invalid intermediate step. Set them together:

```r
props(x) <- list(start = 10, end = 12)
y <- set_props(x, start = 0, end = 1)
```

## Properties

See [references/type-system.md](references/type-system.md) for the type classes, unions,
and S3 classes you can use as property types.

```r
positive_number <- new_property(
  class_double,
  validator = function(value) {
    if (length(value) != 1 || value <= 0) "must be a single positive number"
  },
  default = 1
)

Job := new_class(
  properties = list(
    id = new_property(class_character, default = quote(stop("@id is required"))),
    created = new_property(class_POSIXct, default = quote(Sys.time())),
    weight = positive_number,
    note = NULL | class_character
  )
)
```

- **Validator messages** leave out the property name. S7 adds it.
- **Required**: a quoted `stop()` as the default.
- **Computed when the object is created**: quote the default. Also quote any default that
  isn't a scalar or an empty vector, such as `quote(c(a = 1))`. S7 warns if you don't, and
  will make it an error.
- **Optional**: put `NULL` first. A union's default comes from its first member, so
  `class_character | NULL` defaults to `character(0)`, and adding `default = NULL` doesn't
  change that.

### Computed properties

A getter alone makes a read-only property. Its return value is not type-checked. Adding a
setter makes it writable, and also adds it to the constructor, which calls the setter with
an empty value when the argument is omitted. The setter must handle that case:

```r
Interval2 := new_class(
  properties = list(
    start = class_double,
    end = class_double,
    width = new_property(
      class_double,
      getter = function(self) self@end - self@start,
      setter = function(self, value) {
        if (length(value) == 0) {
          return(self)
        }
        self@end <- self@start + value
        self
      }
    )
  )
)

Interval2(start = 1, end = 3)@width
```

Without the `length(value) == 0` check, `Interval2(start = 1, end = 3)` silently sets
`@end` to `numeric(0)`. The class validator runs once, after the setter returns, so a
setter can change several properties.

### A class that refers to itself

Use `new_external_class()` with your own package's name. Inside a package you can leave
out `package`, as usual:

```r
Person := new_class(
  package = "mypkg",
  properties = list(
    name = class_character,
    parent = NULL | new_external_class("mypkg", "Person")
  )
)
```

The same approach works for two classes that refer to each other.

## Constructors

Write one only when the arguments differ from the properties. It must end with
`new_object()`, whose first argument is an instance of the parent, or `S7_object()` if
there is no parent:

```r
Span := new_class(
  properties = list(low = class_numeric, high = class_numeric),
  constructor = function(x) {
    new_object(S7_object(), low = min(x), high = max(x))
  }
)

NamedSpan := new_class(Span, properties = list(label = class_character))

NamedSpan(c(4, 1, 9), label = "a")
```

## Generics and Methods

```r
to_label := new_generic("x")

method(to_label, Interval) <- function(x) {
  sprintf("[%s, %s]", x@start, x@end)
}

method(to_label, LabelledInterval) <- function(x) {
  paste0(x@label, ": ", to_label(super(x, to = Interval)))
}
```

- Leave `...` out of methods unless they pass it on. Misspelled arguments then fail instead
  of being ignored.
- To add arguments to a generic, supply a function that calls `S7_dispatch()`. Put optional
  ones after `...`. Methods must use the same defaults.

  ```r
  rescale := new_generic("x", function(x, ..., digits = 2) {
    S7_dispatch()
  })
  ```

- Multiple dispatch: `new_generic(c("x", "y"))`, then `method(f, list(A, B)) <- ...`.
  `class_any` matches anything and `class_missing` matches an omitted argument.
- `method(f, A) <- NULL` removes a method.
- To see what is registered or chosen: `S7_methods(f)`, `S7_methods(class = A)`,
  `method_explain(f, A)`.

### Methods for S3 generics

Register on the generic directly. This covers `print`, `format`, `length`, `$`, and
operators. Keep the generic's own arguments, including `...`:

```r
method(print, Interval) <- function(x, ...) {
  cat("<Interval> ", format(x), "\n", sep = "")
  invisible(x)
}

method(format, Interval) <- function(x, ...) to_label(x)

method(`+`, list(Interval, class_double)) <- function(e1, e2) {
  Interval(start = e1@start + e2, end = e1@end + e2)
}
```

**`super()` does not work in these methods.** Only S7 generics understand it. With an S3
generic such as `format()`, the method calls itself until R runs out of stack. Use one of
these instead:

- `format(convert(x, to = Parent))` when the parent is a concrete S7 class.
- `format(S7_data(x))` when the class extends a base type or S3 class.

### convert()

`convert(x, to = Parent)` drops the subclass and its extra properties.
`convert(x, to = Child, label = "a")` goes the other way, with values for the new
properties. `convert_lazy()` leaves `x` alone if it already inherits from `to`. For
anything else, register a method:

```r
method(convert, list(Span, Interval)) <- function(from, to) {
  Interval(start = from@low, end = from@high)
}
```

## Using S7 in a Package

Put `S7` in `Imports`, import all of it, and create `R/zzz.R`:

```r
#' @import S7
NULL

.onLoad <- function(...) {
  S7::S7_on_load()
}

.onUnload <- function(...) {
  S7::S7_on_unload()
}

S7::S7_on_build()
```

- **`S7_on_build()` goes at the top level**, not inside `.onLoad()`, and after every method
  registration. `zzz.R` is collated last by default.
- **Define `.onLoad()` once.** A second definition in another file silently replaces the
  first, and your methods stop being registered.
- **`:=` conflicts.** If you import all of rlang or data.table, leave theirs out:
  `#' @import rlang, except = ":="`. S7's version still works for the others.
- **First use of S7 in a package.** `devtools::document()` fails with
  `could not find function "new_class"` (or `":="`) until `NAMESPACE` contains
  `import(S7)`. Add the line by hand once.
- **File order.** Parents come before children, and classes and generics before their
  methods. Use `#' @include interval.R` when the alphabetical order is wrong.
- **Exports.** Use `#' @export` above the class or generic. roxygen2 8.1 also documents
  definitions that use `:=`. Export classes users construct and generics users call. Methods need no
  `@export` or `S3method()` entry.
- **Re-document after changing properties**, since constructor arguments change too.

For classes and generics from a package in `Suggests`, use the external forms. The methods
are registered when that package loads:

```r
TheirClass <- new_external_class("otherpkg", "TheirClass")
method(to_label, TheirClass) <- function(x) "from otherpkg"

their_generic <- new_external_generic("otherpkg", "their_generic", "x")
method(their_generic, Interval) <- function(x) to_label(x)
```

### Changing an exported class or generic

Stored objects keep the class they were created with, and other packages may have
subclassed yours, so deprecate names rather than replacing them:

```r
Range2 := new_class(
  properties = list(
    lower = class_double,
    deprecated_property("start", new = "lower", when = "1.2.0")
  )
)
```

`Range2(start = 1)` and `x@start` still work, with a warning. Change the class's own
validators, getters, and methods to the new name. `deprecated_class()` and
`deprecated_generic()` do the same for classes and generics. See
`vignette("evolution", package = "S7")` before removing or moving anything.

Objects saved before a rename still have only the old property, so `old@lower` fails with
`Property not found`. Rebuild them: `Range2(lower = old@start)`.

## Comparing Objects

Since 1.0, each object holds a reference to its class, stored as an environment. Objects
saved separately each get their own copy when read back, so `identical()` is `FALSE` even
when everything in them matches. `ignore.environment = TRUE` doesn't help.

| Check | Result for S7 objects |
|-------|-----------------------|
| `identical(a, b)` | `FALSE` if they were read from different files, or one file read twice |
| `all.equal(a, b)` | `TRUE` even when property values differ. Don't use it |
| `identical(props(a), props(b))` | Wrong if a property is an S7 object, or if the class extends a base type or S3 class, whose data isn't a property |
| `testthat::expect_equal(a, b)` | Right, including nested S7 objects. Use this in tests |

`expect_equal()` has one gap. For reloaded objects whose class extends `class_character` or
`class_logical`, it stops with ``Can't find method for generic `==(e1, e2)` ``. Use
`same_object()`, below, for those.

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

Functions and environments stored in properties still count as different after being
reloaded. Leave those properties out of the comparison.

Test a comparison like this with `unserialize(serialize(x, NULL))`. Two names for the same
object in memory pass any check.

## Testing

```r
test_that("Interval rejects reversed bounds", {
  expect_error(
    Interval(start = 3, end = 1),
    class = "S7_error_validation_failed"
  )
})
```

A call with no matching method signals `S7_error_method_not_found`.

## Common Mistakes

| Mistake | Fix |
|---------|-----|
| `class_character \| NULL` for an optional property | `NULL \| class_character` |
| A setter that ignores the empty constructor default | Return `self` when `length(value) == 0` |
| `super()` inside a `print` or `format` method | `convert()` or `S7_data()` |
| `sprintf("%i", self@start)` in a validator | `%s`, since `%i` fails on values like 1.5 |
| Positional arguments to a subclass whose parent has a custom constructor | Name the new properties |
| `class(x) == "Interval"` in package code | `S7_inherits(x, Interval)` |
| `identical()` or `all.equal()` on whole objects | See [Comparing Objects](#comparing-objects) |
| Extending `class_data.frame` for use with dplyr | Store the data frame in a property. dplyr verbs fail on the subclass |
| `attr(x, "start") <- 3` | `x@start <- 3`, which validates |

## See Also

- [references/type-system.md](references/type-system.md): type classes, unions, S3 classes
- **targets-pipelines**: why edits to S7 methods don't rebuild targets
- **designing-tidy-r-functions**: naming and argument order
- `vignette(package = "S7")`: `classes-objects`, `generics-methods`, `packages`,
  `compatibility` (S3 and S4), `evolution`
