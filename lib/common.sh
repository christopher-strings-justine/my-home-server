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
  dir="$(normalize_path "$dir")"
  if [[ ! -d "$dir" ]]; then
    if ! mkdir -p "$dir" 2>/dev/null; then
      if command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
        sudo mkdir -p "$dir"
        sudo chown "$(id -u):$(id -g)" "$dir"
      else
        mkdir -p "$dir"
      fi
    fi
  fi
  if [[ -d "$dir" && ! -w "$dir" ]] && command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
    sudo chown "$(id -u):$(id -g)" "$dir"
  fi
  printf '%s' "$dir"
}

port_in_use_tcp_udp() {
  local check_ip="$1"
  local port="$2"
  if command -v ss >/dev/null 2>&1; then
    if ss -H -tuln 2>/dev/null | awk -v ip="$check_ip" -v p=":${port}" '
      {
        addr=$5
        sub(/%[^:]*/, "", addr)
        if (addr == "0.0.0.0" p || addr == "*" p || addr == "[::]" p || addr == "::" p || addr == ip p) {
          found=1
        } else if (ip == "0.0.0.0" && length(addr) >= length(p) && substr(addr, length(addr) - length(p) + 1) == p) {
          found=1
        }
      }
      END { exit(found ? 0 : 1) }
    '; then
      return 0
    fi
    return 1
  fi
  return 1
}

# Used by caller scripts (install.sh)
# shellcheck disable=SC2034
PIHOLE_RESOLVED_BIND_IP="0.0.0.0"
# shellcheck disable=SC2034
PIHOLE_RESOLVED_PORT="53"
# shellcheck disable=SC2034
RESOLVED_FREE_PORT=""

resolve_free_port() {
  local bind_ip="${1:-0.0.0.0}"
  local req_port="$2"
  local label="${3:-service}"
  # shellcheck disable=SC2034
  RESOLVED_FREE_PORT="$req_port"
  command -v ss >/dev/null 2>&1 || return 0
  if ! port_in_use_tcp_udp "$bind_ip" "$req_port"; then
    return 0
  fi
  local offset cand
  for offset in $(seq 1 20); do
    cand=$((req_port + offset))
    if ! port_in_use_tcp_udp "$bind_ip" "$cand"; then
      # shellcheck disable=SC2034
      RESOLVED_FREE_PORT="$cand"
      echo "Note: Port ${req_port} is already in use on host; using ${label} port ${cand}." >&2
      return 0
    fi
  done
}

resolve_pihole_dns_binding() {
  local host_ip="$1"
  local req_port="${2:-53}"
  # shellcheck disable=SC2034
  PIHOLE_RESOLVED_BIND_IP="0.0.0.0"
  # shellcheck disable=SC2034
  PIHOLE_RESOLVED_PORT="$req_port"

  [[ "$req_port" != "53" ]] && return 0

  if command -v ss >/dev/null 2>&1; then
    local listeners=""
    listeners="$(ss -H -tuln 'sport = :53' 2>/dev/null | awk '{addr=$5; sub(/%[^:]*/, "", addr); print addr}' || true)"
    [[ -z "$listeners" ]] && return 0

    local has_wildcard=0
    if printf '%s\n' "$listeners" | grep -Eq '^(0\.0\.0\.0|\*|\[::\]|::):53$'; then
      has_wildcard=1
    fi

    # Often systemd-resolved holds only 127.0.0.53:53; binding specifically to HOST_IP avoids conflict
    if [[ "$has_wildcard" -eq 0 && -n "$host_ip" && "$host_ip" != "127.0.0.1" && "$host_ip" != "127.0.0.53" && "$host_ip" != "0.0.0.0" ]] && ! printf '%s\n' "$listeners" | grep -Fq "${host_ip}:53"; then
      # shellcheck disable=SC2034
      PIHOLE_RESOLVED_BIND_IP="$host_ip"
      # shellcheck disable=SC2034
      PIHOLE_RESOLVED_PORT="53"
      echo "Note: Host 127.0.0.53:53 is in use (e.g. systemd-resolved); binding Pi-hole DNS to ${host_ip}:53." >&2
      return 0
    fi

    # Port 53 unavailable; pick first free non-mDNS fallback port (skip 5353 used by Avahi/mDNS)
    local cand="" fallback_port="5354"
    for cand in 5354 5355 5380 5453 1053 15353; do
      if ! port_in_use_tcp_udp "0.0.0.0" "$cand"; then
        fallback_port="$cand"
        # shellcheck disable=SC2034
        PIHOLE_RESOLVED_BIND_IP="0.0.0.0"
        # shellcheck disable=SC2034
        PIHOLE_RESOLVED_PORT="$fallback_port"
        echo "Note: Port 53 on ${host_ip} is already in use; using Pi-hole DNS port ${fallback_port}." >&2
        return 0
      fi
    done

    # shellcheck disable=SC2034
    PIHOLE_RESOLVED_BIND_IP="0.0.0.0"
    # shellcheck disable=SC2034
    PIHOLE_RESOLVED_PORT="$fallback_port"
    echo "Note: Port 53 on ${host_ip} is already in use; using Pi-hole DNS port ${fallback_port}." >&2
  fi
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
  local use_qr="${3:-0}"
  local enable_ssh="${4:-0}"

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
    elif [[ "$use_qr" -eq 1 ]]; then
      ts_args+=(--qr)
    elif [[ "$non_interactive" -eq 0 ]]; then
      echo "Tailscale login method:"
      echo "  1) QR code in terminal (--qr) [default]"
      echo "  2) Browser login link"
      echo "  3) Paste Tailscale auth key"
      local auth_choice
      auth_choice="$(prompt_with_default "Login option" "1")"
      if [[ "$auth_choice" == "1" ]]; then
        ts_args+=(--qr)
      elif [[ "$auth_choice" == "3" ]]; then
        read -r -s -p "Enter Tailscale auth key: " auth_key
        echo >&2
        [[ -n "$auth_key" ]] && ts_args+=(--auth-key="$auth_key")
      fi
    fi

    if [[ "$enable_ssh" -eq 1 ]]; then
      ts_args+=(--ssh)
    elif [[ "$non_interactive" -eq 0 ]]; then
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

ensure_qrencode() {
  if command -v qrencode >/dev/null 2>&1; then
    return 0
  fi
  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update && sudo apt-get install -y qrencode >/dev/null 2>&1 || true
  elif command -v pacman >/dev/null 2>&1; then
    sudo pacman -Sy --noconfirm qrencode >/dev/null 2>&1 || true
  elif command -v dnf >/dev/null 2>&1; then
    sudo dnf install -y qrencode >/dev/null 2>&1 || true
  elif command -v zypper >/dev/null 2>&1; then
    sudo zypper install -y qrencode >/dev/null 2>&1 || true
  fi
}

print_qr_code() {
  local label="$1"
  local value="$2"
  echo ""
  echo "--- ${label} ---"
  echo "URL: ${value}"
  if command -v qrencode >/dev/null 2>&1; then
    qrencode -t ANSIUTF8 -m 1 "$value"
  elif command -v python3 >/dev/null 2>&1 && python3 -c "import qrcode" >/dev/null 2>&1; then
    python3 -c 'import sys, qrcode; qr = qrcode.QRCode(border=1); qr.add_data(sys.argv[1]); qr.print_ascii(invert=True)' "$value"
  else
    echo "(Install 'qrencode' to render scannable terminal QR codes.)"
  fi
}

print_service_qr_codes() {
  local env_file="$1"
  [[ -f "$env_file" ]] || return 0
  (
    set -a
    # shellcheck disable=SC1090
    source "$env_file"
    set +a

    local profiles="${COMPOSE_PROFILES:-}"
    local host_ip="${HOST_IP:-127.0.0.1}"
    local domain="${HOMELAB_DOMAIN:-localhost}"
    local url_mode="${URL_MODE:-direct}"
    local use_caddy="${USE_CADDY:-0}"
    local ts_dns="${TAILSCALE_DNS:-}"
    local ts_serve="${TAILSCALE_SERVE_ENABLED:-0}"

    svc_qr_url() {
      local sub="$1"
      local port="$2"
      local path="${3:-}"
      if [[ "$url_mode" == "custom-dns" && "$use_caddy" == "1" && "$domain" != "localhost" ]]; then
        printf 'http://%s.%s%s' "$sub" "$domain" "$path"
      elif [[ "$ts_serve" == "1" && -n "$ts_dns" ]]; then
        printf 'https://%s:%s%s' "$ts_dns" "$port" "$path"
      else
        printf 'http://%s:%s%s' "$host_ip" "$port" "$path"
      fi
    }

    echo ""
    echo "=== Phone Connect QR (Homelab Hub) ==="
    if [[ "$ts_serve" == "1" && -n "$ts_dns" && "$use_caddy" == "1" ]]; then
      print_qr_code "Tailscale HTTPS Homelab Dashboard" "https://${ts_dns}"
    elif [[ ",${profiles}," == *",glance,"* ]]; then
      print_qr_code "Glance Dashboard" "$(svc_qr_url "home" "${GLANCE_PORT:-3000}")"
    elif [[ ",${profiles}," == *",homarr,"* ]]; then
      print_qr_code "Homarr Dashboard" "$(svc_qr_url "home" "${HOMARR_PORT:-7575}")"
    elif [[ ",${profiles}," == *",homer,"* ]]; then
      print_qr_code "Homer Dashboard" "$(svc_qr_url "home" "${HOMER_PORT:-8085}")"
    else
      echo "No dashboard profile enabled; use the reachable server URLs below."
    fi

    echo ""
    echo "=== Phone / App Connection URLs (Symfonium, Jellyfin, Browser) ==="
    if [[ ",${profiles}," == *",jellyfin,"* ]]; then echo "  Jellyfin : $(svc_qr_url "jellyfin" "${JELLYFIN_PORT:-8096}")"; fi
    if [[ ",${profiles}," == *",navidrome,"* ]]; then echo "  Symfonium / Navidrome : $(svc_qr_url "navidrome" "${NAVIDROME_PORT:-4533}")"; fi
    if [[ ",${profiles}," == *",pihole,"* ]]; then echo "  Pi-hole Admin : $(svc_qr_url "pihole" "${PIHOLE_PORT:-8080}" "/admin")"; fi
    if [[ ",${profiles}," == *",rclone,"* ]]; then echo "  Rclone Cloud WebUI : $(svc_qr_url "cloud" "${RCLONE_PORT:-5572}") (user: ${RCLONE_USER:-admin})"; fi
    if [[ ",${profiles}," == *",scrutiny,"* ]]; then echo "  Scrutiny SMART : $(svc_qr_url "scrutiny" "${SCRUTINY_PORT:-8086}")"; fi
  )
}

print_important_summary() {
  local env_file="$1"
  [[ -f "$env_file" ]] || return 0
  (
    set -a
    # shellcheck disable=SC1090
    source "$env_file"
    set +a

    local bold="" cyan="" yellow="" green="" reset=""
    if [[ -t 1 ]]; then
      bold=$'\033[1m'
      cyan=$'\033[36m'
      yellow=$'\033[33m'
      green=$'\033[32m'
      reset=$'\033[0m'
    fi

    echo ""
    echo "${bold}${cyan}=== Important Credentials & Config Glimpse ===${reset}"
    echo "  Config File  : ${env_file}"
    echo "  Profiles     : ${COMPOSE_PROFILES:-none}"
    echo "  URL Mode     : ${URL_MODE:-direct} (Bind: ${SERVICE_BIND_IP:-0.0.0.0}) | Domain: ${HOMELAB_DOMAIN:-home.arpa}"
    echo "  Host IP      : ${HOST_IP:-127.0.0.1} | Tailscale: ${TAILSCALE_DNS:-disabled}"
    echo "  Weather      : ${GLANCE_WEATHER_LABEL:-${GLANCE_WEATHER_LOCATION:-unset}} (${GLANCE_WEATHER_UNITS:-metric}, ${GLANCE_HOUR_FORMAT:-24h}, ${GLANCE_FIRST_DAY:-monday})"
    if [[ ",${COMPOSE_PROFILES:-}," == *",pihole,"* ]]; then
      echo "  Pi-hole DNS  : ${PIHOLE_DNS_BIND_IP:-0.0.0.0}:${PIHOLE_DNS_PORT:-53}"
      echo "  ${bold}${yellow}Pi-hole Web  :${reset} ${green}pass=${PIHOLE_PASSWORD:-unset}${reset}"
    fi
    if [[ ",${COMPOSE_PROFILES:-}," == *",jellyfin,"* ]]; then
      echo "  ${bold}${yellow}Jellyfin     :${reset} ${green}user=${JELLYFIN_USER:-admin}  pass=${JELLYFIN_PASS:-[existing]}  api_key=${JELLYFIN_API_KEY:-[unset]}${reset}"
    fi
    if [[ ",${COMPOSE_PROFILES:-}," == *",navidrome,"* ]]; then
      echo "  ${bold}${yellow}Navidrome    :${reset} ${green}user=${NAVIDROME_USER:-[existing]}  pass=${NAVIDROME_PASS:-[existing]}${reset}"
    fi
    if [[ ",${COMPOSE_PROFILES:-}," == *",rclone,"* ]]; then
      echo "  ${bold}${yellow}Rclone WebUI :${reset} ${green}user=${RCLONE_USER:-admin}  pass=${RCLONE_PASS:-unset}${reset}  (dir: ${CLOUD_DATA_DIR:-./data/cloud})"
    fi
  )
}

clear_stale_tailscale_serve_ports() {
  command -v tailscale >/dev/null 2>&1 || return 0
  tailscale status >/dev/null 2>&1 || return 0
  local status_out=""
  status_out="$(tailscale serve status 2>/dev/null || true)"
  [[ -z "$status_out" || "$status_out" == *"No serve config"* ]] && return 0
  local p
  for p in "$@"; do
    [[ -z "$p" ]] && continue
    if printf '%s\n' "$status_out" | grep -q ":${p}"; then
      if command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
        sudo tailscale serve --https="$p" off >/dev/null 2>&1 || true
      fi
    fi
  done
}

configure_tailscale_serve() {
  local use_caddy="${1:-0}"
  local caddy_port="${2:-80}"
  local dash_port="${3:-}"

  command -v tailscale >/dev/null 2>&1 || return 0

  if [[ "$use_caddy" == "1" ]]; then
    echo "Linking Tailscale HTTPS (443) -> Caddy (127.0.0.1:${caddy_port})..."
    sudo tailscale serve --bg --https=443 "http://127.0.0.1:${caddy_port}" || {
      echo "Warning: tailscale serve failed for Caddy; ensure HTTPS certificates are enabled in your tailnet." >&2
      return 0
    }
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

# Used by caller scripts (install.sh, lib/menu.sh)
# shellcheck disable=SC2034
TUI_USE_CURSES=0

ensure_curses_tui() {
  local no_tui="${1:-0}"
  # shellcheck disable=SC2034
  TUI_USE_CURSES=0
  [[ "$no_tui" -eq 1 ]] && return 0
  [[ -t 0 && -t 1 ]] || return 0
  if command -v python3 >/dev/null 2>&1 && python3 -c "import curses" >/dev/null 2>&1; then
    # shellcheck disable=SC2034
    TUI_USE_CURSES=1
  fi
}

# Used by caller scripts (install.sh)
# shellcheck disable=SC2034
CAPTURED_NAVIDROME_USER=""
# shellcheck disable=SC2034
CAPTURED_NAVIDROME_PASS=""
# shellcheck disable=SC2034
CAPTURED_JELLYFIN_API_KEY=""

auto_capture_navidrome() {
  local port="${1:-4533}"
  local cur_user="${2:-}"
  local cur_pass="${3:-}"
  local non_interactive="${4:-0}"

  # shellcheck disable=SC2034
  CAPTURED_NAVIDROME_USER="$cur_user"
  # shellcheck disable=SC2034
  CAPTURED_NAVIDROME_PASS="$cur_pass"

  command -v python3 >/dev/null 2>&1 || return 0

  # Wait up to 15s for Navidrome /ping
  local ok=0
  for _ in $(seq 1 15); do
    if python3 -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:${port}/ping', timeout=1.5)" >/dev/null 2>&1; then
      ok=1
      break
    fi
    sleep 1
  done
  [[ "$ok" -eq 1 ]] || return 0

  # If already provided, keep as-is
  if [[ -n "$cur_user" && -n "$cur_pass" ]]; then
    return 0
  fi

  # Try creating initial admin user automatically if Navidrome is fresh
  local gen_pass=""
  gen_pass="$(generate_random_secret 12)"
  local created=""
  created="$(python3 -c '
import json, sys, urllib.request
url = f"http://127.0.0.1:{sys.argv[1]}/auth/createAdmin"
body = json.dumps({"username": "admin", "password": sys.argv[2]}).encode()
req = urllib.request.Request(url, data=body, headers={"Content-Type": "application/json"}, method="POST")
try:
    with urllib.request.urlopen(req, timeout=3) as resp:
        if 200 <= resp.status < 300:
            print("CREATED")
except Exception:
    pass
' "$port" "$gen_pass" || true)"

  if [[ "$created" == "CREATED" ]]; then
    # shellcheck disable=SC2034
    CAPTURED_NAVIDROME_USER="admin"
    # shellcheck disable=SC2034
    CAPTURED_NAVIDROME_PASS="$gen_pass"
    echo "Auto-created Navidrome admin user 'admin' (password saved to .env for Glance & Symfonium)."
    return 0
  fi

  if [[ "$non_interactive" -eq 0 ]]; then
    echo "Navidrome already has an admin user on disk."
    if prompt_yes_no "Enter existing Navidrome login now so Glance shows Last Played music?" "Y"; then
      local u="" p=""
      u="$(prompt_with_default "Navidrome username" "admin")"
      read -r -s -p "Navidrome password: " p
      echo >&2
      if [[ -n "$u" && -n "$p" ]]; then
        # shellcheck disable=SC2034
        CAPTURED_NAVIDROME_USER="$u"
        # shellcheck disable=SC2034
        CAPTURED_NAVIDROME_PASS="$p"
      fi
    fi
  fi
}

# Used by caller scripts (install.sh)
# shellcheck disable=SC2034
CAPTURED_JELLYFIN_USER=""
# shellcheck disable=SC2034
CAPTURED_JELLYFIN_PASS=""

auto_capture_jellyfin() {
  local data_dir="${1}"
  local port="${2:-8096}"
  local cur_key="${3:-}"
  local cur_user="${4:-admin}"
  local cur_pass="${5:-}"
  local non_interactive="${6:-0}"

  # shellcheck disable=SC2034
  CAPTURED_JELLYFIN_API_KEY="$cur_key"
  # shellcheck disable=SC2034
  CAPTURED_JELLYFIN_USER="${cur_user:-admin}"
  # shellcheck disable=SC2034
  CAPTURED_JELLYFIN_PASS="$cur_pass"
  [[ -n "$cur_key" ]] && return 0
  command -v python3 >/dev/null 2>&1 || return 0

  # 1. Inspect Jellyfin SQLite databases read-only for an existing Glance API key
  local db_key=""
  db_key="$(python3 -c '
import glob, os, sqlite3, sys
data_dir = sys.argv[1]
for db_path in sorted(glob.glob(os.path.join(data_dir, "*.db"))):
    try:
        conn = sqlite3.connect(f"file:{db_path}?mode=ro", uri=True)
        cur = conn.cursor()
        cur.execute("SELECT name FROM sqlite_master WHERE type=\"table\" AND name IN (\"ApiKeys\", \"Tokens\")")
        tables = [r[0] for r in cur.fetchall()]
        if "ApiKeys" in tables:
            cur.execute("SELECT AccessToken FROM ApiKeys ORDER BY (Name=\"Glance\") DESC LIMIT 1")
            row = cur.fetchone()
            if row and row[0]:
                print(row[0])
                conn.close()
                sys.exit(0)
        conn.close()
    except Exception:
        pass
' "$data_dir" || true)"

  if [[ -n "$db_key" ]]; then
    # shellcheck disable=SC2034
    CAPTURED_JELLYFIN_API_KEY="$db_key"
    echo "Auto-detected existing Jellyfin API key from database."
    return 0
  fi

  # 2. Wait briefly for Jellyfin API to respond
  local info_json=""
  for _ in $(seq 1 25); do
    info_json="$(python3 -c "import urllib.request; print(urllib.request.urlopen('http://127.0.0.1:${port}/System/Info/Public', timeout=2).read().decode())" 2>/dev/null || true)"
    [[ -n "$info_json" ]] && break
    sleep 1
  done
  [[ -n "$info_json" ]] || return 0

  local wizard_done=""
  wizard_done="$(python3 -c 'import json, sys; d=json.loads(sys.argv[1]); print("1" if d.get("StartupWizardCompleted") else "0")' "$info_json" 2>/dev/null || echo "0")"

  # 3. Automatically complete fresh Jellyfin startup wizard headlessly if needed
  if [[ "$wizard_done" != "1" ]]; then
    local jf_u="${cur_user:-admin}"
    local jf_p="${cur_pass}"
    if [[ -z "$jf_p" ]]; then
      jf_p="$(generate_random_secret 12)"
    fi
    local init_ok=""
    init_ok="$(python3 -c '
import json, sys, urllib.request
port, user, pwd = sys.argv[1], sys.argv[2], sys.argv[3]
base = f"http://127.0.0.1:{port}"
def post(path, payload):
    req = urllib.request.Request(
        f"{base}{path}",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=5) as r:
        return r.status
try:
    post("/Startup/Configuration", {"UICulture": "en-US", "MetadataCountryCode": "US", "PreferredMetadataLanguage": "en"})
    urllib.request.urlopen(f"{base}/Startup/User", timeout=5).read()
    post("/Startup/User", {"Name": user, "Password": pwd})
    post("/Startup/RemoteAccess", {"EnableRemoteAccess": True, "EnableAutomaticPortMapping": False})
    post("/Startup/Complete", {})
    print("OK")
except Exception:
    pass
' "$port" "$jf_u" "$jf_p" || true)"
    if [[ "$init_ok" == "OK" ]]; then
      # shellcheck disable=SC2034
      CAPTURED_JELLYFIN_USER="$jf_u"
      # shellcheck disable=SC2034
      CAPTURED_JELLYFIN_PASS="$jf_p"
      cur_user="$jf_u"
      cur_pass="$jf_p"
      wizard_done="1"
      echo "Auto-initialized Jellyfin admin '${jf_u}' (password saved to .env)."
    else
      echo "Note: Jellyfin startup wizard could not be auto-completed; finish in browser then re-run ./install.sh." >&2
      return 0
    fi
  fi

  _jellyfin_mint_key() {
    python3 -c '
import json, sys, urllib.request
port, user, pwd = sys.argv[1], sys.argv[2], sys.argv[3]
base = f"http://127.0.0.1:{port}"
auth_hdr = "MediaBrowser Client=\"my-home-server\", Device=\"Installer\", DeviceId=\"mhs-1\", Version=\"1.0.0\""
req = urllib.request.Request(
    f"{base}/Users/AuthenticateByName",
    data=json.dumps({"Username": user, "Pw": pwd}).encode(),
    headers={"Content-Type": "application/json", "Authorization": auth_hdr},
    method="POST",
)
try:
    with urllib.request.urlopen(req, timeout=5) as resp:
        tok = json.loads(resp.read().decode()).get("AccessToken", "")
except Exception:
    sys.exit(0)
if not tok:
    sys.exit(0)
tok_hdr = f"MediaBrowser Token=\"{tok}\""
try:
    req2 = urllib.request.Request(f"{base}/Auth/Keys?app=Glance", data=b"", headers={"Authorization": tok_hdr}, method="POST")
    urllib.request.urlopen(req2, timeout=5).read()
    req3 = urllib.request.Request(f"{base}/Auth/Keys", headers={"Authorization": tok_hdr})
    with urllib.request.urlopen(req3, timeout=5) as resp3:
        items = json.loads(resp3.read().decode()).get("Items") or []
        for it in reversed(items):
            if it.get("AppName") == "Glance" and it.get("AccessToken"):
                print(it["AccessToken"])
                sys.exit(0)
except Exception:
    pass
' "$1" "$2" "$3" || true
  }

  # 4. Try automatic key minting first if credentials are known
  if [[ -n "$cur_user" && -n "$cur_pass" ]]; then
    local auto_key=""
    auto_key="$(_jellyfin_mint_key "$port" "$cur_user" "$cur_pass")"
    if [[ -n "$auto_key" ]]; then
      # shellcheck disable=SC2034
      CAPTURED_JELLYFIN_API_KEY="$auto_key"
      echo "Auto-generated Jellyfin API key for Glance (saved to .env)."
      return 0
    fi
  fi

  if [[ "$non_interactive" -eq 0 ]]; then
    echo "Jellyfin is ready."
    if prompt_yes_no "Authenticate once with your existing Jellyfin user/pass to auto-generate a Glance API key?" "Y"; then
      local ju="" jp="" new_key=""
      ju="$(prompt_with_default "Jellyfin username" "${cur_user:-admin}")"
      read -r -s -p "Jellyfin password: " jp
      echo >&2
      new_key="$(_jellyfin_mint_key "$port" "$ju" "$jp")"
      if [[ -n "$new_key" ]]; then
        # shellcheck disable=SC2034
        CAPTURED_JELLYFIN_USER="$ju"
        # shellcheck disable=SC2034
        CAPTURED_JELLYFIN_PASS="$jp"
        # shellcheck disable=SC2034
        CAPTURED_JELLYFIN_API_KEY="$new_key"
        echo "Auto-generated Jellyfin API key for Glance (saved to .env)."
      else
        echo "Could not auto-create Jellyfin API key (check credentials or add JELLYFIN_API_KEY in .env later)." >&2
      fi
    fi
  fi
}
