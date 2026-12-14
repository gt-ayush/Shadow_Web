#!/usr/bin/env bash
# =============================================================================
# Shadow_Web — Interactive Setup Script
# =============================================================================
# Deploys Shadow_Web private Internet on Podman using per-ROLE images.
#
# For each role (root, resolver, tld, sld, registry, registrar, postgres, redis)
# the script asks: MAIN or SECONDARY?
#
#   MAIN   = primary instance (root-a, resolver-01, tld-x-01, etc.)
#   SECONDARY = additional instance (root-b, resolver-02, tld-web-01, etc.)
#
# You can run setup multiple times to add more secondaries.
#
# Usage: ./deploy/setup.sh [up|down|status|connect]
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
STATE_FILE="${PROJECT_ROOT}/deploy/.setup-state"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m'

log()  { echo -e "${BLUE}[setup]${NC} $*"; }
ok()   { echo -e "${GREEN}[ ok  ]${NC} $*"; }
warn() { echo -e "${YELLOW}[warn ]${NC} $*"; }
err()  { echo -e "${RED}[ERR  ]${NC} $*" >&2; }

PODMAN="${PODMAN:-podman}"

# -----------------------------------------------------------------------------
# Deployment mode: single-host (bridge networks) or multi-host (Tailscale mesh)
# -----------------------------------------------------------------------------
DEPLOY_MODE="single"   # set by cmd_up after user selection
TAILSCALE_IP=""

detect_tailscale_ip() {
  if command -v tailscale >/dev/null 2>&1; then
    TAILSCALE_IP=$(tailscale ip -4 2>/dev/null || echo "")
  fi
}

# -----------------------------------------------------------------------------
# Role definitions: role|image|dockerfile|network|subnet|default_ips|ports
# -----------------------------------------------------------------------------
declare -A ROLE_IMAGE=(
  ["root-a"]="shadowweb/root-a:latest"
  ["root-b"]="shadowweb/root-b:latest"
  ["resolver-01"]="shadowweb/resolver-01:latest"
  ["resolver-02"]="shadowweb/resolver-01:latest"
  ["tld-x-01"]="shadowweb/tld-x:latest"
  ["tld-web-01"]="shadowweb/tld-web:latest"
  ["tld-shop-01"]="shadowweb/tld-shop:latest"
  ["tld-cloud-01"]="shadowweb/tld-cloud:latest"
  ["tld-mail-01"]="shadowweb/tld-mail:latest"
  ["tld-dev-01"]="shadowweb/tld-dev:latest"
  ["ns-example-x"]="shadowweb/example-x:latest"
  ["ns-shop-web"]="shadowweb/shop-web:latest"
  ["ns-store-shop"]="shadowweb/shop-store:latest"
  ["ns-cluster-cloud"]="shadowweb/cloud-cluster:latest"
  ["ns-secure-mail"]="shadowweb/mail-secure:latest"
  ["ns-lab-dev"]="shadowweb/dev-lab:latest"
  ["registry-api"]="shadowweb/registry-api:latest"
  ["registrar-api"]="shadowweb/registrar-api:latest"
  ["postgres"]="shadowweb/postgres:latest"
  ["redis"]="shadowweb/redis:latest"
)

declare -A ROLE_NETWORK=(
  ["root"]="dns-net"
  ["resolver"]="dns-net"
  ["tld"]="dns-net"
  ["sld"]="dns-net"
  ["registry-api"]="registry-net"
  ["registrar-api"]="hosting-net"
  ["postgres"]="registry-net"
  ["redis"]="registry-net"
)

declare -A ROLE_SUBNET=(
  ["dns-net"]="10.89.10.0/24"
  ["registry-net"]="10.89.20.0/24"
  ["hosting-net"]="10.89.30.0/24"
  ["dns-net-legacy"]="10.89.0.0/24"
)

declare -A ROLE_DEFAULT_IP=(
  ["root-a"]="10.89.10.2"
  ["root-b"]="10.89.10.3"
  ["resolver-01"]="10.89.10.10"
  ["resolver-02"]="10.89.10.11"
  ["tld-x-01"]="10.89.10.20"
  ["tld-web-01"]="10.89.10.30"
  ["tld-shop-01"]="10.89.10.40"
  ["tld-cloud-01"]="10.89.10.50"
  ["tld-mail-01"]="10.89.10.60"
  ["tld-dev-01"]="10.89.10.70"
  ["ns-example-x"]="10.89.10.80"
  ["ns-shop-web"]="10.89.10.81"
  ["ns-store-shop"]="10.89.10.82"
  ["ns-cluster-cloud"]="10.89.10.83"
  ["ns-secure-mail"]="10.89.10.84"
  ["ns-lab-dev"]="10.89.10.85"
  ["registry-db"]="10.89.20.10"
  ["registry-redis"]="10.89.20.11"
  ["registry-api"]="10.89.20.12"
  ["registrar-api"]="10.89.30.20"
)

declare -A ROLE_VOLUME_SRC=(
  ["root-a"]="${PROJECT_ROOT}/dns/root/root-a"
  ["root-b"]="${PROJECT_ROOT}/dns/root/root-b"
  ["resolver-01"]="${PROJECT_ROOT}/dns/resolver/resolver-01"
  ["tld-x-01"]="${PROJECT_ROOT}/dns/tld/tld-x"
  ["tld-web-01"]="${PROJECT_ROOT}/dns/tld/tld-web"
  ["tld-shop-01"]="${PROJECT_ROOT}/dns/tld/tld-shop"
  ["tld-cloud-01"]="${PROJECT_ROOT}/dns/tld/tld-cloud"
  ["tld-mail-01"]="${PROJECT_ROOT}/dns/tld/tld-mail"
  ["tld-dev-01"]="${PROJECT_ROOT}/dns/tld/tld-dev"
  ["ns-example-x"]="${PROJECT_ROOT}/dns/sld/example-x"
  ["ns-shop-web"]="${PROJECT_ROOT}/dns/sld/shop-web"
  ["ns-store-shop"]="${PROJECT_ROOT}/dns/sld/shop-store"
  ["ns-cluster-cloud"]="${PROJECT_ROOT}/dns/sld/cloud-cluster"
  ["ns-secure-mail"]="${PROJECT_ROOT}/dns/sld/mail-secure"
  ["ns-lab-dev"]="${PROJECT_ROOT}/dns/sld/dev-lab"
)

# -----------------------------------------------------------------------------
# State management
# -----------------------------------------------------------------------------
init_state() {
  if [ ! -f "${STATE_FILE}" ]; then
    echo "# Shadow_Web setup state - auto-generated" > "${STATE_FILE}"
    echo "DEPLOYED_INSTANCES=" >> "${STATE_FILE}"
  fi
}

is_deployed() {
  local name="$1"
  grep -q "^${name}=" "${STATE_FILE}" 2>/dev/null
}

mark_deployed() {
  local name="$1"
  if ! is_deployed "${name}"; then
    echo "${name}=1" >> "${STATE_FILE}"
  fi
}

# -----------------------------------------------------------------------------
# Helpers
# -----------------------------------------------------------------------------
ensure_podman() {
  if ! command -v "${PODMAN}" >/dev/null 2>&1; then
    err "podman not found. Install it first."
    exit 1
  fi
  ok "Podman found"
}

network_exists() {
  ${PODMAN} network exists "$1" 2>/dev/null
}

container_exists() {
  ${PODMAN} container exists "$1" 2>/dev/null
}

container_running() {
  [ "$(${PODMAN} inspect --format '{{.State.Running}}' "$1" 2>/dev/null)" = "true" ]
}

ask_main_or_secondary() {
  local role="$1"
  local default_name="$2"
  local default_ip="$3"

  # UI output goes to stderr so only the result goes to stdout
  echo "" >&2
  echo "==================================================================" >&2
  echo -e "${CYAN}Role: ${role}${NC}" >&2
  echo "==================================================================" >&2
  echo "  1) MAIN    - Primary instance (${default_name})" >&2
  echo "  2) SECONDARY - Additional instance (custom name)" >&2
  echo "  3) SKIP    - Skip this role" >&2
  echo "" >&2
  read -rp "Select [1/2/3]: " choice

  case "${choice}" in
    1)
      echo "main"
      ;;
    2)
      read -rp "Enter container name (e.g. root-b, resolver-02, tld-web-01): " cname
      read -rp "Enter IP address (default: ${default_ip}): " cip
      cname="${cname:-${default_name}}"
      cip="${cip:-${default_ip}}"
      echo "secondary|${cname}|${cip}"
      ;;
    3)
      echo "skip"
      ;;
    *)
      echo "main"
      ;;
  esac
}

# -----------------------------------------------------------------------------
# Image building
# -----------------------------------------------------------------------------
build_image() {
  local role="$1"
  local dockerfile="${SCRIPT_DIR}/Dockerfile.${role}"
  local image="${ROLE_IMAGE[${role}]}"

  if ${PODMAN} image exists "${image}" 2>/dev/null; then
    log "Image already exists: ${image}"
    return 0
  fi

  log "Building image: ${image} from ${dockerfile}"
  ${PODMAN} build -t "${image}" -f "${dockerfile}" "${PROJECT_ROOT}" >/dev/null 2>&1
  ok "Built: ${image}"
}

build_all_images() {
  log "Checking all role images exist..."
  local required_images=(
    "shadowweb/root-a:latest"
    "shadowweb/root-b:latest"
    "shadowweb/resolver-01:latest"
    "shadowweb/tld-x:latest"
    "shadowweb/tld-web:latest"
    "shadowweb/tld-shop:latest"
    "shadowweb/tld-cloud:latest"
    "shadowweb/tld-mail:latest"
    "shadowweb/tld-dev:latest"
    "shadowweb/example-x:latest"
    "shadowweb/shop-web:latest"
    "shadowweb/shop-store:latest"
    "shadowweb/cloud-cluster:latest"
    "shadowweb/mail-secure:latest"
    "shadowweb/dev-lab:latest"
    "shadowweb/registry-api:latest"
    "shadowweb/registrar-api:latest"
    "shadowweb/postgres:latest"
    "shadowweb/redis:latest"
  )
  local missing=0
  for img in "${required_images[@]}"; do
    if ! ${PODMAN} image exists "${img}" 2>/dev/null; then
      err "Missing image: ${img} (run: ./deploy/build-images.sh all)"
      missing=1
    fi
  done
  if [ "${missing}" -eq 1 ]; then
    exit 1
  fi
  ok "All required images present"
}

# -----------------------------------------------------------------------------
# Networks
# -----------------------------------------------------------------------------
create_networks() {
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    log "Multi-host mode: skipping bridge networks (using Tailscale host networking)"
    return 0
  fi
  log "Creating Podman networks..."
  for net in "${!ROLE_SUBNET[@]}"; do
    if network_exists "${net}"; then
      log "Network exists: ${net}"
    else
      ${PODMAN} network create --driver bridge "${net}" --subnet "${ROLE_SUBNET[${net}]}" >/dev/null
      ok "Created: ${net} (${ROLE_SUBNET[${net}]})"
    fi
  done
}

# -----------------------------------------------------------------------------
# Deploy a single container
# -----------------------------------------------------------------------------
deploy_container() {
  local cname="$1"
  local image="$2"
  local network="$3"
  local cip="$4"
  local volsrc="$5"

  if container_running "${cname}"; then
    log "Already running: ${cname}"
    mark_deployed "${cname}"
    return 0
  fi

  if container_exists "${cname}"; then
    ${PODMAN} rm "${cname}" >/dev/null 2>&1
  fi

  local vol_args=""
  local cmd=""
  local net_args=""

  if [ "${DEPLOY_MODE}" = "multi" ]; then
    # Multi-host: use host networking, container gets Tailscale IP
    net_args="--network host"
  else
    # Single-host: use bridge network with static IP
    net_args="--network ${network} --ip ${cip}"
  fi

  case "${image}" in
    *root*|*tld*|*sld*)
      # CoreDNS-based: config baked into image, no volume mounts needed
      cmd="-conf /etc/coredns/Corefile"
      ;;
    *resolver*)
      # Unbound-based: config baked into image
      cmd=""
      ;;
    *registry-api*)
      # Go API: config via env vars only
      cmd=""
      ;;
    *registrar-api*)
      cmd=""
      ;;
  esac

  # Port publishing: only for single-host mode
  local port_args=""
  if [ "${DEPLOY_MODE}" = "single" ]; then
    case "${image}" in
      *registry-api*) port_args="-p 8080:8080" ;;
      *registrar-api*) port_args="-p 9090:9090" ;;
    esac
  fi

  # Env vars
  local env_args=""
  case "${image}" in
    *registry-api*)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        env_args="-e DB_HOST=${TAILSCALE_IP} -e DB_USER=registry_admin -e DB_PASSWORD=secure_registry_password -e DB_NAME=tld_registry -e ZONE_OUTPUT_DIR=/dns/tld -e REDIS_HOST=${TAILSCALE_IP}:6379"
      else
        env_args="-e DB_HOST=10.89.20.10 -e DB_USER=registry_admin -e DB_PASSWORD=secure_registry_password -e DB_NAME=tld_registry -e ZONE_OUTPUT_DIR=/dns/tld -e REDIS_HOST=10.89.20.11:6379"
      fi
      ;;
    *postgres*)
      env_args="-e POSTGRES_USER=registry_admin -e POSTGRES_PASSWORD=secure_registry_password -e POSTGRES_DB=tld_registry"
      ;;
  esac

  # Volume args - add postgres data and init scripts
  case "${image}" in
    *postgres*)
      if [ -z "${vol_args}" ]; then
        vol_args=""
      fi
      vol_args="${vol_args} --volume shadowweb_pg_data:/var/lib/postgresql/data --volume ${PROJECT_ROOT}/registry/database/migrations:/docker-entrypoint-initdb.d:ro"
      ;;
  esac

  log "Starting: ${cname} (${image}) [mode=${DEPLOY_MODE}]"
  # shellcheck disable=SC2086
  set +e
  ${PODMAN} run -d \
    --name "${cname}" \
    ${net_args} \
    ${vol_args} \
    ${port_args} \
    ${env_args} \
    "${image}" \
    ${cmd} >/dev/null 2>&1
  local run_rc=$?
  set -e

  if container_running "${cname}"; then
    if [ "${DEPLOY_MODE}" = "multi" ]; then
      ok "Running: ${cname} @ Tailscale IP ${TAILSCALE_IP}"
    else
      ok "Running: ${cname} @ ${cip}"
    fi
    mark_deployed "${cname}"
  else
    err "Failed: ${cname} (run rc=$run_rc)"
    ${PODMAN} logs "${cname}" 2>&1 | tail -5 || true
  fi
}

# -----------------------------------------------------------------------------
# Interactive role setup
# -----------------------------------------------------------------------------
setup_role_root() {
  local result
  result=$(ask_main_or_secondary "Root DNS" "root-a" "10.89.10.2")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "root-a" "${ROLE_IMAGE[root-a]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "root-a" "${ROLE_IMAGE[root-a]}" "dns-net" "10.89.10.2" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[${cname}]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[${cname}]}" "dns-net" "${cip}" ""
      fi
      ;;
  esac
}

setup_role_resolver() {
  local result
  result=$(ask_main_or_secondary "Recursive Resolver" "resolver-01" "10.89.10.10")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "resolver-01" "${ROLE_IMAGE[resolver-01]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "resolver-01" "${ROLE_IMAGE[resolver-01]}" "dns-net" "10.89.10.10" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[${cname}]:-${ROLE_IMAGE[resolver-01]}}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[${cname}]:-${ROLE_IMAGE[resolver-01]}}" "dns-net" "${cip}" ""
      fi
      ;;
  esac
}

setup_role_tld() {
  echo ""
  echo "TLD options: x, web, shop, cloud, mail, dev"
  echo "DEBUG: DEPLOY_TLD=[$DEPLOY_TLD]" >&2
  if [ -n "${DEPLOY_TLD}" ]; then
    tld="${DEPLOY_TLD}"
    echo "  TLD: ${tld}"
    local cname="tld-${tld}-01"
    local cip
    case "${tld}" in
      x) cip="10.89.10.20" ;;
      web) cip="10.89.10.30" ;;
      shop) cip="10.89.10.40" ;;
      cloud) cip="10.89.10.50" ;;
      mail) cip="10.89.10.60" ;;
      dev) cip="10.89.10.70" ;;
      *) read -rp "Enter IP for ${cname}: " cip ;;
    esac
    echo "  Container: ${cname}"
    echo "  IP: ${cip}"
    local inst_img="shadowweb/tld-${tld}:latest"
    deploy_container "${cname}" "${inst_img}" "dns-net" "${cip}" ""
    return
  fi
  read -rp "Enter TLD (e.g. x): " tld
  local cname="tld-${tld}-01"
  local cip
  case "${tld}" in
    x) cip="10.89.10.20" ;;
    web) cip="10.89.10.30" ;;
    shop) cip="10.89.10.40" ;;
    cloud) cip="10.89.10.50" ;;
    mail) cip="10.89.10.60" ;;
    dev) cip="10.89.10.70" ;;
    *) read -rp "Enter IP for ${cname}: " cip ;;
  esac
  read -rp "Container name (default: ${cname}): " input_cname
  cname="${input_cname:-${cname}}"
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    cip="${TAILSCALE_IP}"
    echo "  Using Tailscale IP: ${cip}"
  else
    read -rp "IP address (default: ${cip}): " input_cip
    cip="${input_cip:-${cip}}"
  fi
  local inst_img="shadowweb/tld-${tld}:latest"
  echo "DEBUG TLD: tld='$tld' cname='$cname' cip='$cip' img='$inst_img'" >&2
  deploy_container "${cname}" "${inst_img}" "dns-net" "${cip}" ""
}

setup_role_sld() {
  echo ""
  echo "SLD options: example-x, shop-web, store-shop, cluster-cloud, secure-mail, lab-dev"
  if [ -n "${DEPLOY_SLD}" ]; then
    sld="${DEPLOY_SLD}"
    echo "  SLD: ${sld}"
    local cname="ns-${sld}"
    local cip
    case "${sld}" in
      example-x) cip="10.89.10.80" ;;
      shop-web) cip="10.89.10.81" ;;
      store-shop) cip="10.89.10.82" ;;
      cluster-cloud) cip="10.89.10.83" ;;
      secure-mail) cip="10.89.10.84" ;;
      lab-dev) cip="10.89.10.85" ;;
      *) read -rp "Enter IP for ${cname}: " cip ;;
    esac
    if [ "${DEPLOY_MODE}" = "multi" ]; then
      cip="${TAILSCALE_IP}"
      echo "  Using Tailscale IP: ${cip}"
    fi
    local inst_img="shadowweb/${sld}:latest"
    echo "DEBUG SLD: sld='$sld' cname='$cname' cip='$cip' img='$inst_img'" >&2
    deploy_container "${cname}" "${inst_img}" "dns-net" "${cip}" ""
    return
  fi
  read -rp "Enter SLD (e.g. example-x): " sld
  local cip
  case "${sld}" in
    example-x) cip="10.89.10.80" ;;
    shop-web) cip="10.89.10.81" ;;
    store-shop) cip="10.89.10.82" ;;
    cluster-cloud) cip="10.89.10.83" ;;
    secure-mail) cip="10.89.10.84" ;;
    lab-dev) cip="10.89.10.85" ;;
    *) read -rp "Enter IP for ${cname}: " cip ;;
  esac
  read -rp "Container name (default: ${cname}): " input_cname
  cname="${input_cname:-${cname}}"
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    cip="${TAILSCALE_IP}"
    echo "  Using Tailscale IP: ${cip}"
  else
    read -rp "IP address (default: ${cip}): " input_cip
    cip="${input_cip:-${cip}}"
  fi
  local inst_img="shadowweb/${sld}:latest"
  echo "DEBUG SLD: sld='$sld' cname='$cname' cip='$cip' img='$inst_img'" >&2
  deploy_container "${cname}" "${inst_img}" "dns-net" "${cip}" ""
}

setup_role_postgres() {
  local result
  result=$(ask_main_or_secondary "PostgreSQL" "registry-db" "10.89.20.10")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "registry-db" "${ROLE_IMAGE[postgres]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "registry-db" "${ROLE_IMAGE[postgres]}" "registry-net" "10.89.20.10" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[postgres]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[postgres]}" "registry-net" "${cip}" ""
      fi
      ;;
  esac
}

setup_role_redis() {
  local result
  result=$(ask_main_or_secondary "Redis" "registry-redis" "10.89.20.11")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "registry-redis" "${ROLE_IMAGE[redis]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "registry-redis" "${ROLE_IMAGE[redis]}" "registry-net" "10.89.20.11" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[redis]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[redis]}" "registry-net" "${cip}" ""
      fi
      ;;
  esac
}

setup_role_registry_api() {
  local result
  result=$(ask_main_or_secondary "Registry API" "registry-api" "10.89.20.12")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "registry-api" "${ROLE_IMAGE[registry-api]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "registry-api" "${ROLE_IMAGE[registry-api]}" "registry-net" "10.89.20.12" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[registry-api]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[registry-api]}" "registry-net" "${cip}" ""
      fi
      ;;
  esac
}

setup_role_registrar_api() {
  local result
  result=$(ask_main_or_secondary "Registrar API" "registrar-api" "10.89.30.20")
  case "${result}" in
    main)
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "registrar-api" "${ROLE_IMAGE[registrar-api]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "registrar-api" "${ROLE_IMAGE[registrar-api]}" "hosting-net" "10.89.30.20" ""
      fi
      ;;
    secondary|*)
      local _rest="${result#*|}"
      local cname="${_rest%%|*}"
      local cip="${_rest##*|}"
      if [ "${DEPLOY_MODE}" = "multi" ]; then
        deploy_container "${cname}" "${ROLE_IMAGE[registrar-api]}" "host" "${TAILSCALE_IP}" ""
      else
        deploy_container "${cname}" "${ROLE_IMAGE[registrar-api]}" "hosting-net" "${cip}" ""
      fi
      ;;
  esac
}

# -----------------------------------------------------------------------------
# Actions
# -----------------------------------------------------------------------------
cmd_up() {
  ensure_podman
  init_state

  # --- Parse command-line arguments ---
  DEPLOY_TLD=""
  DEPLOY_SLD=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --tld) DEPLOY_TLD="$2"; shift 2 ;;
      --sld) DEPLOY_SLD="$2"; shift 2 ;;
      *) shift ;;
    esac
  done

  # --- Deployment mode selection ---
  if [ -n "${DEPLOY_TLD}" ] || [ -n "${DEPLOY_SLD}" ]; then
    DEPLOY_MODE="single"
    ok "Deployment mode: Single Host"
  else
    echo ""
  echo "=================================================================="
  echo -e "${CYAN}Shadow_Web Deployment Mode${NC}"
  echo "=================================================================="
  echo "  1) Single Host  - All containers on this Podman host (bridge networks)"
  echo "  2) Multi Host   - Each container on different server via Tailscale mesh"
  echo ""
  read -rp "Select deployment mode [1/2]: " deploy_mode_choice
  echo ""

  case "${deploy_mode_choice}" in
    2)
      DEPLOY_MODE="multi"
      detect_tailscale_ip
      if [ -z "${TAILSCALE_IP}" ]; then
        err "Tailscale IP not detected. Install Tailscale and run 'tailscale up' first."
        exit 1
      fi
      ok "Multi-host mode: Tailscale IP = ${TAILSCALE_IP}"
      ;;
    1|*)
      DEPLOY_MODE="single"
      ok "Single-host mode: Podman bridge networks"
      ;;
  esac
  fi

  create_networks
  build_all_images

  # Clean up any existing containers with our names
  for cname in root-a root-b resolver-01 resolver-02 tld-x-01 tld-web-01 tld-shop-01 tld-cloud-01 tld-mail-01 tld-dev-01 ns-example-x ns-shop-web ns-store-shop ns-cluster-cloud ns-secure-mail ns-lab-dev registry-db registry-redis registry-api registrar-api; do
    if container_exists "${cname}"; then
      log "Removing existing container: ${cname}"
      ${PODMAN} rm -f "${cname}" >/dev/null 2>&1 || true
    fi
  done

  echo ""
  echo "=================================================================="
  echo -e "${CYAN}Shadow_Web Interactive Setup${NC}"
  echo "=================================================================="
  echo "For each role, choose MAIN (primary) or SECONDARY (additional)."
  echo "You can skip any role and add it later."
  echo ""

  setup_role_root
  setup_role_resolver
  setup_role_tld
  setup_role_sld
  setup_role_postgres
  setup_role_redis
  setup_role_registry_api
  setup_role_registrar_api

  if [ "${DEPLOY_MODE}" = "single" ]; then
    log "Step 7: Deploy registry proxy (for registrar hardcoded IP compatibility)..."
    if container_exists "registry-proxy"; then
      ${PODMAN} rm -f "registry-proxy" >/dev/null 2>&1 || true
    fi
    # Proxy needs both networks: dns-net-legacy (for registrar hardcoded IP) and registry-net (to reach registry-api)
    ${PODMAN} network connect dns-net-legacy 2>/dev/null || true
    ${PODMAN} run -d \
      --name "registry-proxy" \
      --network "dns-net-legacy" \
      --ip "10.89.0.12" \
      docker.io/library/alpine:latest \
      sh -c "apk add -q socat >/dev/null 2>&1 && socat TCP-LISTEN:8080,fork TCP:10.89.20.12:8080" >/dev/null 2>&1
    ${PODMAN} network connect registry-net registry-proxy >/dev/null 2>&1 || true
    if container_running "registry-proxy"; then
      ok "Running: registry-proxy @ 10.89.0.12 (forwards to registry-api:8080)"
    else
      err "Failed: registry-proxy"
    fi
  else
    log "Multi-host mode: skipping registry proxy (Tailscale handles direct access)"
  fi

  log "Waiting for services to be ready..."
  sleep 5

  echo ""
  echo "=================================================================="
  ok "Shadow_Web setup complete!"
  echo "=================================================================="
  echo ""
  echo "Next steps:"
  echo "  1. Enable Tailscale Subnet Router at: https://login.tailscale.com/admin/machines"
  echo "  2. Run: ./deploy/setup.sh connect  (for all IPs and ports)"
  echo "  3. Run: ./deploy/setup.sh status   (to check containers)"
  echo ""
}

cmd_down() {
  ensure_podman
  init_state

  log "Stopping all Shadow_Web containers..."
  while IFS='=' read -r name _; do
    [ -z "${name}" ] && continue
    [[ "${name}" == \#* ]] && continue
    if container_exists "${name}"; then
      ${PODMAN} stop "${name}" >/dev/null 2>&1 && ok "Stopped: ${name}" || true
      ${PODMAN} rm "${name}" >/dev/null 2>&1 && ok "Removed: ${name}" || true
    fi
  done < "${STATE_FILE}"

  # Also stop any remaining role containers
  for cname in root-a root-b resolver-01 resolver-02 tld-x-01 tld-web-01 tld-shop-01 tld-cloud-01 tld-mail-01 tld-dev-01 ns-example-x ns-shop-web ns-store-shop ns-cluster-cloud ns-secure-mail ns-lab-dev registry-db registry-redis registry-api registrar-api registry-proxy; do
    if container_exists "${cname}"; then
      ${PODMAN} stop "${cname}" >/dev/null 2>&1
      ${PODMAN} rm "${cname}" >/dev/null 2>&1
    fi
  done

  log "Removing custom networks..."
  if [ "${DEPLOY_MODE}" = "single" ]; then
    for net in dns-net registry-net hosting-net dns-net-legacy; do
      if network_exists "${net}"; then
        ${PODMAN} network rm "${net}" >/dev/null 2>&1 && ok "Removed network: ${net}" || true
      fi
    done
  else
    log "Multi-host mode: no bridge networks to remove"
  fi

  ok "Teardown complete."
}

cmd_status() {
  ensure_podman
  echo ""
  echo "=================================================================="
  echo "  Shadow_Web Container Status"
  echo "=================================================================="
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    echo "  Deployment mode: Multi-host (Tailscale mesh)"
    echo "  This host Tailscale IP: ${TAILSCALE_IP}"
    echo ""
  fi
  printf "%-22s %-24s %-18s %-10s\n" "NAME" "IMAGE" "STATUS" "IP"
  echo "------------------------------------------------------------------"

  declare -A cname_to_ip=(
    ["root-a"]="10.89.10.2" ["root-b"]="10.89.10.3"
    ["resolver-01"]="10.89.10.10" ["resolver-02"]="10.89.10.11"
    ["tld-x-01"]="10.89.10.20" ["tld-web-01"]="10.89.10.30" ["tld-shop-01"]="10.89.10.40"
    ["tld-cloud-01"]="10.89.10.50" ["tld-mail-01"]="10.89.10.60" ["tld-dev-01"]="10.89.10.70"
    ["ns-example-x"]="10.89.10.80" ["ns-shop-web"]="10.89.10.81" ["ns-store-shop"]="10.89.10.82"
    ["ns-cluster-cloud"]="10.89.10.83" ["ns-secure-mail"]="10.89.10.84" ["ns-lab-dev"]="10.89.10.85"
    ["registry-db"]="10.89.20.10" ["registry-redis"]="10.89.20.11" ["registry-api"]="10.89.20.12"
    ["registrar-api"]="10.89.30.20"
  )

  for cname in "${!cname_to_ip[@]}"; do
    local status="absent"
    local ip="${cname_to_ip[${cname}]}"
    if container_running "${cname}"; then
      status="running"
    elif container_exists "${cname}"; then
      status="stopped"
    fi
    if [ "${DEPLOY_MODE}" = "multi" ]; then
      ip="${TAILSCALE_IP}"
    fi
    local image="${PODMAN} inspect --format '{{.Config.Image}}' ${cname} 2>/dev/null || echo 'unknown'"
    image=$(${PODMAN} inspect --format '{{.Config.Image}}' "${cname}" 2>/dev/null || echo "unknown")
    printf "%-22s %-24s %-15s %-10s\n" "${cname}" "${image}" "${status}" "${ip}"
  done
  echo "=================================================================="
  echo ""
}

cmd_connect() {
  ensure_podman
  echo ""
  echo "=================================================================="
  echo "  Shadow_Web — Connection Information"
  echo "=================================================================="
  echo ""
  echo "--- Deployment Mode: ${DEPLOY_MODE} ---"
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    echo "  Tailscale IP: ${TAILSCALE_IP}"
    echo "  All services listen on this Tailscale IP"
    echo ""
    echo "--- DNS Tier ---"
    echo "  Recursive Resolver: ${TAILSCALE_IP}:53 (tcp/udp)"
    echo "  Root-A:             ${TAILSCALE_IP}:53"
    echo "  TLD .x:             ${TAILSCALE_IP}:53"
    echo "  SLD example.x:      ${TAILSCALE_IP}:53"
    echo ""
    echo "--- Registry Tier ---"
    echo "  PostgreSQL:   ${TAILSCALE_IP}:5432 (registry_admin / tld_registry)"
    echo "  Redis:        ${TAILSCALE_IP}:6379"
    echo "  Registry API: ${TAILSCALE_IP}:8080"
    echo ""
    echo "--- Registrar Tier ---"
    echo "  Registrar API: ${TAILSCALE_IP}:9090"
  else
    echo "--- Tailscale ---"
    if command -v tailscale >/dev/null 2>&1; then
      local ts_ip ts_name
      ts_ip=$(tailscale ip -4 2>/dev/null || echo "N/A")
      ts_name=$(tailscale status --self 2>/dev/null | awk '{print $2}' | head -1 || echo "N/A")
      echo "  Tailscale IP:   ${ts_ip}"
      echo "  MagicDNS name:  ${ts_name}.ts.net"
      echo "  Admin console:  https://login.tailscale.com/admin/machines"
      echo "  Enable 'Subnet Router' for this host."
    else
      warn "Tailscale not installed."
    fi
    echo ""
    echo "--- DNS Tier (dns-net: 10.89.10.0/24) ---"
    echo "  Recursive Resolver: 10.89.10.10:53 (tcp/udp)"
    echo "  Root-A:             10.89.10.2:53"
    echo "  Root-B:             10.89.10.3:53"
    echo "  TLD .x:             10.89.10.20:53"
    echo "  TLD .web:           10.89.10.30:53"
    echo "  TLD .shop:          10.89.10.40:53"
    echo "  TLD .cloud:         10.89.10.50:53"
    echo "  TLD .mail:          10.89.10.60:53"
    echo "  TLD .dev:           10.89.10.70:53"
    echo "  SLD example.x:      10.89.10.80:53"
    echo "  SLD shop.web:       10.89.10.81:53"
    echo "  SLD store.shop:     10.89.10.82:53"
    echo "  SLD cluster.cloud:  10.89.10.83:53"
    echo "  SLD secure.mail:    10.89.10.84:53"
    echo "  SLD lab.dev:        10.89.10.85:53"
    echo ""
    echo "--- Registry Tier (registry-net: 10.89.20.0/24) ---"
    echo "  PostgreSQL:   10.89.20.10:5432 (registry_admin / tld_registry)"
    echo "  Redis:        10.89.20.11:6379"
    echo "  Registry API: 10.89.20.12:8080"
    echo ""
    echo "--- Registrar Tier (hosting-net: 10.89.30.0/24) ---"
    echo "  Registrar API: 10.89.30.20:9090"
  fi
  echo ""
  echo "--- Example commands ---"
  if [ "${DEPLOY_MODE}" = "multi" ]; then
    echo "  # Query DNS via Tailscale IP:"
    echo "  dig @${TAILSCALE_IP} example.x. A"
    echo ""
    echo "  # Register domain via registrar:"
    echo "  curl -X POST http://${TAILSCALE_IP}:9090/api/v1/register \\"
    echo "    -H 'Content-Type: application/json' \\"
    echo "    -d '{\"domain\":\"myapp\",\"tld\":\"x\",\"owner_org\":\"MyOrg\",\"owner_email\":\"admin@myapp.x\",\"nameservers\":[{\"hostname\":\"ns1.myapp.x\",\"ipv4\":\"10.89.10.90\"}]}'"
  else
    echo "  # Query DNS from inside dns-net:"
    echo "  podman run --rm --network dns-net alpine \\"
    echo "    sh -c 'apk add -q bind-tools && dig @10.89.10.10 example.x. A +short'"
    echo ""
    echo "  # Register domain via registrar:"
    echo "  curl -X POST http://10.89.30.20:9090/api/v1/register \\"
    echo "    -H 'Content-Type: application/json' \\"
    echo "    -d '{\"domain\":\"myapp\",\"tld\":\"x\",\"owner_org\":\"MyOrg\",\"owner_email\":\"admin@myapp.x\",\"nameservers\":[{\"hostname\":\"ns1.myapp.x\",\"ipv4\":\"10.89.10.90\"}]}'"
  fi
  echo ""
  echo "=================================================================="
}

# -----------------------------------------------------------------------------
# Main
# -----------------------------------------------------------------------------
cmd="${1:-up}"
case "${cmd}" in
  up)      cmd_up "$@" ;;
  down)    cmd_down ;;
  status)  cmd_status ;;
  connect) cmd_connect ;;
  *)
    echo "Usage: $0 {up|down|status|connect}"
    echo ""
    echo "  up       - Interactive setup: build images, choose main/secondary per role, deploy"
    echo "  down     - Stop and remove all containers and networks"
    echo "  status   - Show container status"
    echo "  connect  - Show connection information (IPs, ports, how to connect)"
    exit 1
    ;;
esac
