# Design decisions

Why the template looks the way it does. Check here before proposing an
alternative. When a decision changes, edit its row; Git keeps the history.

## Adopted

| Decision | Reason | Revisit when |
|---|---|---|
| Cobra is the only direct dependency; no Viper | Configuration was unused, and each dependency adds update and security work for every derived project | a command needs configuration that flags and environment variables cannot cover |
| Commands are built by constructors | Package-level commands and `init` share state between tests and calls | — |
| Make is the entry point for checks | It is available almost everywhere, and local runs match CI | — |
| Windows development needs only Go | GNU Make is not standard on Windows, so CI runs `go vet` and `go test` there directly | Windows needs a check beyond vet and test |
| Tools are installed with `go install` at versions pinned in `Makefile` | One mechanism for every tool, verified by the Go checksum database. golangci-lint recommends its binaries instead; building from source has worked here | a tool stops building this way |
| `make update-go` instead of Dependabot for Go | Dependabot raised only the Dockerfile image, so `deps-check` failed on the pull request | Dependabot can update both files in one pull request |
| Outdated tools are reported by `make outdated`, not rejected | A new upstream release should not break unrelated work | updates are regularly forgotten |
| gosec runs inside golangci-lint | Adds security rules without another tool. Tests are exempt only from G204, G304, and G703, because they build and run the module's own binary | — |
| govulncheck fails only for reachable code | Few false positives, and it covers the standard library | — |
| Dependency review runs only in public repositories | Private repositories need GitHub Code Security | the derived repository has a license |
| CodeQL uses the default setup, not a workflow file | No file to maintain, and languages are detected automatically | custom queries or build steps are needed |
| Syft creates archive SBOMs without online enrichment | GoReleaser supports it directly, and output does not depend on external registries | consumers need license data |
| Provenance uses GitHub attestations | No signing keys to store or rotate; verified with `gh` | releases move off GitHub |
| Build on Debian-based Go, run on distroless static, both pinned by digest | Small runtime without a shell, running as non-root; a digest always selects the same image | the binary needs cgo or system packages |
| Dependabot waits seven days | Compromised releases are often found within days. The wait does not apply to security updates | — |
| `AGENTS.md` holds the rules | Several agents read it, so rules are not duplicated per tool. A short `.github/copilot-instructions.md` covers Copilot features that do not | those features read `AGENTS.md` |

## Rejected

| Option | Reason | Reconsider when |
|---|---|---|
| Trivy | Unused in CI and affected by a supply-chain compromise in March 2026; govulncheck covers Go code, and the runtime image contains almost nothing else | the runtime image gains system packages |
| hadolint | Duplicates BuildKit's own checks | BuildKit checks prove insufficient |
| goreleaser-action | Defined the GoReleaser version a second time | — |
| A shared `tools/go.mod` with `tool` directives | Shared dependency resolution upgraded a YAML library and broke the actionlint build | each tool can have its own module file cheaply |
| GitHub Actions cache for published builds | A poisoned cache could reach a release; native cross-compilation is already fast | — |
| Logging and configuration examples | Needs differ between projects, and unused examples have to be removed | — |
| `SECURITY.md`, `CONTRIBUTING.md`, and pull request templates here | The owner's `.github` repository provides them | the derived repository belongs to an owner without one |
