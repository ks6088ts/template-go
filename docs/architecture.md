# Architecture

How the pieces fit together. For the reasons behind them, see
[decisions.md](decisions.md).

## Command tree

`main` calls `cmd.Execute`, which builds a new command tree for every call:

```text
main.go -> cmd.Execute -> newRootCommand
                            |- newVersionCommand      cmd/version.go
                            `- sandbox.GetCommand     cmd/sandbox/
                                 `- newHelloCommand
```

- Constructors return a fresh `*cobra.Command`, so tests run in isolation and
  one invocation cannot affect the next.
- Cobra prints an error once, to stderr. `SilenceUsage` keeps usage text out of
  failures, and `main` only turns an error into exit status 1.
- Command groups are packages under `cmd/`. Put logic that is not about the
  command line in packages under `internal/`.

## Build metadata

`internal.Version` and `internal.Revision` default to `dev` and `unknown`. Linker
flags replace them in three places:

| Build | Version | Revision |
|---|---|---|
| `make build` | exact `v*` tag on a clean tree, otherwise `dev` | short commit hash |
| Docker (`GIT_TAG`, `GIT_REVISION` build arguments) | passed by `make docker-build` or the `publish` job | short hash locally, full hash when published |
| GoReleaser | release tag | full commit hash |

The variable paths appear in both `Makefile` and `.goreleaser.yaml`, so moving
the variables means changing both.

## Checks

The Makefile defines each check once, and workflows call its targets. macOS and
Windows runners are the exception: they call `go vet` and `go test` directly.

| Layer | Catches |
|---|---|
| `gofmt`, `go vet`, golangci-lint with gosec | style, correctness, and insecure code patterns |
| `make deps-check` | untidy modules, checksum mismatches, Go version drift |
| actionlint, `docker build --check` | workflow and Dockerfile mistakes |
| Go tests | behavior, exit status, build metadata, release tag format, documentation drift |
| govulncheck | reachable vulnerabilities, including the standard library |
| dependency review | vulnerable dependencies added by a pull request |
| CodeQL and secret scanning | repository settings, not files; see [ci-cd.md](ci-cd.md#recommended-repository-settings) |

## Trust boundaries

| Context | Can access | Protection |
|---|---|---|
| Pull request | read-only token | no repository secrets, no publishing |
| Push to `main`, weekly schedule | read-only token | no repository secrets, no publishing |
| `v*` tag | `contents`, `packages`, and attestation writes; Docker Hub token | tag format check, tests first, no restored caches, write permissions on the publishing jobs only |

Anyone who can push a `v*` tag can publish, so protect tags with a ruleset.

A release produces archives, one SBOM per archive, `checksums.txt`, and a
multi-platform image with an SBOM. In public repositories, the workflows also
sign build provenance for every file listed in `checksums.txt` and for the image
digest.

## Where versions live

| Version | Defined in | Updated by |
|---|---|---|
| Go | `go.mod` and `Dockerfile` | `make update-go` |
| Go modules | `go.mod` | Dependabot, `make update` |
| Development and release tools | `Makefile` | by hand, after `make outdated` |
| Actions, runtime image, dev container | workflows, `Dockerfile`, `.devcontainer/` | Dependabot |
