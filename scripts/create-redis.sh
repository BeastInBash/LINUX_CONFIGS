#!/usr/bin/env bash
# create-redis.sh — Interactive TUI to spin up a Redis container in Docker

set -euo pipefail

# ─── Colors & Styles ────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
DIM='\033[2m'
BOLD='\033[1m'
RESET='\033[0m'

# ─── Helpers ─────────────────────────────────────────────────────────────────
term_width() { tput cols 2>/dev/null || echo 80; }

hr() {
  local char="${1:-─}"
  local color="${2:-$DIM}"
  printf "${color}"
  printf '%*s' "$(term_width)" '' | tr ' ' "${char}"
  printf "${RESET}\n"
}

banner() {
  clear
  local W
  W=$(term_width)
  echo
  hr "═" "$CYAN"
  printf "${BOLD}${CYAN}%*s${RESET}\n" $(( (W + 28) / 2 )) "🐳  Redis Docker Launcher  🔴"
  printf "${DIM}%*s${RESET}\n" $(( (W + 32) / 2 )) "Production-grade interactive setup"
  hr "═" "$CYAN"
  echo
}

section() {
  echo
  printf "${BOLD}${MAGENTA}▶  %s${RESET}\n" "$1"
  hr "─" "$DIM"
}

info()    { printf "  ${CYAN}ℹ  %s${RESET}\n" "$1"; }
success() { printf "  ${GREEN}✔  %s${RESET}\n" "$1"; }
warn()    { printf "  ${YELLOW}⚠  %s${RESET}\n" "$1"; }
error()   { printf "  ${RED}✖  %s${RESET}\n" "$1" >&2; }
fatal()   { error "$1"; echo; exit 1; }

prompt() {
  local label="$1"
  local default="$2"
  local var_name="$3"
  local secret="${4:-false}"

  if [[ "$secret" == "true" ]]; then
    printf "  ${BOLD}${WHITE}%-28s${RESET}${DIM}(hidden)${RESET} : " "$label"
    IFS= read -rs _input
    echo
  else
    printf "  ${BOLD}${WHITE}%-28s${RESET}${DIM}[${default}]${RESET} : " "$label"
    IFS= read -r _input
  fi

  [[ -z "$_input" && -n "$default" ]] && _input="$default"
  printf -v "$var_name" '%s' "$_input"
}

confirm() {
  local label="$1"
  local default="${2:-y}"
  local _ans
  local hint
  [[ "$default" == "y" ]] && hint="[Y/n]" || hint="[y/N]"
  printf "  ${BOLD}${WHITE}%-28s${RESET}${DIM}%s${RESET} : " "$label" "$hint"
  IFS= read -r _ans
  _ans="${_ans:-$default}"
  [[ "$_ans" =~ ^[Yy] ]]
}

menu() {
  local prompt_text="$1"
  shift
  local options=("$@")
  echo
  printf "  ${BOLD}${WHITE}%s${RESET}\n" "$prompt_text"
  local i=1
  for opt in "${options[@]}"; do
    printf "    ${CYAN}%2d)${RESET}  %s\n" "$i" "$opt"
    (( i++ )) || true
  done
  local choice
  local max="${#options[@]}"
  while true; do
    printf "  ${BOLD}${WHITE}Choice${RESET} ${DIM}[1-%d]${RESET} : " "$max"
    IFS= read -r choice
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= max )); then
      MENU_RESULT="${options[$((choice-1))]}"
      return
    fi
    warn "Enter a number between 1 and $max"
  done
}

spin() {
  local pid=$1
  local msg="${2:-Working…}"
  local frames=('⠋' '⠙' '⠹' '⠸' '⠼' '⠴' '⠦' '⠧' '⠇' '⠏')
  local i=0
  tput civis 2>/dev/null || true
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r  ${CYAN}%s${RESET}  %s  " "${frames[$i]}" "$msg"
    i=$(( (i+1) % ${#frames[@]} ))
    sleep 0.1
  done
  tput cnorm 2>/dev/null || true
  printf "\r%*s\r" "$(term_width)" ""
}

# ─── Prerequisite Checks ─────────────────────────────────────────────────────
check_prerequisites() {
  section "Checking Prerequisites"

  if ! command -v docker &>/dev/null; then
    fatal "Docker is not installed. Install from https://docs.docker.com/get-docker/"
  fi
  success "Docker found: $(docker --version | head -1)"

  if ! docker info &>/dev/null; then
    fatal "Docker daemon is not running. Start it: sudo systemctl start docker"
  fi
  success "Docker daemon is running"

  if ! docker ps &>/dev/null; then
    warn "Cannot connect to Docker socket — you may need to run with sudo"
    confirm "Continue anyway?" || exit 1
  fi
}

# ─── Gather Configuration ────────────────────────────────────────────────────
gather_config() {
  section "Container Configuration"

  local default_name="redis-$(date +%Y%m%d-%H%M%S)"
  prompt "Container name" "$default_name" CONTAINER_NAME
  CONTAINER_NAME="${CONTAINER_NAME// /-}"

  REMOVE_EXISTING=false
  if docker ps -a --format '{{.Names}}' | grep -qx "$CONTAINER_NAME"; then
    warn "Container '${CONTAINER_NAME}' already exists."
    if confirm "Remove existing container and recreate?"; then
      REMOVE_EXISTING=true
    else
      fatal "Choose a different name and rerun."
    fi
  fi

  menu "Redis image tag:" \
    "7.4 (latest stable)" \
    "7.2 (LTS)" \
    "6.2 (legacy)" \
    "Custom tag"

  case "$MENU_RESULT" in
    "7.4 (latest stable)") REDIS_TAG="7.4" ;;
    "7.2 (LTS)")           REDIS_TAG="7.2" ;;
    "6.2 (legacy)")        REDIS_TAG="6.2" ;;
    "Custom tag")          prompt "Enter tag (e.g. 7.4-alpine)" "7.4-alpine" REDIS_TAG ;;
  esac
  REDIS_IMAGE="redis:${REDIS_TAG}"

  section "Network & Port"
  prompt "Host port to expose Redis on" "6379" HOST_PORT

  if ! [[ "$HOST_PORT" =~ ^[0-9]+$ ]] || (( HOST_PORT < 1 || HOST_PORT > 65535 )); then
    fatal "Invalid port: ${HOST_PORT}"
  fi

  # Check if port is already in use (try ss first, fallback to netstat)
  local port_in_use=false
  if ss -tlnp 2>/dev/null | awk '{print $4}' | grep -qE ":${HOST_PORT}$"; then
    port_in_use=true
  elif netstat -tlnp 2>/dev/null | awk '{print $4}' | grep -qE ":${HOST_PORT}$"; then
    port_in_use=true
  fi

  if $port_in_use; then
    warn "Port ${HOST_PORT} appears to be in use on the host."
    confirm "Continue anyway?" || fatal "Choose a different port."
  fi

  menu "Docker network mode:" \
    "bridge (default, isolated)" \
    "host (share host network)" \
    "custom network"

  CUSTOM_NETWORK=""
  case "$MENU_RESULT" in
    "bridge"*) NETWORK_MODE="bridge" ;;
    "host"*)   NETWORK_MODE="host" ;;
    "custom"*)
      NETWORK_MODE="custom"
      local nets
      nets=$(docker network ls --format '{{.Name}}' | grep -v '^bridge$\|^host$\|^none$' | sort)
      if [[ -n "$nets" ]]; then
        info "Existing custom networks:"
        echo "$nets" | while IFS= read -r n; do printf "    ${DIM}%s${RESET}\n" "$n"; done
      fi
      prompt "Network name (created if missing)" "redis-net" CUSTOM_NETWORK
      ;;
  esac

  section "Authentication"
  REDIS_PASSWORD=""
  if confirm "Set a Redis password (requirepass)?"; then
    while true; do
      prompt "Password" "" REDIS_PASSWORD true
      if [[ -z "$REDIS_PASSWORD" ]]; then
        warn "Password cannot be empty."
        confirm "Skip password instead?" && break
      else
        local _pass2
        prompt "Confirm password" "" _pass2 true
        if [[ "$REDIS_PASSWORD" == "$_pass2" ]]; then
          success "Passwords match"
          break
        else
          error "Passwords do not match — try again"
        fi
      fi
    done
  fi

  section "Persistence"
  menu "Data persistence mode:" \
    "None (ephemeral — data lost on restart)" \
    "RDB snapshots (default Redis persistence)" \
    "AOF (append-only log, more durable)" \
    "RDB + AOF (maximum durability)"

  case "$MENU_RESULT" in
    "None"*)  PERSISTENCE="none" ;;
    "RDB s"*) PERSISTENCE="rdb"  ;;
    "AOF"*)   PERSISTENCE="aof"  ;;
    "RDB +"*) PERSISTENCE="both" ;;
  esac

  VOLUME_PATH=""
  if [[ "$PERSISTENCE" != "none" ]]; then
    if confirm "Mount a host directory for data?" "y"; then
      local default_vol="${HOME}/.local/share/redis/${CONTAINER_NAME}"
      prompt "Host data directory" "$default_vol" VOLUME_PATH
      mkdir -p "$VOLUME_PATH" || fatal "Cannot create directory: ${VOLUME_PATH}"
      success "Data directory ready: ${VOLUME_PATH}"
    fi
  fi

  section "Resource Limits"
  MEM_LIMIT=""
  if confirm "Set a memory limit?" "n"; then
    prompt "Memory limit (e.g. 256m, 1g)" "256m" MEM_LIMIT
    if ! [[ "$MEM_LIMIT" =~ ^[0-9]+[kmgKMG]?$ ]]; then
      warn "Unrecognised format '${MEM_LIMIT}' — skipping memory limit"
      MEM_LIMIT=""
    fi
  fi

  MAX_MEMORY_POLICY=""
  if confirm "Configure Redis eviction policy?" "n"; then
    menu "Eviction policy:" \
      "noeviction (error when full)" \
      "allkeys-lru (evict any key, LRU)" \
      "volatile-lru (evict TTL keys, LRU)" \
      "allkeys-lfu (evict any key, LFU)" \
      "allkeys-random (random eviction)" \
      "volatile-ttl (evict soonest-expiring)"

    case "$MENU_RESULT" in
      noeviction*)    MAX_MEMORY_POLICY="noeviction" ;;
      allkeys-lru*)   MAX_MEMORY_POLICY="allkeys-lru" ;;
      volatile-lru*)  MAX_MEMORY_POLICY="volatile-lru" ;;
      allkeys-lfu*)   MAX_MEMORY_POLICY="allkeys-lfu" ;;
      allkeys-random*)MAX_MEMORY_POLICY="allkeys-random" ;;
      volatile-ttl*)  MAX_MEMORY_POLICY="volatile-ttl" ;;
    esac
  fi

  section "Restart Policy"
  menu "Container restart policy:" \
    "no (never restart)" \
    "always (always restart)" \
    "unless-stopped (restart unless manually stopped)" \
    "on-failure (restart only on error)"

  case "$MENU_RESULT" in
    "no"*)             RESTART_POLICY="no" ;;
    "always"*)         RESTART_POLICY="always" ;;
    "unless-stopped"*) RESTART_POLICY="unless-stopped" ;;
    "on-failure"*)     RESTART_POLICY="on-failure" ;;
  esac

  section "Advanced Options"
  EXTRA_FLAGS=""
  if confirm "Disable protected-mode (needed for non-localhost access)?" "n"; then
    EXTRA_FLAGS+=" --protected-mode no"
  fi
  if confirm "Enable slow-log (log queries > 10ms)?" "n"; then
    EXTRA_FLAGS+=" --slowlog-log-slower-than 10000"
  fi
}

# ─── Show Summary ─────────────────────────────────────────────────────────────
show_summary() {
  echo
  hr "═" "$YELLOW"
  printf "${BOLD}${YELLOW}  Configuration Summary${RESET}\n"
  hr "═" "$YELLOW"

  local pw_display="${REDIS_PASSWORD:+set (hidden)}"
  pw_display="${pw_display:-(none)}"

  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Container name"   "$CONTAINER_NAME"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Redis image"       "$REDIS_IMAGE"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Host port"         "${HOST_PORT} → 6379"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Network"           "${CUSTOM_NETWORK:-$NETWORK_MODE}"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Password"          "$pw_display"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Persistence"       "$PERSISTENCE"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Data volume"       "${VOLUME_PATH:-(none)}"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Memory limit"      "${MEM_LIMIT:-(none)}"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Eviction policy"   "${MAX_MEMORY_POLICY:-(default)}"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Restart policy"    "$RESTART_POLICY"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Extra flags"       "${EXTRA_FLAGS:-(none)}"
  hr "═" "$YELLOW"
  echo
}

# ─── Build docker run Arguments ───────────────────────────────────────────────
build_docker_args() {
  DOCKER_ARGS=(
    --name "$CONTAINER_NAME"
    --restart "$RESTART_POLICY"
    --detach
  )

  if [[ "$NETWORK_MODE" != "host" ]]; then
    DOCKER_ARGS+=(-p "${HOST_PORT}:6379")
  fi

  if [[ "$NETWORK_MODE" == "custom" && -n "$CUSTOM_NETWORK" ]]; then
    DOCKER_ARGS+=(--network "$CUSTOM_NETWORK")
  elif [[ "$NETWORK_MODE" == "host" ]]; then
    DOCKER_ARGS+=(--network host)
  fi

  if [[ -n "$MEM_LIMIT" ]]; then
    DOCKER_ARGS+=(--memory "$MEM_LIMIT" --memory-swap "$MEM_LIMIT")
  fi

  if [[ -n "$VOLUME_PATH" ]]; then
    DOCKER_ARGS+=(-v "${VOLUME_PATH}:/data")
  fi

  DOCKER_ARGS+=(
    --label "created-by=create-redis.sh"
    --label "created-at=$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    "$REDIS_IMAGE"
    redis-server
  )

  [[ -n "$REDIS_PASSWORD" ]] && DOCKER_ARGS+=(--requirepass "$REDIS_PASSWORD")

  case "$PERSISTENCE" in
    rdb)  DOCKER_ARGS+=(--save "900 1" --save "300 10" --save "60 10000") ;;
    aof)  DOCKER_ARGS+=(--appendonly yes --appendfsync everysec) ;;
    both) DOCKER_ARGS+=(--save "900 1" --save "300 10" --save "60 10000"
                        --appendonly yes --appendfsync everysec) ;;
    none) DOCKER_ARGS+=(--save "") ;;
  esac

  [[ -n "$MAX_MEMORY_POLICY" ]] && DOCKER_ARGS+=(--maxmemory-policy "$MAX_MEMORY_POLICY")

  if [[ -n "$EXTRA_FLAGS" ]]; then
    read -ra _extra <<< "$EXTRA_FLAGS"
    DOCKER_ARGS+=("${_extra[@]}")
  fi
}

# ─── Launch Container ─────────────────────────────────────────────────────────
launch_container() {
  section "Launching Container"

  if [[ "$REMOVE_EXISTING" == true ]]; then
    info "Removing existing container '${CONTAINER_NAME}'…"
    docker rm -f "$CONTAINER_NAME" &>/dev/null || true
    success "Removed"
  fi

  if [[ "$NETWORK_MODE" == "custom" && -n "$CUSTOM_NETWORK" ]]; then
    if ! docker network inspect "$CUSTOM_NETWORK" &>/dev/null; then
      info "Creating Docker network '${CUSTOM_NETWORK}'…"
      docker network create "$CUSTOM_NETWORK" &>/dev/null
      success "Network created: ${CUSTOM_NETWORK}"
    else
      success "Network '${CUSTOM_NETWORK}' already exists"
    fi
  fi

  info "Pulling image ${REDIS_IMAGE} (if not cached)…"
  docker pull "$REDIS_IMAGE" &>/dev/null &
  local pull_pid=$!
  spin "$pull_pid" "Pulling ${REDIS_IMAGE}…"
  wait "$pull_pid" || fatal "Failed to pull image ${REDIS_IMAGE}"
  success "Image ready: ${REDIS_IMAGE}"

  info "Starting container…"
  local out
  if ! out=$(docker run "${DOCKER_ARGS[@]}" 2>&1); then
    error "docker run failed:"
    printf "  %s\n" "$out" >&2
    fatal "Container failed to start."
  fi
  CONTAINER_ID="${out:0:12}"
  success "Container started: ${CONTAINER_ID}"
}

# ─── Health Check ─────────────────────────────────────────────────────────────
health_check() {
  section "Health Check"
  info "Waiting for Redis to accept connections…"

  local attempts=0 max=30
  local ping_args=()
  [[ -n "$REDIS_PASSWORD" ]] && ping_args=(-a "$REDIS_PASSWORD")

  while (( attempts < max )); do
    (( attempts++ )) || true
    local result
    if result=$(docker exec "$CONTAINER_NAME" \
        redis-cli "${ping_args[@]}" --no-auth-warning ping 2>/dev/null); then
      if [[ "$result" == "PONG" ]]; then
        success "Redis is healthy (PONG received after ${attempts} attempt(s))"
        return 0
      fi
    fi
    sleep 0.5
    printf "  ${DIM}attempt %d/%d…${RESET}\r" "$attempts" "$max"
  done

  warn "Redis did not respond within ${max} attempts — it may still be starting"
  warn "Check: docker logs ${CONTAINER_NAME}"
}

# ─── Print Connection Info ────────────────────────────────────────────────────
print_connection_info() {
  local host="127.0.0.1"
  local port="$HOST_PORT"
  [[ "$NETWORK_MODE" == "host" ]] && port="6379"

  local url
  if [[ -n "$REDIS_PASSWORD" ]]; then
    url="redis://:${REDIS_PASSWORD}@${host}:${port}/0"
  else
    url="redis://${host}:${port}/0"
  fi

  echo
  hr "═" "$GREEN"
  printf "${BOLD}${GREEN}  ✔  Redis is up and running!${RESET}\n"
  hr "═" "$GREEN"
  echo
  printf "  ${BOLD}${WHITE}Connection URL${RESET}\n"
  printf "  ${BOLD}${CYAN}%s${RESET}\n" "$url"
  echo
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Container name"  "$CONTAINER_NAME"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Container ID"    "$CONTAINER_ID"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Host"            "${host}:${port}"
  printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Image"           "$REDIS_IMAGE"
  [[ -n "$REDIS_PASSWORD" ]] && \
    printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Password" "(see URL above)"
  [[ -n "$VOLUME_PATH" ]] && \
    printf "  ${DIM}%-24s${RESET} ${WHITE}%s${RESET}\n" "Data directory" "$VOLUME_PATH"
  echo
  hr "─" "$DIM"
  printf "  ${DIM}Useful commands:${RESET}\n\n"
  printf "  ${CYAN}docker logs -f %s${RESET}\n"      "$CONTAINER_NAME"
  printf "  ${CYAN}docker exec -it %s redis-cli" "$CONTAINER_NAME"
  [[ -n "$REDIS_PASSWORD" ]] && printf " ${CYAN}-a '%s'${RESET}" "$REDIS_PASSWORD"
  printf "${RESET}\n"
  printf "  ${CYAN}docker stop %s${RESET}\n"         "$CONTAINER_NAME"
  printf "  ${CYAN}docker rm   %s${RESET}\n"         "$CONTAINER_NAME"
  echo
  hr "═" "$GREEN"
  echo

  # Clipboard support
  local clip_cmd=""
  command -v wl-copy  &>/dev/null && clip_cmd="wl-copy"
  command -v xclip    &>/dev/null && clip_cmd="xclip -selection clipboard"
  command -v xsel     &>/dev/null && clip_cmd="xsel --clipboard --input"

  if [[ -n "$clip_cmd" ]]; then
    if confirm "Copy connection URL to clipboard?"; then
      printf '%s' "$url" | $clip_cmd
      success "Copied to clipboard"
    fi
  fi
}

# ─── Cleanup ──────────────────────────────────────────────────────────────────
cleanup() {
  local code=$?
  tput cnorm 2>/dev/null || true
  if (( code != 0 )); then
    echo
    error "Script exited with error (code ${code})"
    if [[ -n "${CONTAINER_NAME:-}" ]]; then
      if docker ps -q -f "name=^${CONTAINER_NAME}$" 2>/dev/null | grep -q .; then
        warn "Container '${CONTAINER_NAME}' may be in a partial state."
        warn "Inspect: docker logs ${CONTAINER_NAME}"
      fi
    fi
  fi
}
trap cleanup EXIT
trap 'echo; fatal "Interrupted by user."' INT TERM

# ─── Main ─────────────────────────────────────────────────────────────────────
main() {
  banner
  check_prerequisites
  gather_config
  show_summary

  confirm "Proceed with these settings?" || { info "Aborted. No changes made."; exit 0; }

  build_docker_args
  launch_container
  health_check
  print_connection_info
}

main "$@"
