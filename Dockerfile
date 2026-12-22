# ==============================================================================
# Build Stage
# ==============================================================================
ARG GO_VERSION=1.27-alpine
FROM --platform=$BUILDPLATFORM golang:${GO_VERSION} AS builder

ARG VERSION=dev
ARG GIT_COMMIT=none
ARG BUILD_DATE=unknown
ARG TARGETOS
ARG TARGETARCH

# Install build dependencies, CA certificates, and timezone data
RUN apk update && apk add --no-cache \
    git \
    ca-certificates \
    tzdata \
    && update-ca-certificates

# Create non-root system user and group (UID/GID 10001)
RUN addgroup -g 10001 -S owlflow && \
    adduser -u 10001 -S -G owlflow -h /home/owlflow -s /sbin/nologin owlflow

WORKDIR /src

# Leverage Docker layer caching for dependencies
COPY go.mod go.sum ./
RUN go mod download && go mod verify

# Copy source tree
COPY . .

# Compile static binary with optimizations and metadata injection
RUN CGO_ENABLED=0 GOOS=${TARGETOS:-linux} GOARCH=${TARGETARCH:-amd64} \
    go build -trimpath \
    -ldflags="-s -w \
      -X github.com/divmora/owlflow/pkg/version.Version=${VERSION} \
      -X github.com/divmora/owlflow/pkg/version.GitCommit=${GIT_COMMIT} \
      -X github.com/divmora/owlflow/pkg/version.BuildDate=${BUILD_DATE}" \
    -o /build/owlflow ./cmd/server

# ==============================================================================
# Final Runtime Stage (Standalone / Non-Lambda)
# ==============================================================================
FROM alpine:3.25 AS final

# Upgrade base packages to pick up Alpine security fixes released after the
# alpine:3.25 tag was built (e.g. openssl CVE-2026-107496), then install
# runtime dependencies (certificates, timezone data). VERSION changes on every
# build, so this layer never comes from the build cache.
ARG VERSION=dev
RUN apk upgrade --no-cache && apk add --no-cache \
    ca-certificates \
    tzdata \
    && rm -rf /var/cache/apk/*

# Copy user/group definitions
COPY --from=builder /etc/passwd /etc/passwd
COPY --from=builder /etc/group /etc/group

WORKDIR /app

# Copy compiled binary
COPY --from=builder --chown=10001:10001 /build/owlflow /app/owlflow

# Copy default workflow configurations
COPY --from=builder --chown=10001:10001 /src/configs /app/configs

# Set ownership
RUN chown -R 10001:10001 /app

# OCI standard image annotations
LABEL org.opencontainers.image.title="owlflow" \
      org.opencontainers.image.description="Lightweight, high-performance workflow automation engine in Go" \
      org.opencontainers.image.url="https://github.com/divmora/owlflow" \
      org.opencontainers.image.source="https://github.com/divmora/owlflow" \
      org.opencontainers.image.vendor="divmora" \
      org.opencontainers.image.licenses="Apache-2.0"

ENV PORT=8080 \
    USER=owlflow \
    HOME=/home/owlflow \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt

USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=10s --timeout=3s --start-period=5s --retries=3 \
    CMD wget --no-verbose --tries=1 --spider http://localhost:8080/healthz || exit 1

ENTRYPOINT ["/app/owlflow"]
