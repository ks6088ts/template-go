# Development

## Quick start

```shell
go run . sandbox hello   # prints "sandbox hello called"
go run . version         # prints "version=dev, revision=unknown"
make ci-test             # the same checks CI runs
make ci-test-docker      # Dockerfile checks, image build, and smoke test
```

Command results go to stdout; errors go to stderr with exit status 1.

## Daily commands

| Command | Purpose |
|---|---|
| `make help` | list all targets |
| `make format` | format code with `gofmt` |
| `make test` | race-enabled tests with coverage |
| `make lint` | golangci-lint with gosec, and actionlint (pinned, installed into `.tools/bin`) |
| `make build` | build `dist/<module name>` with version metadata |
| `make ci-test` | format check, module and Go-version consistency, vet, lint, test, build |
| `make docker-build` / `make docker-run` | build and run the local image (`DOCKER_COMMAND=version`) |
| `make ci-test-docker` | `docker build --check`, build, non-root and version smoke test |
| `make vuln-check` | reachable known vulnerabilities with `govulncheck` (needs network) |
| `make release` | GoReleaser snapshot with SBOMs in `dist/` (never publishes) |

## Update versions

Dependabot proposes grouped weekly updates for Go modules, Actions, the runtime
image, and the dev container. Update Go and the tools by hand:

```shell
make outdated                    # compare pinned versions with the latest releases
make update-go GO_VERSION=x.y.z  # change go.mod and Dockerfile together
make ci-test vuln-check          # after either kind of update
```

`make update-go` needs `docker buildx` to look up the image digest, but no
running Docker daemon. For tools, edit the version in `Makefile`; also run
`make release` after changing GoReleaser or Syft. `make update` upgrades all Go
modules at once.

## Adapt this template

1. Replace the module path in `go.mod` (`go mod edit -module ...`) and in all
   imports. The binary and local image names follow from it.
2. Rename the CLI: `Use` and `Example` in `cmd/root.go`, and the expected names
   in `cmd/root_test.go`.
3. Replace the `sandbox` commands and their tests.
4. Update the copyright in `LICENSE` and the file headers, the name in
   `.devcontainer/devcontainer.json`, and the badges and text in `README.md`.
5. Rewrite the purpose and map in `AGENTS.md`, and remove rows that no longer
   apply from [decisions.md](decisions.md).
6. Run `make ci-test ci-test-docker`.
7. Apply the [repository settings](ci-cd.md#recommended-repository-settings).
   GitHub does not copy settings from a template.

Workflows derive image names from `github.repository`; no workflow edits are
needed.
