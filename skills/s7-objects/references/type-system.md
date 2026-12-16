# S7 Type Classes

Use these as property types, parent classes, and method signatures.

## Contents

- Base types
- Unions
- S3 classes
- Special classes
- Matrices and arrays
- Choosing a type

## Base Types

| Class | R type |
|-------|--------|
| `class_logical` | `logical` |
| `class_integer` | `integer` |
| `class_double` | `double` |
| `class_complex` | `complex` |
| `class_character` | `character` |
| `class_raw` | `raw` |
| `class_list` | `list` |
| `class_expression` | `expression` |
| `class_name` | `name` (symbol) |
| `class_call` | `call` |
| `class_function` | `function` |
| `class_environment` | `environment` |

Using `class_environment` as a parent is experimental. Those objects change in place.

## Unions

| Class | Members |
|-------|---------|
| `class_numeric` | `class_integer`, `class_double` |
| `class_atomic` | logical, integer, double, complex, character, raw |
| `class_vector` | everything in `class_atomic`, plus `class_expression` and `class_list` |
| `class_language` | `class_name`, `class_call` |

Make your own with `|` or `new_union()`:

```r
optional_text <- NULL | class_character
number_or_text <- new_union(class_numeric, class_character)
```

- The default value comes from the first member. Put `NULL` first to default to `NULL`.
- Registering a method for a union registers it for each member.

## S3 Classes

| Class | S3 class |
|-------|----------|
| `class_data.frame` | `data.frame` (tibbles are accepted too) |
| `class_factor` | `factor` |
| `class_Date` | `Date` |
| `class_POSIXct`, `class_POSIXlt` | `POSIXct`, `POSIXlt` |
| `class_POSIXt` | either date-time class |
| `class_formula` | `formula` |

Wrap any other S3 class with `new_S3_class()`. As a property type it has no default value,
so calling the constructor without that argument fails with
`S3 class <lm> doesn't have a constructor`. Make it optional or give it a default:

```r
Fit := new_class(
  properties = list(
    model = NULL | new_S3_class("lm")
  )
)
```

To use an S3 class as a parent, `new_S3_class()` also needs a `constructor`.

## Special Classes

| Class | Use |
|-------|-----|
| `class_any` | Matches any value, as a property type or in a signature |
| `class_missing` | Matches an argument that was not supplied, in a signature |
| `NULL` | Matches `NULL`, in a union or a signature |

## Matrices and Arrays

There is no `class_matrix` or `class_array`. For a property, wrap the S3 class and quote
the default:

```r
Design := new_class(
  properties = list(
    x = new_property(new_S3_class("matrix"), default = quote(matrix(numeric(), 0, 0)))
  )
)
```

Generics dispatch on a matrix's base type. A method for `new_S3_class("matrix")` is never
chosen, so register it for `class_numeric` and check `is.matrix()`.

## Choosing a Type

| Need | Use |
|------|-----|
| Whole or decimal numbers | `class_numeric` |
| Only integers | `class_integer`, and pass `1L` |
| An optional value | `NULL \| class_character` |
| Another S7 class | The class itself: `list(bounds = Interval)` |
| A list of S7 objects | `class_list` with a property validator that checks each element |
| A class in a suggested package, or not yet defined | `new_external_class("pkg", "Class")` |
| Anything | `class_any` |
