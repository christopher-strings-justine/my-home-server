#!/usr/bin/env bash
set -euo pipefail

normalize_path() {
  local p="$1"
  while [[ "$p" != "/" && "$p" == */ ]]; do
    p="${p%/}"
  done
  printf '%s' "$p"
}

detect_timezone() {
  local tz=""
  if command -v timedatectl >/dev/null 2>&1; then
    tz="$(timedatectl show --property=Timezone --value 2>/dev/null || true)"
  fi
  if [[ -z "$tz" && -f /etc/timezone ]]; then
    tz="$(tr -d '[:space:]' < /etc/timezone 2>/dev/null || true)"
  fi
  if [[ -z "$tz" && -L /etc/localtime ]]; then
    local target
    target="$(readlink -f /etc/localtime 2>/dev/null || true)"
    if [[ "$target" == *zoneinfo/* ]]; then
      tz="${target#*zoneinfo/}"
    fi
  fi
  printf '%s' "${tz:-UTC}"
}

detect_host_ip() {
  local ip=""
  if command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
  fi
  if [[ -z "$ip" ]] && command -v ip >/dev/null 2>&1; then
    ip="$(ip route get 1.1.1.1 2>/dev/null | awk '/src/ {for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1 || true)"
  fi
  printf '%s' "${ip:-127.0.0.1}"
}

validate_port() {
  local port="$1"
  [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1 && port <= 65535 ))
}

validate_uint() {
  local val="$1"
  [[ "$val" =~ ^[0-9]+$ ]]
}

ensure_dir() {
  local dir="$1"
  local non_interactive="${2:-0}"
  dir="$(normalize_path "$dir")"
  if [[ -d "$dir" ]]; then
    printf '%s' "$dir"
    return 0
  fi
  if [[ "$non_interactive" -eq 1 ]]; then
    mkdir -p "$dir"
    printf '%s' "$dir"
    return 0
  fi
  local ans
  read -r -p "Directory '$dir' does not exist. Create it? [Y/n]: " ans
  if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
    mkdir -p "$dir"
    printf '%s' "$dir"
    return 0
  fi
  echo "Aborted: directory '$dir' was not created." >&2
  return 1
}

prompt_with_default() {
  local prompt="$1"
  local default_val="$2"
  local var_out
  read -r -p "$prompt [default: $default_val]: " var_out
  if [[ -z "$var_out" ]]; then
    printf '%s' "$default_val"
  else
    printf '%s' "$var_out"
  fi
}

prompt_yes_no() {
  local prompt="$1"
  local default_ans="${2:-Y}"
  local ans
  read -r -p "$prompt [Y/n]: " ans
  if [[ -z "$ans" ]]; then
    [[ "$default_ans" =~ ^[Yy]$ ]]
  else
    [[ "$ans" =~ ^[Yy]$ ]]
  fi
}

prompt_password_confirm() {
  local prompt="$1"
  local p1=""
  local p2=""
  while true; do
    read -r -s -p "$prompt [default: auto-generated]: " p1
    echo >&2
    if [[ -z "$p1" ]]; then
      printf '%s' ""
      return 0
    fi
    read -r -s -p "Re-enter password to confirm: " p2
    echo >&2
    if [[ "$p1" == "$p2" ]]; then
      printf '%s' "$p1"
      return 0
    fi
    echo "Passwords do not match. Please try again." >&2
  done
}

DOCKER_COMPOSE_CMD=(docker compose)

ensure_dependencies() {
  local need_git="${1:-0}"
  local missing=()
  if [[ "$need_git" -eq 1 ]] && ! command -v git >/dev/null 2>&1; then
    missing+=("git")
  fi
  if ! command -v docker >/dev/null 2>&1; then
    missing+=("docker")
  fi

  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "Missing required tools: ${missing[*]}"
    if command -v apt-get >/dev/null 2>&1; then
      sudo apt-get update && sudo apt-get install -y git docker.io docker-compose-v2 || sudo apt-get install -y git docker.io docker-compose-plugin
    elif command -v pacman >/dev/null 2>&1; then
      sudo pacman -Sy --noconfirm git docker docker-compose
    elif command -v dnf >/dev/null 2>&1; then
      sudo dnf install -y git docker docker-compose-plugin
    elif command -v zypper >/dev/null 2>&1; then
      sudo zypper install -y git docker docker-compose
    else
      echo "Error: Unsupported package manager. Please install ${missing[*]} manually." >&2
      return 1
    fi
  fi

  if ! docker compose version >/dev/null 2>&1 && ! sudo docker compose version >/dev/null 2>&1; then
    echo "Error: Docker Compose v2 plugin ('docker compose') is required." >&2
    return 1
  fi
}

ensure_docker_running() {
  ensure_dependencies "${1:-0}"
  if docker info >/dev/null 2>&1; then
    DOCKER_COMPOSE_CMD=(docker compose)
    return 0
  fi

  if [[ ! -S /var/run/docker.sock ]]; then
    echo "Docker daemon is not running. Starting docker service..."
    if command -v systemctl >/dev/null 2>&1; then
      sudo systemctl enable --now docker
    elif command -v service >/dev/null 2>&1; then
      sudo service docker start
    fi
    for _ in 1 2 3 4 5; do
      [[ -S /var/run/docker.sock ]] && break
      sleep 1
    done
  fi

  if docker info >/dev/null 2>&1; then
    DOCKER_COMPOSE_CMD=(docker compose)
  elif sudo docker info >/dev/null 2>&1; then
    DOCKER_COMPOSE_CMD=(sudo docker compose)
    echo "Note: Using 'sudo docker compose' (run 'sudo usermod -aG docker \$USER' and re-login for rootless access)."
  else
    echo "Error: Docker daemon could not be started or reached at /var/run/docker.sock." >&2
    return 1
  fi
}

quote_env_value() {
  local val="$1"
  val="${val//\\/\\\\}"
  val="${val//\"/\\\"}"
  printf '"%s"' "$val"
}

upsert_env_var() {
  local env_file="$1"
  local key="$2"
  local val="$3"
  local quoted
  quoted="$(quote_env_value "$val")"
  touch "$env_file"
  local tmp_file
  tmp_file="$(mktemp)"
  awk -v k="$key" -v line="${key}=${quoted}" '
    BEGIN { found = 0 }
    $0 ~ ("^" k "=") {
      if (!found) { print line; found = 1 }
      next
    }
    { print }
    END { if (!found) print line }
  ' "$env_file" > "$tmp_file"
  mv "$tmp_file" "$env_file"
}
