# CI/CD and release

## Workflows

| Workflow | Trigger | Does |
|---|---|---|
| `test.yaml` | push / PR to `main` | `make ci-test` on Ubuntu; vet and race tests on macOS and Windows |
| `docker.yaml` | push / PR to `main`, `v*` tags | `test`: `make ci-test-docker`; `publish` (tags only): push to GHCR and Docker Hub |
| `security.yaml` | push / PR to `main`, weekly, manual | `govulncheck`: `make vuln-check`; `dependency-review` (PRs in public repositories): rejects vulnerable dependencies |
| `release.yaml` | `v*` tags | GoReleaser archives, SBOMs, and checksums on the GitHub release, with provenance |
| `copilot-setup-steps.yml` | manual / own changes | prepares the Copilot coding agent environment |

`govulncheck` can start failing without a code change when a new advisory is
published. Fix it with a dependency update or `make update-go`.

## Docker Hub settings

Settings (all optional; with none of them set, every workflow succeeds):

| Kind | Name | Used for |
|---|---|---|
| Variable | `DOCKERHUB_USERNAME` | Docker Hub namespace; Docker Hub is skipped when unset |
| Secret | `DOCKERHUB_TOKEN` | Docker Hub [access token](https://app.docker.com/settings/personal-access-tokens/create) with write access |

```shell
gh variable set DOCKERHUB_USERNAME --body "<user>"
gh secret set DOCKERHUB_TOKEN    # paste the token when prompted
gh secret delete DOCKERHUB_USERNAME   # if migrating from the old secret
```

GHCR uses `GITHUB_TOKEN` with `packages: write`. Images are
`ghcr.io/<owner>/<repo>` and `docker.io/<DOCKERHUB_USERNAME>/<repo>` (lowercase),
built for `linux/amd64` and `linux/arm64` and pushed once with the same digest,
an SBOM, and (public repositories only) a build provenance attestation.

## Release

```shell
make release-check RELEASE_TAG=v1.2.3   # validate the tag format
git tag v1.2.3 && git push origin v1.2.3
```

A `v*` tag runs `release.yaml` and the `publish` job. Images are tagged `1.2.3`
and `1.2`; `latest` moves only for stable versions (prereleases such as
`v1.2.3-rc.1` get only `1.2.3-rc.1`). Push tags yourself or with a personal
token: tags created with `GITHUB_TOKEN` do not trigger workflows.

Archives, their SBOMs (`*.sbom.json`, SPDX), and `checksums.txt` are attached to
the GitHub release.

## Verify a release

Attestations exist only for public repositories.

```shell
gh release download v1.2.3 --repo <owner>/<repo>
sha256sum --check checksums.txt          # macOS: shasum -a 256 --check
gh attestation verify <archive> --repo <owner>/<repo>
gh attestation verify oci://ghcr.io/<owner>/<repo>:1.2.3 --repo <owner>/<repo>
```

## Recommended repository settings

These live in GitHub, not in files, so apply them to each repository created from
this template. They need admin access. Some are unavailable for private
repositories, depending on the plan. `gh` fills in `{owner}` and `{repo}`.

```shell
# Dependabot alerts and security updates
gh api -X PUT 'repos/{owner}/{repo}/vulnerability-alerts'
gh api -X PUT 'repos/{owner}/{repo}/automated-security-fixes'
# Secret scanning with push protection
gh repo edit --enable-secret-scanning --enable-secret-scanning-push-protection
# CodeQL default setup
gh api -X PATCH 'repos/{owner}/{repo}/code-scanning/default-setup' -f state=configured
# Private vulnerability reporting
gh api -X PUT 'repos/{owner}/{repo}/private-vulnerability-reporting'
# Published releases and their tags cannot be changed
gh api -X PUT 'repos/{owner}/{repo}/immutable-releases'
# Reject actions that are not pinned to a commit SHA
gh api -X PUT 'repos/{owner}/{repo}/actions/permissions' \
  -F enabled=true -f allowed_actions=all -F sha_pinning_required=true
```

Protect `main` with a ruleset. Raise `required_approving_review_count` when more
than one person maintains the repository:

```shell
gh api -X POST 'repos/{owner}/{repo}/rulesets' --input - <<'EOF'
{
  "name": "main",
  "target": "branch",
  "enforcement": "active",
  "conditions": {"ref_name": {"include": ["~DEFAULT_BRANCH"], "exclude": []}},
  "rules": [
    {"type": "deletion"},
    {"type": "non_fast_forward"},
    {"type": "pull_request", "parameters": {
      "required_approving_review_count": 0,
      "dismiss_stale_reviews_on_push": true,
      "require_code_owner_review": false,
      "require_last_push_approval": false,
      "required_review_thread_resolution": true
    }},
    {"type": "required_status_checks", "parameters": {
      "strict_required_status_checks_policy": false,
      "required_status_checks": [
        {"context": "test (ubuntu-latest)"},
        {"context": "test (macos-latest)"},
        {"context": "test (windows-latest)"},
        {"context": "test"},
        {"context": "govulncheck"},
        {"context": "dependency-review"}
      ]
    }}
  ]
}
EOF
```

`test` is the Docker job. A skipped `dependency-review` counts as passed. To
control who can publish, add a second ruleset with `"target": "tag"` for
`refs/tags/v*` that restricts creation, update, and deletion, and give release
maintainers bypass access.
