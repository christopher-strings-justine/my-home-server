#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

NON_INTERACTIVE=0
SKIP_UP=0
DASHBOARD="glance"
APPS_LIST=""
HOST_IP="$(detect_host_ip)"
HOMELAB_DOMAIN="localhost"
DOMAIN_EXPLICIT=0
HOMELAB_SUBNET="172.28.0.0/24"
TZ_VAL="$(detect_timezone)"
PUID="$(id -u)"
PGID="$(id -g)"

# Optional Tailscale, /etc/hosts, and LazyDocker host integrations
TAILSCALE_MODE="prompt"       # prompt | enable | skip
TAILSCALE_SERVE_MODE="prompt" # prompt | enable | skip
TAILSCALE_AUTHKEY=""
TAILSCALE_DNS=""
LAZYDOCKER_MODE="prompt"      # prompt | enable | skip
WRITE_HOSTS_MODE="prompt"     # prompt | enable | skip

# Optional service overrides
GLANCE_PORT="3000"
GLANCE_WEATHER_LOCATION="New York, United States"
JELLYFIN_API_KEY=""
NAVIDROME_USER=""
NAVIDROME_PASS=""
HOMARR_PORT="7575"
HOMER_PORT="8085"
PIHOLE_PORT="8080"
PIHOLE_DNS_PORT="53"
PIHOLE_PASSWORD=""
PIHOLE_ETC_DIR="${ROOT_DIR}/data/pihole/etc-pihole"
PIHOLE_DNSMASQ_DIR="${ROOT_DIR}/data/pihole/etc-dnsmasq.d"
JELLYFIN_PORT="8096"
JELLYFIN_MEDIA_DIR="${ROOT_DIR}/data/media"
NAVIDROME_PORT="4533"
NAVIDROME_MUSIC_DIR="${ROOT_DIR}/data/music"
NAVIDROME_PLAYLISTS_DIR="${ROOT_DIR}/data/playlists"
SCRUTINY_PORT="8086"
RCLONE_PORT="5572"
RCLONE_USER="admin"
RCLONE_PASS=""
CLOUD_DATA_DIR="${ROOT_DIR}/data/cloud"
HOMARR_ENCRYPTION_KEY=""
CADDY_HTTP_PORT="80"
CADDY_HTTPS_PORT="443"

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Unified installer for my-home-server.
Strictly installs and runs ONLY the dashboard and services you select,
without touching unrelated Docker containers already on your host.

Options:
  --non-interactive            Run without interactive prompts
  --skip-up                    Generate .env & configs without starting containers
  --dashboard NAME             Dashboard: glance (default), homarr, homer, or none
  --apps LIST                  Comma-separated services: caddy,pihole,jellyfin,navidrome,scrutiny,rclone
  --host-ip IP                 Host LAN or Tailscale IP (default: auto-detected)
  --domain DOMAIN              Free local domain when Caddy/Pi-hole enabled (e.g. home.arpa)
  --subnet CIDR                Docker bridge subnet for homelab_net (default: 172.28.0.0/24)
  --tz TIMEZONE                Container timezone (default: host timezone)
  --puid UID                   Container user ID (default: current user)
  --pgid GID                   Container group ID (default: current group)
  --tailscale                  Enable host-side Tailscale setup
  --skip-tailscale             Skip Tailscale setup
  --tailscale-authkey KEY      Tailscale auth key for non-interactive login
  --tailscale-serve            Link Tailscale HTTPS (tailscale serve) to Caddy/dashboard
  --skip-tailscale-serve       Skip tailscale serve configuration
  --write-hosts                Write local domain entries to /etc/hosts (when Pi-hole not used)
  --skip-hosts                 Do not modify /etc/hosts
  --lazydocker                 Install host-side LazyDocker TUI
  --skip-lazydocker            Skip LazyDocker installation
  --jellyfin-media-dir PATH    Media directory for Jellyfin
  --navidrome-music-dir PATH   Music directory for Navidrome
  --navidrome-playlists-dir P  Playlists directory for Navidrome
  --cloud-data-dir PATH        Shared cloud sync/mount directory for Rclone
  --rclone-user USER           Rclone WebUI username (default: admin)
  --rclone-pass PASS           Rclone WebUI password (default: auto-generated)
  --pihole-password PASS       Pi-hole web password (default: auto-generated)
  --weather-location LOC       Glance Weather widget city/location
  --jellyfin-api-key KEY       Jellyfin API key for Glance Last Played / Most Viewed
  --navidrome-user USER        Navidrome username for Glance Last Played music
  --navidrome-pass PASS        Navidrome password for Glance Last Played music
  -h, --help                   Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --skip-up) SKIP_UP=1; shift ;;
    --dashboard) DASHBOARD="${2:?missing value for --dashboard}"; shift 2 ;;
    --apps) APPS_LIST="${2?missing value for --apps}"; shift 2 ;;
    --host-ip) HOST_IP="${2:?missing value for --host-ip}"; shift 2 ;;
    --domain) HOMELAB_DOMAIN="${2:?missing value for --domain}"; DOMAIN_EXPLICIT=1; shift 2 ;;
    --subnet) HOMELAB_SUBNET="${2:?missing value for --subnet}"; shift 2 ;;
    --tz) TZ_VAL="${2:?missing value for --tz}"; shift 2 ;;
    --puid) PUID="${2:?missing value for --puid}"; shift 2 ;;
    --pgid) PGID="${2:?missing value for --pgid}"; shift 2 ;;
    --tailscale) TAILSCALE_MODE="enable"; shift ;;
    --skip-tailscale) TAILSCALE_MODE="skip"; shift ;;
    --tailscale-authkey) TAILSCALE_AUTHKEY="${2:?missing value}"; TAILSCALE_MODE="enable"; shift 2 ;;
    --tailscale-serve) TAILSCALE_SERVE_MODE="enable"; shift ;;
    --skip-tailscale-serve) TAILSCALE_SERVE_MODE="skip"; shift ;;
    --write-hosts) WRITE_HOSTS_MODE="enable"; shift ;;
    --skip-hosts) WRITE_HOSTS_MODE="skip"; shift ;;
    --lazydocker) LAZYDOCKER_MODE="enable"; shift ;;
    --skip-lazydocker) LAZYDOCKER_MODE="skip"; shift ;;
    --jellyfin-media-dir) JELLYFIN_MEDIA_DIR="${2:?missing value}"; shift 2 ;;
    --navidrome-music-dir) NAVIDROME_MUSIC_DIR="${2:?missing value}"; shift 2 ;;
    --navidrome-playlists-dir) NAVIDROME_PLAYLISTS_DIR="${2:?missing value}"; shift 2 ;;
    --cloud-data-dir) CLOUD_DATA_DIR="${2:?missing value}"; shift 2 ;;
    --rclone-user) RCLONE_USER="${2:?missing value}"; shift 2 ;;
    --rclone-pass) RCLONE_PASS="${2:?missing value}"; shift 2 ;;
    --pihole-password) PIHOLE_PASSWORD="${2:?missing value}"; shift 2 ;;
    --weather-location) GLANCE_WEATHER_LOCATION="${2:?missing value}"; shift 2 ;;
    --jellyfin-api-key) JELLYFIN_API_KEY="${2:?missing value}"; shift 2 ;;
    --navidrome-user) NAVIDROME_USER="${2:?missing value}"; shift 2 ;;
    --navidrome-pass) NAVIDROME_PASS="${2:?missing value}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

DASHBOARD="${DASHBOARD,,}"
case "$DASHBOARD" in
  glance|homarr|homer|none) ;;
  *) echo "Invalid --dashboard: $DASHBOARD (expected: glance, homarr, homer, or none)" >&2; exit 1 ;;
esac

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  echo "=== my-home-server Installer ==="
  echo "Only the dashboard and services you select below will be installed and started."
  echo ""

  echo "Choose dashboard:"
  echo "  1) Glance (official glanceapp/glance) [default]"
  echo "  2) Homarr (official ghcr.io/homarr-labs/homarr)"
  echo "  3) Homer (official b4bz/homer)"
  echo "  4) None (no dashboard container)"
  dash_choice="$(prompt_with_default "Dashboard option" "1")"
  case "$dash_choice" in
    1|glance) DASHBOARD="glance" ;;
    2|homarr) DASHBOARD="homarr" ;;
    3|homer) DASHBOARD="homer" ;;
    4|none) DASHBOARD="none" ;;
    *) echo "Invalid dashboard selection: $dash_choice" >&2; exit 1 ;;
  esac

  selected_apps=()
  prompt_yes_no "Install Caddy reverse proxy (friendly local subdomains & Tailscale HTTPS proxy)?" "Y" && selected_apps+=("caddy")
  prompt_yes_no "Install Pi-hole (local DNS ad-blocker + free wildcard DNS for custom local names)?" "Y" && selected_apps+=("pihole")

  if [[ " ${selected_apps[*]:-} " == *" caddy "* || " ${selected_apps[*]:-} " == *" pihole "* ]]; then
    default_domain="$HOMELAB_DOMAIN"
    [[ "$DOMAIN_EXPLICIT" -eq 0 && "$default_domain" == "localhost" ]] && default_domain="home.arpa"
    HOMELAB_DOMAIN="$(prompt_with_default "Free local domain name (any name, e.g. home.arpa, mylab.lan)" "$default_domain")"
  fi

  if prompt_yes_no "Install Jellyfin (media server)?" "Y"; then
    selected_apps+=("jellyfin")
    JELLYFIN_MEDIA_DIR="$(prompt_with_default "Jellyfin media directory" "$JELLYFIN_MEDIA_DIR")"
  fi
  if prompt_yes_no "Install Navidrome (music server)?" "Y"; then
    selected_apps+=("navidrome")
    NAVIDROME_MUSIC_DIR="$(prompt_with_default "Navidrome music directory" "$NAVIDROME_MUSIC_DIR")"
    NAVIDROME_PLAYLISTS_DIR="$(prompt_with_default "Navidrome playlists directory" "$NAVIDROME_PLAYLISTS_DIR")"
  fi
  prompt_yes_no "Install Scrutiny (S.M.A.R.T. disk health telemetry)?" "N" && selected_apps+=("scrutiny")
  if prompt_yes_no "Install Rclone (online cloud disks: Google Drive, Dropbox, iCloud, OneDrive, S3)?" "N"; then
    selected_apps+=("rclone")
    CLOUD_DATA_DIR="$(prompt_with_default "Shared cloud disk directory" "$CLOUD_DATA_DIR")"
    RCLONE_USER="$(prompt_with_default "Rclone WebUI username" "$RCLONE_USER")"
    RCLONE_PASS="$(prompt_password_confirm "Rclone WebUI password")"
  fi
  APPS_LIST="$(IFS=','; echo "${selected_apps[*]:-}")"

  if [[ "$TAILSCALE_MODE" == "prompt" ]]; then
    if prompt_yes_no "Configure Tailscale VPN on this host (skippable)?" "N"; then
      TAILSCALE_MODE="enable"
    else
      TAILSCALE_MODE="skip"
    fi
  fi

  if [[ "$LAZYDOCKER_MODE" == "prompt" ]]; then
    if prompt_yes_no "Install LazyDocker TUI on host (no extra container)?" "N"; then
      LAZYDOCKER_MODE="enable"
    else
      LAZYDOCKER_MODE="skip"
    fi
  fi

  if [[ "$DASHBOARD" == "glance" ]]; then
    GLANCE_WEATHER_LOCATION="$(prompt_with_default "Glance Weather widget location" "$GLANCE_WEATHER_LOCATION")"
    if [[ " ${selected_apps[*]:-} " == *" jellyfin "* ]]; then
      if prompt_yes_no "Add Jellyfin API key now for Glance Last Played / Most Viewed videos?" "N"; then
        read -r -s -p "Enter Jellyfin API key: " JELLYFIN_API_KEY
        echo >&2
      fi
    fi
    if [[ " ${selected_apps[*]:-} " == *" navidrome "* ]]; then
      if prompt_yes_no "Add Navidrome login now for Glance Last Played music widget?" "N"; then
        NAVIDROME_USER="$(prompt_with_default "Navidrome username" "${NAVIDROME_USER:-admin}")"
        read -r -s -p "Enter Navidrome password: " NAVIDROME_PASS
        echo >&2
      fi
    fi
  fi
fi

validate_uint "$PUID" || { echo "Invalid PUID: $PUID" >&2; exit 1; }
validate_uint "$PGID" || { echo "Invalid PGID: $PGID" >&2; exit 1; }

ENV_FILE="${ROOT_DIR}/.env"
read_existing_env_var() {
  local key="$1"
  [[ -f "$ENV_FILE" ]] || return 0
  (
    set -a
    # shellcheck disable=SC1090
    source "$ENV_FILE"
    printf '%s' "${!key:-}"
  )
}

# Preserve existing secrets from .env only when not specified via CLI/prompt
[[ -z "$HOMARR_ENCRYPTION_KEY" ]] && HOMARR_ENCRYPTION_KEY="$(read_existing_env_var HOMARR_ENCRYPTION_KEY)"
[[ -z "$PIHOLE_PASSWORD" ]] && PIHOLE_PASSWORD="$(read_existing_env_var PIHOLE_PASSWORD)"
[[ -z "$RCLONE_PASS" ]] && RCLONE_PASS="$(read_existing_env_var RCLONE_PASS)"
[[ -z "$JELLYFIN_API_KEY" ]] && JELLYFIN_API_KEY="$(read_existing_env_var JELLYFIN_API_KEY)"
[[ -z "$NAVIDROME_USER" ]] && NAVIDROME_USER="$(read_existing_env_var NAVIDROME_USER)"
[[ -z "$NAVIDROME_PASS" ]] && NAVIDROME_PASS="$(read_existing_env_var NAVIDROME_PASS)"

contains_item() {
  local needle="$1"
  shift
  local item
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

# Build exact allowlisted COMPOSE_PROFILES
declare -a PROFILES_ARR=()
if [[ "$DASHBOARD" != "none" ]]; then
  PROFILES_ARR+=("$DASHBOARD")
fi

IFS=',' read -r -a RAW_APPS <<< "$APPS_LIST"
for app in "${RAW_APPS[@]:-}"; do
  app="$(echo "$app" | tr -d '[:space:]' | tr '[:upper:]' '[:lower:]')"
  [[ -z "$app" ]] && continue
  case "$app" in
    caddy|pihole|jellyfin|navidrome|scrutiny|rclone)
      if ! contains_item "$app" "${PROFILES_ARR[@]:-}"; then
        PROFILES_ARR+=("$app")
      fi
      ;;
    *)
      echo "Error: Unknown service in --apps: '$app'" >&2
      echo "Allowed services: caddy, pihole, jellyfin, navidrome, scrutiny, rclone" >&2
      exit 1
      ;;
  esac
done

COMPOSE_PROFILES="$(IFS=','; echo "${PROFILES_ARR[*]:-}")"

# Optional host-side Tailscale setup
TAILSCALE_ENABLED=0
if [[ "$TAILSCALE_MODE" == "enable" ]]; then
  setup_tailscale_host "$TAILSCALE_AUTHKEY" "$NON_INTERACTIVE"
  TAILSCALE_ENABLED=1
  TAILSCALE_DNS="$TAILSCALE_DETECTED_DNS"
  if [[ -n "$TAILSCALE_DETECTED_IP" ]]; then
    if [[ "$NON_INTERACTIVE" -eq 1 ]] || prompt_yes_no "Use Tailscale IP (${TAILSCALE_DETECTED_IP}) as primary HOST_IP for links & local DNS?" "Y"; then
      HOST_IP="$TAILSCALE_DETECTED_IP"
    fi
  fi
fi

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  HOST_IP="$(prompt_with_default "Confirm Host LAN/Tailscale IP for service links & local DNS" "$HOST_IP")"
fi

# Optional host-side LazyDocker installation
if [[ "$LAZYDOCKER_MODE" == "enable" ]]; then
  install_lazydocker_host
fi

USE_CADDY=0
SERVICE_BIND_IP="0.0.0.0"
if [[ ",${COMPOSE_PROFILES}," == *",caddy,"* ]]; then
  USE_CADDY=1
  SERVICE_BIND_IP="127.0.0.1"
fi

# Ensure required directories & secrets for selected profiles only
if [[ ",${COMPOSE_PROFILES}," == *",pihole,"* ]]; then
  ensure_dir "$PIHOLE_ETC_DIR" "$NON_INTERACTIVE" >/dev/null
  ensure_dir "$PIHOLE_DNSMASQ_DIR" "$NON_INTERACTIVE" >/dev/null
  if [[ -z "$PIHOLE_PASSWORD" ]]; then
    PIHOLE_PASSWORD="$(generate_random_secret 12)"
    echo "Generated Pi-hole web password (saved to .env)."
  fi
fi

if [[ ",${COMPOSE_PROFILES}," == *",jellyfin,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/jellyfin/config" 1 >/dev/null
  ensure_dir "${ROOT_DIR}/data/jellyfin/cache" 1 >/dev/null
  ensure_dir "$JELLYFIN_MEDIA_DIR" "$NON_INTERACTIVE" >/dev/null
fi

if [[ ",${COMPOSE_PROFILES}," == *",navidrome,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/navidrome" 1 >/dev/null
  ensure_dir "$NAVIDROME_MUSIC_DIR" "$NON_INTERACTIVE" >/dev/null
  ensure_dir "$NAVIDROME_PLAYLISTS_DIR" "$NON_INTERACTIVE" >/dev/null
fi

if [[ ",${COMPOSE_PROFILES}," == *",scrutiny,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/scrutiny/config" 1 >/dev/null
  ensure_dir "${ROOT_DIR}/data/scrutiny/influxdb" 1 >/dev/null
fi

if [[ ",${COMPOSE_PROFILES}," == *",rclone,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/rclone/config" 1 >/dev/null
  ensure_dir "$CLOUD_DATA_DIR" "$NON_INTERACTIVE" >/dev/null
  if [[ -z "$RCLONE_PASS" ]]; then
    RCLONE_PASS="$(generate_random_secret 12)"
    echo "Generated Rclone WebUI password (saved to .env)."
  fi
fi

if [[ ",${COMPOSE_PROFILES}," == *",homarr,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/homarr" 1 >/dev/null
  if [[ -z "$HOMARR_ENCRYPTION_KEY" ]]; then
    HOMARR_ENCRYPTION_KEY="$(generate_random_secret 32)"
    echo "Generated Homarr encryption key (saved to .env)."
  fi
fi

if [[ ",${COMPOSE_PROFILES}," == *",caddy,"* ]]; then
  ensure_dir "${ROOT_DIR}/data/caddy/data" 1 >/dev/null
  ensure_dir "${ROOT_DIR}/data/caddy/config" 1 >/dev/null
fi

JELLYFIN_PUB_URL="http://${HOST_IP}:${JELLYFIN_PORT}"
if [[ "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
  JELLYFIN_PUB_URL="http://jellyfin.${HOMELAB_DOMAIN}"
fi

upsert_env_var "$ENV_FILE" "COMPOSE_PROFILES" "$COMPOSE_PROFILES"
upsert_env_var "$ENV_FILE" "HOST_IP" "$HOST_IP"
upsert_env_var "$ENV_FILE" "HOMELAB_DOMAIN" "$HOMELAB_DOMAIN"
upsert_env_var "$ENV_FILE" "HOMELAB_SUBNET" "$HOMELAB_SUBNET"
upsert_env_var "$ENV_FILE" "TZ" "$TZ_VAL"
upsert_env_var "$ENV_FILE" "PUID" "$PUID"
upsert_env_var "$ENV_FILE" "PGID" "$PGID"
upsert_env_var "$ENV_FILE" "USE_CADDY" "$USE_CADDY"
upsert_env_var "$ENV_FILE" "DASHBOARD_BIND_IP" "0.0.0.0"
upsert_env_var "$ENV_FILE" "SERVICE_BIND_IP" "$SERVICE_BIND_IP"
upsert_env_var "$ENV_FILE" "GLANCE_PORT" "$GLANCE_PORT"
upsert_env_var "$ENV_FILE" "GLANCE_WEATHER_LOCATION" "$GLANCE_WEATHER_LOCATION"
upsert_env_var "$ENV_FILE" "JELLYFIN_API_KEY" "$JELLYFIN_API_KEY"
upsert_env_var "$ENV_FILE" "NAVIDROME_USER" "$NAVIDROME_USER"
upsert_env_var "$ENV_FILE" "NAVIDROME_PASS" "$NAVIDROME_PASS"
upsert_env_var "$ENV_FILE" "HOMARR_PORT" "$HOMARR_PORT"
upsert_env_var "$ENV_FILE" "HOMARR_ENCRYPTION_KEY" "$HOMARR_ENCRYPTION_KEY"
upsert_env_var "$ENV_FILE" "HOMER_PORT" "$HOMER_PORT"
upsert_env_var "$ENV_FILE" "CADDY_HTTP_PORT" "$CADDY_HTTP_PORT"
upsert_env_var "$ENV_FILE" "CADDY_HTTPS_PORT" "$CADDY_HTTPS_PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_DNS_PORT" "$PIHOLE_DNS_PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_PORT" "$PIHOLE_PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_PASSWORD" "$PIHOLE_PASSWORD"
upsert_env_var "$ENV_FILE" "PIHOLE_ETC_DIR" "$PIHOLE_ETC_DIR"
upsert_env_var "$ENV_FILE" "PIHOLE_DNSMASQ_DIR" "$PIHOLE_DNSMASQ_DIR"
upsert_env_var "$ENV_FILE" "JELLYFIN_PORT" "$JELLYFIN_PORT"
upsert_env_var "$ENV_FILE" "JELLYFIN_MEDIA_DIR" "$JELLYFIN_MEDIA_DIR"
upsert_env_var "$ENV_FILE" "JELLYFIN_PUBLISHED_URL" "$JELLYFIN_PUB_URL"
upsert_env_var "$ENV_FILE" "NAVIDROME_PORT" "$NAVIDROME_PORT"
upsert_env_var "$ENV_FILE" "NAVIDROME_MUSIC_DIR" "$NAVIDROME_MUSIC_DIR"
upsert_env_var "$ENV_FILE" "NAVIDROME_PLAYLISTS_DIR" "$NAVIDROME_PLAYLISTS_DIR"
upsert_env_var "$ENV_FILE" "SCRUTINY_PORT" "$SCRUTINY_PORT"
upsert_env_var "$ENV_FILE" "RCLONE_PORT" "$RCLONE_PORT"
upsert_env_var "$ENV_FILE" "RCLONE_USER" "$RCLONE_USER"
upsert_env_var "$ENV_FILE" "RCLONE_PASS" "$RCLONE_PASS"
upsert_env_var "$ENV_FILE" "CLOUD_DATA_DIR" "$CLOUD_DATA_DIR"
upsert_env_var "$ENV_FILE" "TAILSCALE_ENABLED" "$TAILSCALE_ENABLED"
upsert_env_var "$ENV_FILE" "TAILSCALE_DNS" "$TAILSCALE_DNS"

# Generate Glance, Homer, Caddyfile, free local DNS configs, and hardware/FUSE overrides
"${ROOT_DIR}/scripts/generate-configs.sh" "$ENV_FILE"

COMPOSE_ARGS=(--env-file "$ENV_FILE" -f "${ROOT_DIR}/compose.yml")
if [[ -f "${ROOT_DIR}/generated/compose.scrutiny-devices.yml" ]]; then
  COMPOSE_ARGS+=(-f "${ROOT_DIR}/generated/compose.scrutiny-devices.yml")
fi
if [[ -f "${ROOT_DIR}/generated/compose.rclone-fuse.yml" ]]; then
  COMPOSE_ARGS+=(-f "${ROOT_DIR}/generated/compose.rclone-fuse.yml")
fi

if [[ "$SKIP_UP" -eq 1 ]]; then
  echo "SKIP_UP=1: generated ${ENV_FILE} and service configs for profiles: ${COMPOSE_PROFILES:-none}"
  exit 0
fi

# Optional /etc/hosts update when Pi-hole is not used
if [[ "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" && ",${COMPOSE_PROFILES}," != *",pihole,"* ]]; then
  if [[ "$WRITE_HOSTS_MODE" == "enable" ]] || { [[ "$WRITE_HOSTS_MODE" == "prompt" && "$NON_INTERACTIVE" -eq 0 ]] && prompt_yes_no "Pi-hole is not selected. Add *.${HOMELAB_DOMAIN} entries to /etc/hosts on this machine?" "Y"; }; then
    upsert_etc_hosts_block "${ROOT_DIR}/generated/hosts.snippet"
  fi
fi

ensure_docker_running

# Strict container control: stop & remove any unselected homelab containers
# managed by this compose file, without touching unrelated user containers.
echo "Enforcing selected profiles (${COMPOSE_PROFILES:-none})..."
"${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "${ROOT_DIR}/compose.yml" --profile '*' down --remove-orphans || true

if [[ -n "$COMPOSE_PROFILES" ]]; then
  "${DOCKER_COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --remove-orphans
fi

unrelated="$("${DOCKER_CMD[@]}" ps --filter "label!=com.docker.compose.project=$(basename "$ROOT_DIR")" --format '{{.Names}}' 2>/dev/null || true)"
if [[ -n "$unrelated" ]]; then
  echo "Preserved unrelated host containers:"
  while IFS= read -r cname; do
    [[ -n "$cname" ]] && echo "  - ${cname}"
  done <<< "$unrelated"
fi

# Link Tailscale HTTPS (tailscale serve) to Caddy / active services after containers are up
if [[ "$TAILSCALE_ENABLED" -eq 1 ]]; then
  dash_port=""
  [[ "$DASHBOARD" == "glance" ]] && dash_port="$GLANCE_PORT"
  [[ "$DASHBOARD" == "homarr" ]] && dash_port="$HOMARR_PORT"
  [[ "$DASHBOARD" == "homer" ]] && dash_port="$HOMER_PORT"

  if [[ "$TAILSCALE_SERVE_MODE" == "enable" ]] || { [[ "$TAILSCALE_SERVE_MODE" == "prompt" && "$NON_INTERACTIVE" -eq 0 ]] && prompt_yes_no "Link Tailscale HTTPS (tailscale serve) to Caddy and selected services?" "Y"; }; then
    configure_tailscale_serve "$USE_CADDY" "$CADDY_HTTP_PORT" "$dash_port" "$COMPOSE_PROFILES" "$PIHOLE_PORT" "$JELLYFIN_PORT" "$NAVIDROME_PORT" "$SCRUTINY_PORT" "$RCLONE_PORT"
  fi
fi

# Interactive Rclone cloud authentication & optional live mount/sync
if [[ "$NON_INTERACTIVE" -eq 0 && ",${COMPOSE_PROFILES}," == *",rclone,"* ]]; then
  echo ""
  echo "=== Rclone Online Cloud Disk Setup ==="
  existing_remotes="$("${DOCKER_CMD[@]}" exec rclone rclone listremotes 2>/dev/null || true)"
  if [[ -n "$existing_remotes" ]]; then
    echo "Existing Rclone remotes:"
    echo "$existing_remotes"
  else
    echo "No cloud remotes configured yet (Google Drive, Dropbox, iCloud, OneDrive, S3, etc.)."
  fi

  if prompt_yes_no "Authenticate/add a cloud storage remote interactively now?" "Y"; then
    echo "Tip: On a headless/SSH server, select 'n' for auto-config during OAuth and run 'rclone authorize <provider>' on your laptop to paste the token."
    "${DOCKER_CMD[@]}" exec -it rclone rclone config
    existing_remotes="$("${DOCKER_CMD[@]}" exec rclone rclone listremotes 2>/dev/null || true)"
  fi

  if [[ -n "$existing_remotes" && -f "${ROOT_DIR}/generated/compose.rclone-fuse.yml" ]]; then
    if prompt_yes_no "Mount a configured remote live into ${CLOUD_DATA_DIR} inside the rclone container?" "N"; then
      echo "Available remotes:"
      echo "$existing_remotes"
      first_remote="$(printf '%s\n' "$existing_remotes" | head -n1)"
      remote_pick="$(prompt_with_default "Remote name to mount (include trailing ':')" "$first_remote")"
      mount_sub="$(echo "${remote_pick%:}" | tr -cd '[:alnum:]_-')"
      mount_sub="$(prompt_with_default "Folder name inside ${CLOUD_DATA_DIR}" "${mount_sub:-cloud}")"
      mkdir -p "${CLOUD_DATA_DIR}/${mount_sub}"
      "${DOCKER_CMD[@]}" exec rclone sh -c 'grep -q "^user_allow_other" /etc/fuse.conf 2>/dev/null || echo "user_allow_other" >> /etc/fuse.conf'
      "${DOCKER_CMD[@]}" exec rclone rclone mount "${remote_pick}" "/data/${mount_sub}" \
        --vfs-cache-mode writes --allow-other --uid "${PUID}" --gid "${PGID}" --daemon
      echo "Mounted ${remote_pick} -> ${CLOUD_DATA_DIR}/${mount_sub} (visible at /cloud/${mount_sub} in Jellyfin/Navidrome)."
    fi
  fi
fi

echo ""
echo "=== my-home-server Active ==="
echo "Selected profiles: ${COMPOSE_PROFILES:-none}"
if [[ "$DASHBOARD" == "glance" ]]; then
  echo "Glance Dashboard: http://${HOST_IP}:${GLANCE_PORT}"
elif [[ "$DASHBOARD" == "homarr" ]]; then
  echo "Homarr Dashboard: http://${HOST_IP}:${HOMARR_PORT}"
elif [[ "$DASHBOARD" == "homer" ]]; then
  echo "Homer Dashboard:  http://${HOST_IP}:${HOMER_PORT}"
fi
if [[ "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
  echo "Local Domain:     http://home.${HOMELAB_DOMAIN}"
fi
if [[ "$TAILSCALE_ENABLED" -eq 1 && -n "$TAILSCALE_DNS" ]]; then
  echo "Tailscale HTTPS:  https://${TAILSCALE_DNS}"
fi
if [[ ",${COMPOSE_PROFILES}," == *",pihole,"* && "$HOMELAB_DOMAIN" != "localhost" ]]; then
  echo "Free Local DNS:   Pi-hole wildcard active for *.${HOMELAB_DOMAIN} -> ${HOST_IP}"
  echo "                  Point your router DNS (LAN) or Tailscale Split DNS (${HOMELAB_DOMAIN}) to ${HOST_IP}."
fi
if [[ ",${COMPOSE_PROFILES}," == *",rclone,"* ]]; then
  echo "Rclone WebUI:     http://${HOST_IP}:${RCLONE_PORT} (user: ${RCLONE_USER})"
  echo "Add/edit cloud remotes anytime via: docker exec -it rclone rclone config"
fi
echo "Note: Unrelated Docker containers outside my-home-server were left untouched."
