# r-skills

Claude Code plugin providing skills for R programming. Complementary to [Posit skills](https://github.com/posit-dev/skills) and [tidymodels skills](https://github.com/tidymodels/skills). 

[TOC]

## Key Features
- Adds R language server support
- Hooks for automatic formatting using `air`
- Tested to be style guide agnostic. The plugin is style guide agnostic and tested against example `CLAUDE.md` files with instructions to follow the tidyverse and Google's R style guide. 


## Installation

### Via Marketplace (recommended)

```
/plugin marketplace add jsperger/llm-r-skills
/plugin install r-skills@r-skills
```

### Local Development

```bash
claude --plugin-dir /path/to/r-skills
```

### Dependencies

For full functionality, the following are required:

- [languageserver](https://github.com/REditorSupport/languageserver) - R package for LSP support
- [jq](https://jqlang.org/download/) - JSON processor, used by `/r-lsp-diagnose`
- [air](https://github.com/posit-dev/air) - R code formatter

## Using the plugin effectively

- **Formatting is automatic.** When Claude finishes responding, a hook runs `air format`
  on the R files it edited, and only those. The same happens before any `git` command
  Claude runs, so commits are formatted too. Never ask Claude to fix style or
  formatting.
- **Only a few linters run by default.** In a project with no `.lintr`/`.lintr.R`, the
  language server uses the plugin's short list
  ([`config/agent.lintr`](config/agent.lintr)), which covers things like missing packages
  and `== NA` comparisons. Style, undefined names, and unused variables are not reported.
  If your project ships its own `.lintr`, it always wins, and Claude sees exactly the
  lints your CI sees.
- **Something not working?** Run `/r-lsp-diagnose`. It checks the toolchain end to
  end, including the languageserver/lintr version combination that silently disables
  `.lintr` files.

## Report strange LLM behavior

Seen an LLM do something odd or wrong while writing R code?
[Report it](https://github.com/jsperger/llm-r-skills/issues/new?template=llm-behavior.yml),
even if you weren't using this plugin or don't have a fix in mind. See
[issue #7](https://github.com/jsperger/llm-r-skills/issues/7) for an example.

## Skills

### [designing-tidy-r-functions](skills/designing-tidy-r-functions)
Guidelines for designing user-friendly R function APIs, covering naming conventions, argument ordering, and output stability.

### [ggplot2](skills/ggplot2)
ggplot2 4.0+ features including S7 migration, theme defaults, and new scale/position aesthetics.

### [hardhat](skills/hardhat)
Infrastructure for building `tidymodels`-compatible modeling packages using `mold()` and `forge()`.

### [metaprogramming](skills/metaprogramming)
Techniques for manipulating R expressions using `rlang`: defuse-and-inject pattern, quosures, and symbol construction.

### [r-languageserver](skills/r-languageserver)
Using the R language server to navigate code: find definitions and references, understand call hierarchies, and run impact analysis before refactoring. Helps Claude discover LSP functionality the plugin alone did not surface.

### [rlang-conditions](skills/rlang-conditions)
Error handling with `rlang` and `cli`: formatted output, error chaining, and input validation.

### [s7-objects](skills/s7-objects)
Defining classes, generics, and methods with S7 1.0 or later, including package setup, computed properties, validation, and replacing pre-1.0 patterns.

### [targets-pipelines](skills/targets-pipelines)
Complex `targets` patterns: static branching, dynamic branching, hybrid patterns, and custom target factories. Also covers which S7 changes do and don't rebuild targets.

### [testing-s7-objects](skills/testing-s7-objects)
Testing S7 validation and dispatch with testthat edition 3 and comparing nested or reloaded objects.

### [tidy-evaluation](skills/tidy-evaluation)
Programming patterns for data-masked functions in the tidyverse using `{{}}` and managing variable ambiguity.

### [tidymodels-overview](skills/tidymodels-overview)
Overview of the tidymodels ecosystem for machine learning in R. 

### [r-lsp-diagnose](skills/r-lsp-diagnose)
Diagnose R language server connectivity and configuration, and suggest fixes. Run it yourself with `/r-lsp-diagnose`; Claude does not invoke it on its own. Runs `scripts/lsp-test-harness.sh`, which exercises core LSP functionality and reports results as JSON (pass `--fix` to attempt repairs).
