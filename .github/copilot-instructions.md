# Copilot instructions

[AGENTS.md](../AGENTS.md) is the source of truth for this repository: structure,
commands, code rules, and invariants. Read it first, and change rules there, not here.

This file remains for Copilot features that do not read `AGENTS.md`. The minimum:

- Run `make ci-test` before every commit.
- Wrap returned errors with `%w`, write results to stdout and diagnostics to stderr, and keep command state local to each invocation.
- Use only the standard `testing` package, and avoid new dependencies without a concrete need.
