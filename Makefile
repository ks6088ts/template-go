# Git
# Source archives have no Git metadata; untagged builds are development versions.
GIT_REVISION ?= $(shell git rev-parse --short HEAD 2>/dev/null || printf unknown)
GIT_TAG ?= $(shell if test -z "$$(git status --porcelain 2>/dev/null)"; then git describe --tags --exact-match --match 'v[0-9]*' HEAD 2>/dev/null | sed -e 's/^v//'; fi)
ifeq ($(strip $(GIT_TAG)),)
GIT_TAG := dev
endif

# Go
# Read go.mod directly so Docker-only targets do not require a Go toolchain.
MODULE_PATH := $(shell awk '$$1 == "module" { print $$2 }' go.mod)
GOOS ?= $(shell go env GOOS)
GOARCH ?= $(shell go env GOARCH)
GOBUILD ?= GOOS=$(GOOS) GOARCH=$(GOARCH) CGO_ENABLED=0 go build -mod=readonly
LDFLAGS ?= '-s -w \
	-X "$(MODULE_PATH)/internal.Revision=$(GIT_REVISION)" \
	-X "$(MODULE_PATH)/internal.Version=$(GIT_TAG)" \
'

# Docker
DOCKER_IMAGE ?= $(notdir $(MODULE_PATH)):$(GIT_TAG)
DOCKER_COMMAND ?=

# Tools
TOOLS_DIR ?= $(CURDIR)/.tools/bin
# https://github.com/golangci/golangci-lint/releases
GOLANGCI_LINT_VERSION ?= 2.16.0
# https://github.com/rhysd/actionlint/releases
ACTIONLINT_VERSION ?= 1.7.12
# https://github.com/goreleaser/goreleaser/releases
GORELEASER_VERSION ?= 2.20.7
# https://pkg.go.dev/golang.org/x/vuln/cmd/govulncheck
GOVULNCHECK_VERSION ?= 1.11.0
# https://github.com/anchore/syft/releases
SYFT_VERSION ?= 1.58.0
# Version-specific paths make installs incremental without running a version probe.
GOLANGCI_LINT := $(TOOLS_DIR)/golangci-lint-$(GOLANGCI_LINT_VERSION)/golangci-lint
ACTIONLINT := $(TOOLS_DIR)/actionlint-$(ACTIONLINT_VERSION)/actionlint
GORELEASER := $(TOOLS_DIR)/goreleaser-$(GORELEASER_VERSION)/goreleaser
GOVULNCHECK := $(TOOLS_DIR)/govulncheck-$(GOVULNCHECK_VERSION)/govulncheck
SYFT := $(TOOLS_DIR)/syft-$(SYFT_VERSION)/syft

# Misc
OUTPUT_DIR ?= dist
OUTPUT ?= $(OUTPUT_DIR)/$(notdir $(MODULE_PATH))

.PHONY: help
help:
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}'
.DEFAULT_GOAL := help
.DELETE_ON_ERROR:

.PHONY: install-deps-dev
install-deps-dev: $(GOLANGCI_LINT) $(ACTIONLINT) ## install pinned development tools if missing

$(GOLANGCI_LINT):
	@mkdir -p "$(@D)"
	GOBIN="$(@D)" go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v$(GOLANGCI_LINT_VERSION)

$(ACTIONLINT):
	@mkdir -p "$(@D)"
	GOBIN="$(@D)" go install github.com/rhysd/actionlint/cmd/actionlint@v$(ACTIONLINT_VERSION)

.PHONY: install-release-tools
install-release-tools: $(GORELEASER) $(SYFT) ## install the pinned release tools if missing

$(GORELEASER):
	@mkdir -p "$(@D)"
	GOBIN="$(@D)" go install github.com/goreleaser/goreleaser/v2@v$(GORELEASER_VERSION)

$(SYFT):
	@mkdir -p "$(@D)"
	GOBIN="$(@D)" go install github.com/anchore/syft/cmd/syft@v$(SYFT_VERSION)

$(GOVULNCHECK):
	@mkdir -p "$(@D)"
	GOBIN="$(@D)" go install golang.org/x/vuln/cmd/govulncheck@v$(GOVULNCHECK_VERSION)

.PHONY: format-check
format-check: ## format check
	@unformatted="$$(gofmt -e -l -s .)" && \
		if test -n "$$unformatted"; then printf 'Run make format for:\n%s\n' "$$unformatted"; exit 1; fi

.PHONY: format
format: ## format code
	gofmt -e -l -s -w .

.PHONY: deps-check
deps-check: ## check go.mod and go.sum without changing them
	go mod tidy -diff
	go mod verify
	@want="$$(awk '$$1 == "go" { print $$2 }' go.mod)" && \
		grep -Eq "^FROM .*golang:$$want-" Dockerfile || \
		{ printf 'Dockerfile Go image must match go.mod (go %s)\n' "$$want" >&2; exit 1; }

.PHONY: vet
vet: ## run Go's built-in analyzers
	go vet -mod=readonly ./...

.PHONY: lint
lint: install-deps-dev ## lint
	"$(GOLANGCI_LINT)" run
	"$(ACTIONLINT)"

.PHONY: test
test: ## run tests
	go test -mod=readonly -race -cover ./...

.PHONY: build
build: ## build applications
	mkdir -p "$(OUTPUT_DIR)"
	$(GOBUILD) -ldflags=$(LDFLAGS) -trimpath -o "$(OUTPUT)" .

.PHONY: ci-test
ci-test: format-check deps-check vet lint test build ## run CI test

.PHONY: update
update: ## update Go module dependencies
	@# https://stackoverflow.com/a/67202539/4457856
	go get -u ./...
	go mod tidy

# Resolve the digest first so a failed lookup leaves both files unchanged.
.PHONY: update-go
update-go: ## set the Go version in go.mod and Dockerfile (GO_VERSION=x.y.z, needs docker buildx)
	@printf '%s\n' "$(GO_VERSION)" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$$' || \
		{ printf 'Usage: make update-go GO_VERSION=x.y.z\n' >&2; exit 1; }
	@suite="$$(sed -nE 's/^FROM .*golang:[0-9.]+-([a-z]+)@.*/\1/p' Dockerfile)" && \
		image="golang:$(GO_VERSION)-$$suite" && \
		digest="$$(docker buildx imagetools inspect "$$image" --format '{{.Manifest.Digest}}')" && \
		{ printf '%s\n' "$$digest" | grep -Eq '^sha256:[0-9a-f]{64}$$' || \
			{ printf 'Unexpected digest for %s: %s\n' "$$image" "$$digest" >&2; exit 1; }; } && \
		sed -i.bak -E "s|golang:[0-9.]+-[a-z]+@sha256:[0-9a-f]+|$$image@$$digest|" Dockerfile && \
		rm Dockerfile.bak && \
		go mod edit -go="$(GO_VERSION)" && \
		printf 'Updated go.mod and Dockerfile to %s@%s\n' "$$image" "$$digest"

# Dependabot cannot see these versions; the report never fails on outdated ones.
.PHONY: outdated
outdated: ## compare the pinned Go and tool versions with the latest releases
	@report() { \
		latest="$$(go list -m -f '{{.Version}}' "$$2@latest")" || exit 1; latest="$${latest#v}"; \
		status=current; test "$$3" = "$$latest" || status=outdated; \
		printf '%-15s %-10s %-10s %s\n' "$$1" "$$3" "$$latest" "$$status"; }; \
	printf '%-15s %-10s %-10s %s\n' NAME PINNED LATEST STATUS; \
	report go go "$$(awk '$$1 == "go" { print $$2 }' go.mod)"; \
	report golangci-lint github.com/golangci/golangci-lint/v2 "$(GOLANGCI_LINT_VERSION)"; \
	report actionlint github.com/rhysd/actionlint "$(ACTIONLINT_VERSION)"; \
	report goreleaser github.com/goreleaser/goreleaser/v2 "$(GORELEASER_VERSION)"; \
	report govulncheck golang.org/x/vuln "$(GOVULNCHECK_VERSION)"; \
	report syft github.com/anchore/syft "$(SYFT_VERSION)"

# CI publishes with GORELEASER_ARGS="release --clean"; the default never publishes.
GORELEASER_ARGS ?= release --snapshot --clean
.PHONY: release
release: install-release-tools ## build release archives and SBOMs with GoReleaser (snapshot by default)
	PATH="$(dir $(SYFT)):$$PATH" "$(GORELEASER)" $(GORELEASER_ARGS)

# Validate the environment value, never interpolate a release tag into shell code.
export RELEASE_TAG
.PHONY: release-check
release-check: ## validate RELEASE_TAG as a v-prefixed semantic version
	@case "$$RELEASE_TAG" in *[[:space:]]*) printf 'Invalid release tag: %s\n' "$$RELEASE_TAG" >&2; exit 1;; esac; \
		printf '%s\n' "$$RELEASE_TAG" | grep -Eq \
		'^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*)(\.(0|[1-9][0-9]*|[0-9]*[A-Za-z-][0-9A-Za-z-]*))*)?(\+[0-9A-Za-z-]+(\.[0-9A-Za-z-]+)*)?$$' || \
		{ printf 'Invalid release tag: %s\n' "$$RELEASE_TAG" >&2; exit 1; }

# ---
# Docker
# ---

.PHONY: docker-check
docker-check: ## run BuildKit checks on the Dockerfile
	docker build --check .

.PHONY: docker-build
docker-build: ## build Docker image for the local platform
	docker build \
		-t "$(DOCKER_IMAGE)" \
		--build-arg GIT_REVISION="$(GIT_REVISION)" \
		--build-arg GIT_TAG="$(GIT_TAG)" \
		.

.PHONY: docker-run
docker-run: ## run Docker container
	docker run --rm "$(DOCKER_IMAGE)" $(DOCKER_COMMAND)

# Requires a built image; ci-test-docker orders the prerequisites.
.PHONY: docker-smoke
docker-smoke: ## check the container's user and version output
	@user="$$(docker image inspect -f '{{.Config.User}}' "$(DOCKER_IMAGE)")" && \
		case "$$user" in ''|root|0|0:*|root:*) printf 'Image runs as root: "%s"\n' "$$user" >&2; exit 1;; esac
	@output="$$(docker run --rm "$(DOCKER_IMAGE)" version)" && \
		test "$$output" = "version=$(GIT_TAG), revision=$(GIT_REVISION)" || \
		{ printf 'Unexpected version output: %s\n' "$$output" >&2; exit 1; }

.PHONY: vuln-check
vuln-check: $(GOVULNCHECK) ## check Go packages for reachable known vulnerabilities (needs network)
	"$(GOVULNCHECK)" ./...

.PHONY: ci-test-docker
ci-test-docker: ## run CI test for Docker
	$(MAKE) docker-check
	$(MAKE) docker-build
	$(MAKE) docker-smoke
