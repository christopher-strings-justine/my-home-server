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

generate_random_secret() {
  local bytes="${1:-16}"
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex "$bytes"
  elif command -v python3 >/dev/null 2>&1; then
    python3 -c "import secrets; print(secrets.token_hex(${bytes}))"
  else
    head -c "$bytes" /dev/urandom | od -An -tx1 | tr -d ' \n'
  fi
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
  local hint="Y/n"
  [[ "$default_ans" =~ ^[Nn]$ ]] && hint="y/N"
  local ans
  read -r -p "$prompt [$hint]: " ans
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

# Used by caller scripts (install.sh, stop.sh, uninstall.sh)
# shellcheck disable=SC2034
DOCKER_COMPOSE_CMD=(docker compose)
# shellcheck disable=SC2034
DOCKER_CMD=(docker)

ensure_dependencies() {
  local missing=()
  if ! command -v docker >/dev/null 2>&1; then
    missing+=("docker")
  fi

  if [[ ${#missing[@]} -gt 0 ]]; then
    echo "Missing required tools: ${missing[*]}"
    if command -v apt-get >/dev/null 2>&1; then
      sudo apt-get update
      if ! sudo apt-get install -y docker.io docker-compose-v2; then
        sudo apt-get install -y docker.io docker-compose-plugin
      fi
    elif command -v pacman >/dev/null 2>&1; then
      sudo pacman -Sy --noconfirm docker docker-compose
    elif command -v dnf >/dev/null 2>&1; then
      sudo dnf install -y docker docker-compose-plugin
    elif command -v zypper >/dev/null 2>&1; then
      sudo zypper install -y docker docker-compose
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
  ensure_dependencies
  if docker info >/dev/null 2>&1; then
    # shellcheck disable=SC2034
    DOCKER_CMD=(docker)
    # shellcheck disable=SC2034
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
    # shellcheck disable=SC2034
    DOCKER_CMD=(docker)
    # shellcheck disable=SC2034
    DOCKER_COMPOSE_CMD=(docker compose)
  elif sudo docker info >/dev/null 2>&1; then
    # shellcheck disable=SC2034
    DOCKER_CMD=(sudo docker)
    # shellcheck disable=SC2034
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
  val="${val//\$/\\\$}"
  val="${val//\`/\\\`}"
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

detect_tailscale_dns() {
  command -v tailscale >/dev/null 2>&1 || return 0
  if command -v python3 >/dev/null 2>&1; then
    tailscale status --json 2>/dev/null | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin)
    dns = (data.get("Self") or {}).get("DNSName") or ""
    print(dns.rstrip("."))
except Exception:
    pass
' || true
  fi
}

# Used by caller scripts (install.sh)
# shellcheck disable=SC2034
TAILSCALE_DETECTED_IP=""
# shellcheck disable=SC2034
TAILSCALE_DETECTED_DNS=""

setup_tailscale_host() {
  local auth_key="${1:-}"
  local non_interactive="${2:-0}"

  if ! command -v tailscale >/dev/null 2>&1; then
    echo "Installing Tailscale on host..."
    curl -fsSL https://tailscale.com/install.sh | sh
  fi

  local need_login=0
  if ! tailscale status >/dev/null 2>&1; then
    need_login=1
  elif [[ "$non_interactive" -eq 0 ]]; then
    echo "Tailscale appears connected on this host."
    if ! prompt_yes_no "Keep current Tailscale connection?" "Y"; then
      need_login=1
    fi
  fi

  if [[ "$need_login" -eq 1 ]]; then
    local -a ts_args=()
    if [[ -n "$auth_key" ]]; then
      ts_args+=(--auth-key="$auth_key")
    elif [[ "$non_interactive" -eq 0 ]]; then
      echo "Tailscale login method:"
      echo "  1) Browser login link (interactive) [default]"
      echo "  2) Paste Tailscale auth key"
      local auth_choice
      auth_choice="$(prompt_with_default "Login option" "1")"
      if [[ "$auth_choice" == "2" ]]; then
        read -r -s -p "Enter Tailscale auth key: " auth_key
        echo >&2
        [[ -n "$auth_key" ]] && ts_args+=(--auth-key="$auth_key")
      fi
      if prompt_yes_no "Enable Tailscale SSH access on this host (--ssh)?" "N"; then
        ts_args+=(--ssh)
      fi
    fi
    echo "Connecting host to Tailscale..."
    sudo tailscale up "${ts_args[@]}"
  fi

  # shellcheck disable=SC2034
  TAILSCALE_DETECTED_IP="$(tailscale ip -4 2>/dev/null | head -n1 || true)"
  # shellcheck disable=SC2034
  TAILSCALE_DETECTED_DNS="$(detect_tailscale_dns)"
  [[ -n "$TAILSCALE_DETECTED_IP" ]] && echo "Detected Tailscale IPv4: ${TAILSCALE_DETECTED_IP}"
  [[ -n "$TAILSCALE_DETECTED_DNS" ]] && echo "Detected Tailscale MagicDNS: ${TAILSCALE_DETECTED_DNS}"
}

configure_tailscale_serve() {
  local use_caddy="${1:-0}"
  local caddy_port="${2:-80}"
  local dash_port="${3:-}"
  local profiles="${4:-}"
  local pihole_port="${5:-8080}"
  local jellyfin_port="${6:-8096}"
  local navidrome_port="${7:-4533}"
  local scrutiny_port="${8:-8086}"
  local rclone_port="${9:-5572}"

  command -v tailscale >/dev/null 2>&1 || return 0

  if [[ "$use_caddy" == "1" ]]; then
    echo "Linking Tailscale HTTPS (443) -> Caddy (127.0.0.1:${caddy_port})..."
    sudo tailscale serve --bg --https=443 "http://127.0.0.1:${caddy_port}" || {
      echo "Warning: tailscale serve failed for Caddy; ensure HTTPS certificates are enabled in your tailnet." >&2
      return 0
    }
    if [[ ",${profiles}," == *",pihole,"* ]]; then
      sudo tailscale serve --bg --https="${pihole_port}" "http://127.0.0.1:${pihole_port}" >/dev/null 2>&1 || true
    fi
    if [[ ",${profiles}," == *",jellyfin,"* ]]; then
      sudo tailscale serve --bg --https="${jellyfin_port}" "http://127.0.0.1:${jellyfin_port}" >/dev/null 2>&1 || true
    fi
    if [[ ",${profiles}," == *",navidrome,"* ]]; then
      sudo tailscale serve --bg --https="${navidrome_port}" "http://127.0.0.1:${navidrome_port}" >/dev/null 2>&1 || true
    fi
    if [[ ",${profiles}," == *",scrutiny,"* ]]; then
      sudo tailscale serve --bg --https="${scrutiny_port}" "http://127.0.0.1:${scrutiny_port}" >/dev/null 2>&1 || true
    fi
    if [[ ",${profiles}," == *",rclone,"* ]]; then
      sudo tailscale serve --bg --https="${rclone_port}" "http://127.0.0.1:${rclone_port}" >/dev/null 2>&1 || true
    fi
  elif [[ -n "$dash_port" ]]; then
    echo "Linking Tailscale HTTPS (443) -> Dashboard (127.0.0.1:${dash_port})..."
    sudo tailscale serve --bg --https=443 "http://127.0.0.1:${dash_port}" || {
      echo "Warning: tailscale serve failed; ensure HTTPS certificates are enabled in your tailnet." >&2
    }
  fi
}

upsert_etc_hosts_block() {
  local snippet_file="$1"
  [[ -f "$snippet_file" ]] || return 0
  local tmp_file
  tmp_file="$(mktemp)"
  awk '
    /^# BEGIN my-home-server$/ { skip=1; next }
    /^# END my-home-server$/ { skip=0; next }
    !skip { print }
  ' /etc/hosts > "$tmp_file"
  {
    echo "# BEGIN my-home-server"
    cat "$snippet_file"
    echo "# END my-home-server"
  } >> "$tmp_file"
  sudo cp "$tmp_file" /etc/hosts
  rm -f "$tmp_file"
  echo "Updated /etc/hosts with local domain entries."
}

remove_etc_hosts_block() {
  [[ -f /etc/hosts ]] || return 0
  grep -Fq "# BEGIN my-home-server" /etc/hosts || return 0
  local tmp_file
  tmp_file="$(mktemp)"
  awk '
    /^# BEGIN my-home-server$/ { skip=1; next }
    /^# END my-home-server$/ { skip=0; next }
    !skip { print }
  ' /etc/hosts > "$tmp_file"
  sudo cp "$tmp_file" /etc/hosts
  rm -f "$tmp_file"
  echo "Removed my-home-server entries from /etc/hosts."
}

install_lazydocker_host() {
  if command -v lazydocker >/dev/null 2>&1; then
    echo "LazyDocker is already installed at $(command -v lazydocker)."
    return 0
  fi
  echo "Installing LazyDocker TUI on host (no Docker container)..."
  local install_dir="${HOME}/.local/bin"
  mkdir -p "$install_dir"
  DIR="$install_dir" curl -fsSL https://raw.githubusercontent.com/jesseduffield/lazydocker/master/scripts/install_update_linux.sh | bash
  echo "LazyDocker installed to ${install_dir}/lazydocker"
}
