#!/usr/bin/env bash
# =============================================================================
# Shadow_Web — Build Per-Instance Images
# =============================================================================
# Builds one independent Docker image per instance with config baked in.
# Each image can run on any server without host file dependencies.
#
# Usage: ./deploy/build-images.sh [all|role]
#   all   - Build every instance image
#   role  - Build only instances for that role (root, resolver, tld, sld, registry-api, registrar-api, postgres, redis)
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
if command -v docker >/dev/null 2>&1; then
  PODMAN="${PODMAN:-docker}"
else
  PODMAN="${PODMAN:-podman}"
fi

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
log()  { echo -e "\033[0;34m[build]\033[0m $*"; }
ok()   { echo -e "\033[0;32m[ ok  ]\033[0m $*"; }
err()  { echo -e "\033[0;31m[ERR  ]\033[0m $*" >&2; }

ensure_podman() {
  if ! command -v "${PODMAN}" >/dev/null 2>&1; then
    err "podman not found."
    exit 1
  fi
}

# Build a CoreDNS-based instance image with Corefile + zone baked in
build_coredns_instance() {
  local instance="$1"
  local image_name="$2"
  local instance_dir="$3"

  if ${PODMAN} image exists "${image_name}" 2>/dev/null; then
    ok "Already exists: ${image_name}"
    return 0
  fi

  local tmpdir
  tmpdir=$(mktemp -d)

  # Copy Corefile and zone files into temp build context
  cp "${instance_dir}/Corefile" "${tmpdir}/Corefile"
  if [ -d "${instance_dir}/zone" ]; then
    cp -r "${instance_dir}/zone/"* "${tmpdir}/"
  fi

  cat > "${tmpdir}/Dockerfile" <<DOCKERFILE
FROM docker.io/coredns/coredns:latest
COPY Corefile /etc/coredns/Corefile
$(for f in "${tmpdir}"/db.*; do [ -f "$f" ] && echo "COPY $(basename "$f") /etc/coredns/zone/$(basename "$f")"; done)
EXPOSE 53/tcp 53/udp
CMD ["-conf", "/etc/coredns/Corefile"]
DOCKERFILE

  log "Building ${image_name} from ${instance_dir}"
  ${PODMAN} build -t "${image_name}" "${tmpdir}" >/dev/null 2>&1
  rm -rf "${tmpdir}"
  ok "Built: ${image_name}"
}

# Build an Unbound resolver instance image
build_resolver_instance() {
  local instance="$1"
  local image_name="$2"
  local instance_dir="$3"

  if ${PODMAN} image exists "${image_name}" 2>/dev/null; then
    ok "Already exists: ${image_name}"
    return 0
  fi

  local tmpdir
  tmpdir=$(mktemp -d)

  cp "${instance_dir}/config/unbound.conf" "${tmpdir}/unbound.conf"
  cp "${instance_dir}/config/root.hints" "${tmpdir}/root.hints"

  cat > "${tmpdir}/Dockerfile" <<DOCKERFILE
FROM docker.io/library/alpine:latest
RUN apk add --no-cache unbound bind-tools ca-certificates
COPY unbound.conf /etc/unbound/unbound.conf
COPY root.hints /etc/unbound/root.hints
EXPOSE 53/tcp 53/udp
CMD ["unbound", "-d"]
DOCKERFILE

  log "Building ${image_name} from ${instance_dir}"
  ${PODMAN} build -t "${image_name}" "${tmpdir}" >/dev/null 2>&1
  rm -rf "${tmpdir}"
  ok "Built: ${image_name}"
}

# Build registry-api instance image
build_registry_api_instance() {
  local image_name="$1"

  if ${PODMAN} image exists "${image_name}" 2>/dev/null; then
    ok "Already exists: ${image_name}"
    return 0
  fi

  local tmpdir
  tmpdir=$(mktemp -d)

  cat > "${tmpdir}/Dockerfile" <<DOCKERFILE
FROM docker.io/library/golang:1.22-alpine AS builder
WORKDIR /app
COPY go.mod go.sum ./
RUN go mod download
COPY main.go ./
RUN CGO_ENABLED=0 go build -o /app/main main.go
FROM docker.io/library/alpine:latest
RUN apk --no-cache add ca-certificates
WORKDIR /root/
COPY --from=builder /app/main .
EXPOSE 8080/tcp
CMD ["./main"]
DOCKERFILE

  cp "${PROJECT_ROOT}/registry/api/go.mod" "${tmpdir}/go.mod"
  [ -f "${PROJECT_ROOT}/registry/api/go.sum" ] && cp "${PROJECT_ROOT}/registry/api/go.sum" "${tmpdir}/go.sum"
  cp "${PROJECT_ROOT}/registry/api/main.go" "${tmpdir}/main.go"

  log "Building ${image_name}"
  ${PODMAN} build -t "${image_name}" "${tmpdir}" >/dev/null 2>&1
  rm -rf "${tmpdir}"
  ok "Built: ${image_name}"
}

# Build registrar-api instance image
build_registrar_api_instance() {
  local image_name="$1"

  if ${PODMAN} image exists "${image_name}" 2>/dev/null; then
    ok "Already exists: ${image_name}"
    return 0
  fi

  local tmpdir
  tmpdir=$(mktemp -d)

  cat > "${tmpdir}/Dockerfile" <<DOCKERFILE
FROM docker.io/library/golang:1.22-alpine AS builder
WORKDIR /app
COPY go.mod ./
RUN go mod download
COPY main.go ./
RUN CGO_ENABLED=0 go build -o /app/main main.go
FROM docker.io/library/alpine:latest
RUN apk --no-cache add ca-certificates
WORKDIR /root/
COPY --from=builder /app/main .
EXPOSE 9090/tcp
CMD ["./main"]
DOCKERFILE

  cp "${PROJECT_ROOT}/registrar/api/go.mod" "${tmpdir}/go.mod"
  cp "${PROJECT_ROOT}/registrar/api/main.go" "${tmpdir}/main.go"

  log "Building ${image_name}"
  ${PODMAN} build -t "${image_name}" "${tmpdir}" >/dev/null 2>&1
  rm -rf "${tmpdir}"
  ok "Built: ${image_name}"
}

# -----------------------------------------------------------------------------
# Build Functions by Role
# -----------------------------------------------------------------------------
build_root_instances() {
  for dir in "${PROJECT_ROOT}"/dns/root/*/; do
    local name
    name=$(basename "${dir}")
    local image="shadowweb/${name}:latest"
    build_coredns_instance "${name}" "${image}" "${dir}"
  done
}

build_resolver_instances() {
  for dir in "${PROJECT_ROOT}"/dns/resolver/*/; do
    local name
    name=$(basename "${dir}")
    local image="shadowweb/${name}:latest"
    build_resolver_instance "${name}" "${image}" "${dir}"
  done
}

build_tld_instances() {
  for dir in "${PROJECT_ROOT}"/dns/tld/*/; do
    local name
    name=$(basename "${dir}")
    local image="shadowweb/${name}:latest"
    build_coredns_instance "${name}" "${image}" "${dir}"
  done
}

build_sld_instances() {
  for dir in "${PROJECT_ROOT}"/dns/sld/*/; do
    local name
    name=$(basename "${dir}")
    local image="shadowweb/${name}:latest"
    build_coredns_instance "${name}" "${image}" "${dir}"
  done
}

build_registry_api_image() {
  build_registry_api_instance "shadowweb/registry-api:latest"
}

build_registrar_api_image() {
  build_registrar_api_instance "shadowweb/registrar-api:latest"
}

build_postgres_image() {
  if ! ${PODMAN} image exists "shadowweb/postgres:latest" 2>/dev/null; then
    log "Building shadowweb/postgres:latest"
    ${PODMAN} pull docker.io/library/postgres:16-alpine >/dev/null 2>&1
    ${PODMAN} tag docker.io/library/postgres:16-alpine shadowweb/postgres:latest >/dev/null 2>&1
    ok "Built: shadowweb/postgres:latest"
  else
    ok "Already exists: shadowweb/postgres:latest"
  fi
}

build_redis_image() {
  if ! ${PODMAN} image exists "shadowweb/redis:latest" 2>/dev/null; then
    log "Building shadowweb/redis:latest"
    ${PODMAN} pull docker.io/library/redis:7-alpine >/dev/null 2>&1
    ${PODMAN} tag docker.io/library/redis:7-alpine shadowweb/redis:latest >/dev/null 2>&1
    ok "Built: shadowweb/redis:latest"
  else
    ok "Already exists: shadowweb/redis:latest"
  fi
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
ensure_podman

target="${1:-all}"

case "${target}" in
  all)
    build_root_instances
    build_resolver_instances
    build_tld_instances
    build_sld_instances
    build_registry_api_image
    build_registrar_api_image
    build_postgres_image
    build_redis_image
    ;;
  root)
    build_root_instances
    ;;
  resolver)
    build_resolver_instances
    ;;
  tld)
    build_tld_instances
    ;;
  sld)
    build_sld_instances
    ;;
  registry-api)
    build_registry_api_image
    ;;
  registrar-api)
    build_registrar_api_image
    ;;
  postgres)
    build_postgres_image
    ;;
  redis)
    build_redis_image
    ;;
  *)
    echo "Usage: $0 {all|root|resolver|tld|sld|registry-api|registrar-api|postgres|redis}"
    exit 1
    ;;
esac

echo ""
ok "All requested images built."
echo "Run: ./deploy/setup.sh up  (to deploy using per-instance images)"