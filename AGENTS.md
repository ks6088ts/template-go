# AGENTS.md

Instructions for AI coding agents and a short orientation for people. This file
is the source of truth for rules; details live in [docs/](docs/).

## Purpose

`template-go` is a GitHub template for small Go CLIs. Optimize for reuse: few
dependencies, stable and widely used tools, and one obvious way to do each task.

## Map

| Path | Role |
|---|---|
| `main.go` | exit status only; calls `cmd.Execute` |
| `cmd/` | root command, `version`, and one package per command group (`cmd/sandbox` is the example) |
| `internal/version.go` | version and revision, injected by linker flags |
| `main_test.go`, `build_test.go` | tests of the real executable and the Make targets |
| `docs_test.go` | checks that documentation matches the Makefile, workflows, and files |
| `Makefile` | entry point for every check; CI calls the same targets |
| `.golangci.yaml`, `.goreleaser.yaml`, `Dockerfile` | lint, release archives, container image |
| `.github/workflows/` | CI/CD, described in [docs/ci-cd.md](docs/ci-cd.md) |

Read before changing the related area:

- [docs/architecture.md](docs/architecture.md): structure, build metadata, trust boundaries
- [docs/decisions.md](docs/decisions.md): what was chosen or rejected, why, and when to revisit
- [docs/development.md](docs/development.md): commands, version updates, adapting the template
- [docs/ci-cd.md](docs/ci-cd.md): workflows, settings, release and verification

## Commands

- `make ci-test`: format, module and Go-version consistency, vet, lint, race tests, build. Run before every commit.
- `make ci-test-docker`: Dockerfile checks, image build, smoke test. Run after changing `Dockerfile`, `.dockerignore`, or the build target; needs a Docker daemon.
- `make vuln-check`: reachable known vulnerabilities. Run after changing dependencies or the Go version.
- `make release`: snapshot archives and SBOMs in `dist/`; never publishes. Run after changing `.goreleaser.yaml`.
- `make format` applies `gofmt`; `make help` lists every target.

## Code rules

- Write Go doc comments for functions and types. Explain non-obvious decisions, not obvious code.
- Use camelCase for variable names.
- Handle every non-nil error; add context with `%w` when returning it.
- Build commands with constructor functions. Keep state local to each invocation: no package-level commands or flags, no `init`.
- Send results to `command.OutOrStdout()` and diagnostics to stderr. Return write errors.
- Declare arguments explicitly, for example `Args: cobra.NoArgs`.
- Test new behavior with the standard `testing` package, table-driven where it helps.
- Add a dependency only for a concrete need, and record the reason in `docs/decisions.md`.

## Invariants

- The Go version in `go.mod` equals the Dockerfile build image. Change both with `make update-go GO_VERSION=x.y.z`.
- Tool versions are defined only in `Makefile`. Do not repeat version numbers in documentation.
- Actions are pinned to a full commit SHA with a `# vX.Y.Z` comment; base images are pinned by digest.
- Workflows set `permissions: {}` and grant each job only what it needs. Checkout uses `persist-credentials: false`.
- Pull request jobs use no repository secrets. Publishing jobs run only for `v*` tags and restore no caches.
- Never interpolate workflow expressions into shell code; pass them through `env`.
- The container runs as a non-root user.

## Change together

| When you change | Also update |
|---|---|
| a Make target | `docs/development.md`, this file if listed, callers in workflows |
| a workflow | `docs/ci-cd.md`; the ruleset example there if a job name changes |
| a pinned tool (add or remove) | `outdated` in `Makefile`, `docs/decisions.md` |
| a command or its output | tests in `cmd/` and `main_test.go`, `docs/development.md` |
| top-level source directories | `COPY` in `Dockerfile`, `.dockerignore`, `build_test.go` |
| a design choice | `docs/decisions.md` |

## Maintaining this knowledge

- Put rules here, structure in `architecture.md`, reasons in `decisions.md`, and procedures in the other two. Link instead of copying.
- Keep this file short because agents load it in every session. Leave out anything a quick look at the code shows.
- Add a rule when the same mistake happens twice; delete it when a check enforces it or it no longer applies.
