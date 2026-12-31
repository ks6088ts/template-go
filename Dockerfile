# check=error=true
# Compile on the builder's native platform instead of emulating the target CPU.
# Keep the Go patch equal to go.mod; make deps-check enforces this.
FROM --platform=$BUILDPLATFORM golang:1.27.5-trixie@sha256:9e90ede802d84ae4c908cea5ebd9751386bd5c925d94e51c45b38844341e4e50 AS build

ARG TARGETOS
ARG TARGETARCH
ARG GIT_REVISION="unknown"
ARG GIT_TAG="dev"

WORKDIR /go/src/app
COPY go.mod go.sum ./
RUN --mount=type=cache,target=/go/pkg/mod go mod download
COPY main.go Makefile ./
COPY cmd/ ./cmd/
COPY internal/ ./internal/

RUN --mount=type=cache,target=/go/pkg/mod \
    --mount=type=cache,target=/root/.cache/go-build \
    make build GOOS="$TARGETOS" GOARCH="$TARGETARCH" OUTPUT=/go/bin/app

FROM gcr.io/distroless/static-debian13:nonroot@sha256:8ce6dd87e9823c5b48dcfb2c8604714ccb351ce59607327bcc4957448da279b5

COPY --from=build /go/bin/app /
USER nonroot:nonroot
# Pass docker run arguments to the application, such as the version subcommand.
ENTRYPOINT ["/app"]
