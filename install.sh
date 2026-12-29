#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"
# shellcheck source=lib/menu.sh
source "${ROOT_DIR}/lib/menu.sh"

NON_INTERACTIVE=0
NO_TUI=0
SKIP_UP=0
PRINT_QR_ONLY=0
INTERNAL_ACTION=""
INTERNAL_STATE_FILE=""

DASHBOARD="glance"
APPS_LIST=""
APPS_SET_EXPLICIT=0
HOST_IP="$(detect_host_ip)"
LAN_IP="$HOST_IP"
TAILSCALE_IP=""
URL_MODE="direct"
HOMELAB_DOMAIN="localhost"
DOMAIN_EXPLICIT=0
HOMELAB_SUBNET="172.28.0.0/24"
TZ_VAL="$(detect_timezone)"
PUID="$(id -u)"
PGID="$(id -g)"

# Optional Tailscale, /etc/hosts, QR, and LazyDocker host integrations
TAILSCALE_MODE="prompt"       # prompt | enable | skip
TAILSCALE_SERVE_MODE="prompt" # prompt | enable | skip
TAILSCALE_SERVE_ENABLED=0
TAILSCALE_AUTHKEY=""
TAILSCALE_DNS=""
TAILSCALE_USE_QR=0
TAILSCALE_SSH=0
LAZYDOCKER_MODE="prompt"      # prompt | enable | skip
WRITE_HOSTS_MODE="prompt"     # prompt | enable | skip
QR_LOGIN_ENABLED=1

# Optional service & widget overrides
GLANCE_PORT="3000"
GLANCE_WEATHER_LOCATION="New York, United States"
GLANCE_WEATHER_LABEL="North America/United States/New York/New York"
GLANCE_WEATHER_UNITS="metric"
GLANCE_HOUR_FORMAT="24h"
GLANCE_FIRST_DAY="monday"
GLANCE_NEWS_FEEDS="world+tech"
GLANCE_COMMUNITY_FEEDS="selfh+dev"
JELLYFIN_API_KEY=""
JELLYFIN_USER="admin"
JELLYFIN_PASS=""
NAVIDROME_USER=""
NAVIDROME_PASS=""
HOMARR_PORT="7575"
HOMER_PORT="8085"
PIHOLE_PORT="8080"
PIHOLE_DNS_PORT="53"
PIHOLE_DNS_BIND_IP="0.0.0.0"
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

Archinstall-style split-pane TUI installer for my-home-server.
Strictly installs and runs ONLY the dashboard and services you select,
without touching unrelated Docker containers already on your host.

Options:
  --non-interactive            Run without interactive menu
  --no-tui                     Force plain numbered CLI menu instead of split-pane TUI
  --skip-up                    Generate .env & configs without starting containers
  --dashboard NAME             Dashboard: glance (default), homarr, homer, or none
  --apps LIST                  Comma-separated services: caddy,pihole,jellyfin,navidrome,scrutiny,rclone
  --url-mode MODE              direct (IP:port/Tailscale, default) or custom-dns (*.<domain>)
  --host-ip IP                 Host LAN or Tailscale IP (default: auto-detected)
  --domain DOMAIN              Free local domain (e.g. home.arpa, mylab.lan)
  --subnet CIDR                Docker bridge subnet for homelab_net (default: 172.28.0.0/24)
  --tz TIMEZONE                Container timezone (default: host timezone)
  --puid UID                   Container user ID (default: current user)
  --pgid GID                   Container group ID (default: current group)
  --tailscale                  Enable host-side Tailscale setup
  --skip-tailscale             Skip Tailscale setup
  --tailscale-qr               Authenticate Tailscale with terminal QR code (--qr)
  --tailscale-ssh              Enable Tailscale SSH (--ssh)
  --tailscale-authkey KEY      Tailscale auth key for non-interactive login
  --tailscale-serve            Link Tailscale HTTPS (tailscale serve) to Caddy/services
  --skip-tailscale-serve       Skip tailscale serve configuration
  --write-hosts                Write local domain entries to /etc/hosts (when Pi-hole not used)
  --skip-hosts                 Do not modify /etc/hosts
  --qr                         Print terminal Phone Connect / Tailscale QR after install
  --skip-qr                    Do not print terminal QR codes
  --print-qr                   Print Phone Connect QR & app endpoints for existing .env and exit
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
  --weather-units UNIT         Glance Weather units: metric or imperial
  --hour-format FMT            Glance clock/weather format: 24h or 12h
  --first-day DAY              Glance calendar first day: monday or sunday
  --news-feeds PRESET_OR_URL   Glance Hot News: world+tech, tech, world, or RSS URL
  --community-feeds P_OR_URL   Glance Community widget: selfh+dev, dev, or RSS URL
  --jellyfin-api-key KEY       Jellyfin API key for Glance Last Played / Most Viewed
  --navidrome-user USER        Navidrome username for Glance Last Played music
  --navidrome-pass PASS        Navidrome password for Glance Last Played music
  -h, --help                   Show this help message
EOF
}

QR_EXPLICIT=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --no-tui) NO_TUI=1; shift ;;
    --skip-up) SKIP_UP=1; shift ;;
    --print-qr) PRINT_QR_ONLY=1; shift ;;
    --internal-action) INTERNAL_ACTION="${2:?missing value}"; shift 2 ;;
    --state-file) INTERNAL_STATE_FILE="${2:?missing value}"; shift 2 ;;
    --dashboard) DASHBOARD="${2:?missing value for --dashboard}"; shift 2 ;;
    --apps) APPS_LIST="${2?missing value for --apps}"; APPS_SET_EXPLICIT=1; shift 2 ;;
    --url-mode) URL_MODE="${2:?missing value for --url-mode}"; shift 2 ;;
    --host-ip) HOST_IP="${2:?missing value for --host-ip}"; LAN_IP="$HOST_IP"; shift 2 ;;
    --domain) HOMELAB_DOMAIN="${2:?missing value for --domain}"; DOMAIN_EXPLICIT=1; shift 2 ;;
    --subnet) HOMELAB_SUBNET="${2:?missing value for --subnet}"; shift 2 ;;
    --tz) TZ_VAL="${2:?missing value for --tz}"; shift 2 ;;
    --puid) PUID="${2:?missing value for --puid}"; shift 2 ;;
    --pgid) PGID="${2:?missing value for --pgid}"; shift 2 ;;
    --tailscale) TAILSCALE_MODE="enable"; shift ;;
    --skip-tailscale) TAILSCALE_MODE="skip"; shift ;;
    --tailscale-qr) TAILSCALE_MODE="enable"; TAILSCALE_USE_QR=1; shift ;;
    --tailscale-ssh) TAILSCALE_MODE="enable"; TAILSCALE_SSH=1; shift ;;
    --tailscale-authkey) TAILSCALE_AUTHKEY="${2:?missing value}"; TAILSCALE_MODE="enable"; shift 2 ;;
    --tailscale-serve) TAILSCALE_SERVE_MODE="enable"; shift ;;
    --skip-tailscale-serve) TAILSCALE_SERVE_MODE="skip"; shift ;;
    --write-hosts) WRITE_HOSTS_MODE="enable"; shift ;;
    --skip-hosts) WRITE_HOSTS_MODE="skip"; shift ;;
    --qr) QR_LOGIN_ENABLED=1; QR_EXPLICIT=1; shift ;;
    --skip-qr) QR_LOGIN_ENABLED=0; QR_EXPLICIT=1; shift ;;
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
    --weather-units) GLANCE_WEATHER_UNITS="${2:?missing value}"; shift 2 ;;
    --hour-format) GLANCE_HOUR_FORMAT="${2:?missing value}"; shift 2 ;;
    --first-day) GLANCE_FIRST_DAY="${2:?missing value}"; shift 2 ;;
    --news-feeds) GLANCE_NEWS_FEEDS="${2:?missing value}"; shift 2 ;;
    --community-feeds) GLANCE_COMMUNITY_FEEDS="${2:?missing value}"; shift 2 ;;
    --jellyfin-api-key) JELLYFIN_API_KEY="${2:?missing value}"; shift 2 ;;
    --navidrome-user) NAVIDROME_USER="${2:?missing value}"; shift 2 ;;
    --navidrome-pass) NAVIDROME_PASS="${2:?missing value}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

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

preserve_existing_secrets() {
  if [[ -z "$HOMARR_ENCRYPTION_KEY" ]]; then HOMARR_ENCRYPTION_KEY="$(read_existing_env_var HOMARR_ENCRYPTION_KEY)"; fi
  if [[ -z "$PIHOLE_PASSWORD" ]]; then PIHOLE_PASSWORD="$(read_existing_env_var PIHOLE_PASSWORD)"; fi
  if [[ -z "$RCLONE_PASS" ]]; then RCLONE_PASS="$(read_existing_env_var RCLONE_PASS)"; fi
  if [[ -z "$JELLYFIN_API_KEY" ]]; then JELLYFIN_API_KEY="$(read_existing_env_var JELLYFIN_API_KEY)"; fi
  if [[ -z "$JELLYFIN_USER" ]]; then JELLYFIN_USER="$(read_existing_env_var JELLYFIN_USER)"; fi
  if [[ -z "$JELLYFIN_PASS" ]]; then JELLYFIN_PASS="$(read_existing_env_var JELLYFIN_PASS)"; fi
  if [[ -z "$NAVIDROME_USER" ]]; then NAVIDROME_USER="$(read_existing_env_var NAVIDROME_USER)"; fi
  if [[ -z "$NAVIDROME_PASS" ]]; then NAVIDROME_PASS="$(read_existing_env_var NAVIDROME_PASS)"; fi
}

contains_item() {
  local needle="$1"
  shift
  local item
  for item in "$@"; do
    [[ "$item" == "$needle" ]] && return 0
  done
  return 1
}

build_profiles_and_env() {
  validate_uint "$PUID" || { echo "Invalid PUID: $PUID" >&2; exit 1; }
  validate_uint "$PGID" || { echo "Invalid PGID: $PGID" >&2; exit 1; }
  preserve_existing_secrets

  local -a PROFILES_ARR=()
  if [[ "$DASHBOARD" != "none" ]]; then
    PROFILES_ARR+=("$DASHBOARD")
  fi

  local -a RAW_APPS=()
  IFS=',' read -r -a RAW_APPS <<< "$APPS_LIST"
  local app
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

  TAILSCALE_ENABLED=0
  if [[ "$TAILSCALE_MODE" == "enable" ]]; then
    TAILSCALE_ENABLED=1
    if [[ -n "$TAILSCALE_IP" ]]; then
      HOST_IP="$TAILSCALE_IP"
    fi
  fi

  if [[ "$TAILSCALE_ENABLED" -eq 1 && "$TAILSCALE_SERVE_MODE" == "enable" ]]; then
    TAILSCALE_SERVE_ENABLED=1
  else
    TAILSCALE_SERVE_ENABLED=0
  fi

  USE_CADDY=0
  SERVICE_BIND_IP="0.0.0.0"
  if [[ ",${COMPOSE_PROFILES}," == *",caddy,"* ]]; then
    USE_CADDY=1
    if [[ "$URL_MODE" == "custom-dns" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
      SERVICE_BIND_IP="127.0.0.1"
    fi
  fi

  ensure_dir "${ROOT_DIR}/data" >/dev/null
  ensure_dir "${ROOT_DIR}/generated" >/dev/null

  PIHOLE_DNS_BIND_IP="0.0.0.0"
  if [[ ",${COMPOSE_PROFILES}," == *",pihole,"* ]]; then
    ensure_dir "$PIHOLE_ETC_DIR" >/dev/null
    ensure_dir "$PIHOLE_DNSMASQ_DIR" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_pihole_dns_binding "$HOST_IP" "$PIHOLE_DNS_PORT"
      PIHOLE_DNS_BIND_IP="$PIHOLE_RESOLVED_BIND_IP"
      PIHOLE_DNS_PORT="$PIHOLE_RESOLVED_PORT"
      resolve_free_port "$SERVICE_BIND_IP" "$PIHOLE_PORT" "Pi-hole Web"
      PIHOLE_PORT="$RESOLVED_FREE_PORT"
    fi
    if [[ -z "$PIHOLE_PASSWORD" ]]; then
      PIHOLE_PASSWORD="$(generate_random_secret 12)"
      echo "Generated Pi-hole web password (saved to .env)."
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",jellyfin,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/jellyfin/config" >/dev/null
    ensure_dir "${ROOT_DIR}/data/jellyfin/cache" >/dev/null
    ensure_dir "$JELLYFIN_MEDIA_DIR" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_free_port "$SERVICE_BIND_IP" "$JELLYFIN_PORT" "Jellyfin"
      JELLYFIN_PORT="$RESOLVED_FREE_PORT"
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",navidrome,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/navidrome" >/dev/null
    ensure_dir "$NAVIDROME_MUSIC_DIR" >/dev/null
    ensure_dir "$NAVIDROME_PLAYLISTS_DIR" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_free_port "$SERVICE_BIND_IP" "$NAVIDROME_PORT" "Navidrome"
      NAVIDROME_PORT="$RESOLVED_FREE_PORT"
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",scrutiny,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/scrutiny/config" >/dev/null
    ensure_dir "${ROOT_DIR}/data/scrutiny/influxdb" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_free_port "$SERVICE_BIND_IP" "$SCRUTINY_PORT" "Scrutiny"
      SCRUTINY_PORT="$RESOLVED_FREE_PORT"
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",rclone,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/rclone/config" >/dev/null
    ensure_dir "$CLOUD_DATA_DIR" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_free_port "$SERVICE_BIND_IP" "$RCLONE_PORT" "Rclone WebUI"
      RCLONE_PORT="$RESOLVED_FREE_PORT"
    fi
    if [[ -z "$RCLONE_PASS" ]]; then
      RCLONE_PASS="$(generate_random_secret 12)"
      echo "Generated Rclone WebUI password (saved to .env)."
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",homarr,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/homarr" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      resolve_free_port "0.0.0.0" "$HOMARR_PORT" "Homarr"
      HOMARR_PORT="$RESOLVED_FREE_PORT"
    fi
    if [[ -z "$HOMARR_ENCRYPTION_KEY" ]]; then
      HOMARR_ENCRYPTION_KEY="$(generate_random_secret 32)"
      echo "Generated Homarr encryption key (saved to .env)."
    fi
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",glance,"* ]] && [[ "$SKIP_UP" -eq 0 ]]; then
    resolve_free_port "0.0.0.0" "$GLANCE_PORT" "Glance"
    GLANCE_PORT="$RESOLVED_FREE_PORT"
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",homer,"* ]] && [[ "$SKIP_UP" -eq 0 ]]; then
    resolve_free_port "0.0.0.0" "$HOMER_PORT" "Homer"
    HOMER_PORT="$RESOLVED_FREE_PORT"
  fi

  CADDY_HTTPS_BIND_IP="0.0.0.0"
  if [[ "$TAILSCALE_ENABLED" -eq 1 && "$TAILSCALE_SERVE_MODE" != "skip" ]]; then
    CADDY_HTTPS_BIND_IP="127.0.0.1"
  fi

  if [[ ",${COMPOSE_PROFILES}," == *",caddy,"* ]]; then
    ensure_dir "${ROOT_DIR}/data/caddy/data" >/dev/null
    ensure_dir "${ROOT_DIR}/data/caddy/config" >/dev/null
    if [[ "$SKIP_UP" -eq 0 ]]; then
      if [[ "$CADDY_HTTPS_BIND_IP" == "0.0.0.0" ]] && port_in_use_tcp_udp "0.0.0.0" "$CADDY_HTTPS_PORT" && ! port_in_use_tcp_udp "127.0.0.1" "$CADDY_HTTPS_PORT"; then
        CADDY_HTTPS_BIND_IP="127.0.0.1"
        echo "Note: Port ${CADDY_HTTPS_PORT} is already bound on an external interface; binding Caddy HTTPS to 127.0.0.1:${CADDY_HTTPS_PORT}." >&2
      fi
      resolve_free_port "0.0.0.0" "$CADDY_HTTP_PORT" "Caddy HTTP"
      CADDY_HTTP_PORT="$RESOLVED_FREE_PORT"
      resolve_free_port "$CADDY_HTTPS_BIND_IP" "$CADDY_HTTPS_PORT" "Caddy HTTPS"
      CADDY_HTTPS_PORT="$RESOLVED_FREE_PORT"
    fi
  fi

  JELLYFIN_PUB_URL="http://${HOST_IP}:${JELLYFIN_PORT}"
  if [[ "$URL_MODE" == "custom-dns" && "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
    JELLYFIN_PUB_URL="http://jellyfin.${HOMELAB_DOMAIN}"
  elif [[ "$TAILSCALE_SERVE_ENABLED" == "1" && -n "$TAILSCALE_DNS" ]]; then
    JELLYFIN_PUB_URL="https://${TAILSCALE_DNS}:${JELLYFIN_PORT}"
  fi

  upsert_env_var "$ENV_FILE" "COMPOSE_PROFILES" "$COMPOSE_PROFILES"
  upsert_env_var "$ENV_FILE" "HOST_IP" "$HOST_IP"
  upsert_env_var "$ENV_FILE" "URL_MODE" "$URL_MODE"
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
  upsert_env_var "$ENV_FILE" "GLANCE_WEATHER_LABEL" "$GLANCE_WEATHER_LABEL"
  upsert_env_var "$ENV_FILE" "GLANCE_WEATHER_UNITS" "$GLANCE_WEATHER_UNITS"
  upsert_env_var "$ENV_FILE" "GLANCE_HOUR_FORMAT" "$GLANCE_HOUR_FORMAT"
  upsert_env_var "$ENV_FILE" "GLANCE_FIRST_DAY" "$GLANCE_FIRST_DAY"
  upsert_env_var "$ENV_FILE" "GLANCE_NEWS_FEEDS" "$GLANCE_NEWS_FEEDS"
  upsert_env_var "$ENV_FILE" "GLANCE_COMMUNITY_FEEDS" "$GLANCE_COMMUNITY_FEEDS"
  upsert_env_var "$ENV_FILE" "JELLYFIN_API_KEY" "$JELLYFIN_API_KEY"
  upsert_env_var "$ENV_FILE" "JELLYFIN_USER" "$JELLYFIN_USER"
  upsert_env_var "$ENV_FILE" "JELLYFIN_PASS" "$JELLYFIN_PASS"
  upsert_env_var "$ENV_FILE" "NAVIDROME_USER" "$NAVIDROME_USER"
  upsert_env_var "$ENV_FILE" "NAVIDROME_PASS" "$NAVIDROME_PASS"
  upsert_env_var "$ENV_FILE" "QR_LOGIN_ENABLED" "$QR_LOGIN_ENABLED"
  upsert_env_var "$ENV_FILE" "HOMARR_PORT" "$HOMARR_PORT"
  upsert_env_var "$ENV_FILE" "HOMARR_ENCRYPTION_KEY" "$HOMARR_ENCRYPTION_KEY"
  upsert_env_var "$ENV_FILE" "HOMER_PORT" "$HOMER_PORT"
  upsert_env_var "$ENV_FILE" "CADDY_HTTP_PORT" "$CADDY_HTTP_PORT"
  upsert_env_var "$ENV_FILE" "CADDY_HTTPS_BIND_IP" "$CADDY_HTTPS_BIND_IP"
  upsert_env_var "$ENV_FILE" "CADDY_HTTPS_PORT" "$CADDY_HTTPS_PORT"
  upsert_env_var "$ENV_FILE" "PIHOLE_DNS_BIND_IP" "$PIHOLE_DNS_BIND_IP"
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
  upsert_env_var "$ENV_FILE" "TAILSCALE_SERVE_ENABLED" "$TAILSCALE_SERVE_ENABLED"
  upsert_env_var "$ENV_FILE" "TAILSCALE_DNS" "$TAILSCALE_DNS"

  "${ROOT_DIR}/scripts/generate-configs.sh" "$ENV_FILE"
}

run_rclone_setup_interactive() {
  ensure_docker_running
  ensure_dir "${ROOT_DIR}/data/rclone/config" >/dev/null
  ensure_dir "$CLOUD_DATA_DIR" >/dev/null
  build_profiles_and_env

  if ! "${DOCKER_CMD[@]}" ps --format '{{.Names}}' 2>/dev/null | grep -Fxq "rclone"; then
    echo "Starting rclone container..."
    local -a rc_args=(--env-file "$ENV_FILE" -f "${ROOT_DIR}/compose.yml")
    [[ -f "${ROOT_DIR}/generated/compose.rclone-fuse.yml" ]] && rc_args+=(-f "${ROOT_DIR}/generated/compose.rclone-fuse.yml")
    "${DOCKER_COMPOSE_CMD[@]}" "${rc_args[@]}" up -d rclone
  fi

  echo ""
  echo "=== Rclone Online Cloud Disk Setup ==="
  local existing_remotes=""
  existing_remotes="$("${DOCKER_CMD[@]}" exec rclone rclone listremotes 2>/dev/null || true)"
  if [[ -n "$existing_remotes" ]]; then
    echo "Existing Rclone remotes:"
    echo "$existing_remotes"
  else
    echo "No cloud remotes configured yet (Google Drive, Dropbox, iCloud, OneDrive, S3, etc.)."
  fi

  if prompt_yes_no "Authenticate/add a cloud storage remote interactively now?" "Y"; then
    echo "Running Rclone config on host network (so http://127.0.0.1:53682 OAuth opens cleanly in your browser)."
    "${DOCKER_CMD[@]}" run --rm -it --network host \
      -v "${ROOT_DIR}/data/rclone/config:/config/rclone" \
      rclone/rclone:1.69.1 config
    existing_remotes="$("${DOCKER_CMD[@]}" exec rclone rclone listremotes 2>/dev/null || true)"
    if [[ "$QR_LOGIN_ENABLED" -eq 1 ]] && prompt_yes_no "Render a QR code for a cloud OAuth/auth URL to open on your phone?" "N"; then
      local oauth_url=""
      read -r -p "Paste OAuth/login URL: " oauth_url
      if [[ -n "$oauth_url" ]]; then ensure_qrencode; print_qr_code "Cloud OAuth Login" "$oauth_url"; fi
    fi
  fi

  if [[ -n "$existing_remotes" && -f "${ROOT_DIR}/generated/compose.rclone-fuse.yml" ]]; then
    if prompt_yes_no "Mount a configured remote live into ${CLOUD_DATA_DIR} inside the rclone container?" "N"; then
      echo "Available remotes:"
      echo "$existing_remotes"
      local first_remote remote_pick mount_sub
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
}

configure_glance_apis_and_restart() {
  local non_int="${1:-0}"
  if [[ ",${COMPOSE_PROFILES}," == *",navidrome,"* ]]; then
    auto_capture_navidrome "$NAVIDROME_PORT" "$NAVIDROME_USER" "$NAVIDROME_PASS" "$non_int"
    NAVIDROME_USER="$CAPTURED_NAVIDROME_USER"
    NAVIDROME_PASS="$CAPTURED_NAVIDROME_PASS"
    upsert_env_var "$ENV_FILE" "NAVIDROME_USER" "$NAVIDROME_USER"
    upsert_env_var "$ENV_FILE" "NAVIDROME_PASS" "$NAVIDROME_PASS"
  fi
  if [[ ",${COMPOSE_PROFILES}," == *",jellyfin,"* ]]; then
    auto_capture_jellyfin "${ROOT_DIR}/data/jellyfin/config/data" "$JELLYFIN_PORT" "$JELLYFIN_API_KEY" "$JELLYFIN_USER" "$JELLYFIN_PASS" "$non_int"
    JELLYFIN_API_KEY="$CAPTURED_JELLYFIN_API_KEY"
    JELLYFIN_USER="$CAPTURED_JELLYFIN_USER"
    JELLYFIN_PASS="$CAPTURED_JELLYFIN_PASS"
    upsert_env_var "$ENV_FILE" "JELLYFIN_API_KEY" "$JELLYFIN_API_KEY"
    upsert_env_var "$ENV_FILE" "JELLYFIN_USER" "$JELLYFIN_USER"
    upsert_env_var "$ENV_FILE" "JELLYFIN_PASS" "$JELLYFIN_PASS"
  fi
}

execute_install_pipeline() {
  local in_tui="${1:-0}"

  if [[ "$TAILSCALE_MODE" == "enable" ]]; then
    if [[ -z "$TAILSCALE_IP" ]] || ! tailscale status >/dev/null 2>&1; then
      if ! setup_tailscale_host "$TAILSCALE_AUTHKEY" "$NON_INTERACTIVE" "$TAILSCALE_USE_QR" "$TAILSCALE_SSH"; then
        TAILSCALE_AUTHKEY=""
      else
        TAILSCALE_IP="$TAILSCALE_DETECTED_IP"
        TAILSCALE_DNS="$TAILSCALE_DETECTED_DNS"
      fi
    fi
    if [[ -n "$TAILSCALE_IP" ]]; then HOST_IP="$TAILSCALE_IP"; fi
  fi

  if [[ "$LAZYDOCKER_MODE" == "enable" ]]; then
    install_lazydocker_host
  fi

  if [[ "$SKIP_UP" -eq 0 ]]; then
    ensure_docker_running
    # Stop existing containers from this stack first so old bindings (e.g. Pi-hole :53)
    # do not trigger false port-in-use conflicts when resolving ports.
    if "${DOCKER_CMD[@]}" ps -a --filter "label=com.docker.compose.project=$(basename "$ROOT_DIR")" --format '{{.Names}}' 2>/dev/null | grep -q .; then
      echo "Stopping existing my-home-server containers before resolving ports..."
      local -a down_args=(-f "${ROOT_DIR}/compose.yml" --profile '*' down --remove-orphans)
      [[ -f "$ENV_FILE" ]] && down_args=(--env-file "$ENV_FILE" "${down_args[@]}")
      "${DOCKER_COMPOSE_CMD[@]}" "${down_args[@]}" || true
    fi
    clear_stale_tailscale_serve_ports "$PIHOLE_PORT" "$JELLYFIN_PORT" "$NAVIDROME_PORT" "$SCRUTINY_PORT" "$RCLONE_PORT" 8080 8096 4533 8086 5572
  fi

  build_profiles_and_env

  local -a COMPOSE_ARGS=(--env-file "$ENV_FILE" -f "${ROOT_DIR}/compose.yml")
  if [[ -f "${ROOT_DIR}/generated/compose.scrutiny-devices.yml" ]]; then
    COMPOSE_ARGS+=(-f "${ROOT_DIR}/generated/compose.scrutiny-devices.yml")
  fi
  if [[ -f "${ROOT_DIR}/generated/compose.rclone-fuse.yml" ]]; then
    COMPOSE_ARGS+=(-f "${ROOT_DIR}/generated/compose.rclone-fuse.yml")
  fi

  if [[ "$SKIP_UP" -eq 1 ]]; then
    echo "SKIP_UP=1: generated ${ENV_FILE} and service configs for profiles: ${COMPOSE_PROFILES:-none}"
    return 0
  fi

  if [[ "$URL_MODE" == "custom-dns" && "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" && ",${COMPOSE_PROFILES}," != *",pihole,"* ]]; then
    if [[ "$WRITE_HOSTS_MODE" == "enable" ]] || { [[ "$WRITE_HOSTS_MODE" == "prompt" && "$NON_INTERACTIVE" -eq 0 ]] && prompt_yes_no "Pi-hole is not selected. Add *.${HOMELAB_DOMAIN} entries to /etc/hosts on this machine?" "Y"; }; then
      upsert_etc_hosts_block "${ROOT_DIR}/generated/hosts.snippet"
    fi
  fi

  echo "Starting selected profiles (${COMPOSE_PROFILES:-none})..."

  # 1. Start backend services FIRST so Jellyfin/Navidrome/Rclone are live before Glance
  local -a BACKEND_SVCS=()
  local p
  IFS=',' read -r -a RAW_PROFS <<< "$COMPOSE_PROFILES"
  for p in "${RAW_PROFS[@]:-}"; do
    case "$p" in
      caddy|pihole|jellyfin|navidrome|scrutiny|rclone) BACKEND_SVCS+=("$p") ;;
    esac
  done
  if [[ ${#BACKEND_SVCS[@]} -gt 0 ]]; then
    "${DOCKER_COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --remove-orphans "${BACKEND_SVCS[@]}"
  fi

  local unrelated=""
  unrelated="$("${DOCKER_CMD[@]}" ps --filter "label!=com.docker.compose.project=$(basename "$ROOT_DIR")" --format '{{.Names}}' 2>/dev/null || true)"
  if [[ -n "$unrelated" ]]; then
    echo "Preserved unrelated host containers:"
    while IFS= read -r cname; do
      [[ -n "$cname" ]] && echo "  - ${cname}"
    done <<< "$unrelated"
  fi

  if [[ "$TAILSCALE_ENABLED" -eq 1 ]]; then
    local dash_port=""
    [[ "$DASHBOARD" == "glance" ]] && dash_port="$GLANCE_PORT"
    [[ "$DASHBOARD" == "homarr" ]] && dash_port="$HOMARR_PORT"
    [[ "$DASHBOARD" == "homer" ]] && dash_port="$HOMER_PORT"

    if [[ "$TAILSCALE_SERVE_MODE" == "enable" ]] || [[ "$TAILSCALE_SERVE_MODE" == "prompt" && "$in_tui" -eq 1 ]] || { [[ "$TAILSCALE_SERVE_MODE" == "prompt" && "$NON_INTERACTIVE" -eq 0 && "$in_tui" -eq 0 ]] && prompt_yes_no "Link Tailscale HTTPS (tailscale serve) to Caddy / Dashboard on port 443?" "Y"; }; then
      configure_tailscale_serve "$USE_CADDY" "$CADDY_HTTP_PORT" "$dash_port"
      TAILSCALE_SERVE_ENABLED=1
      upsert_env_var "$ENV_FILE" "TAILSCALE_SERVE_ENABLED" "1"
    fi
  fi

  if [[ "$NON_INTERACTIVE" -eq 0 && "$in_tui" -eq 0 && ",${COMPOSE_PROFILES}," == *",rclone,"* ]]; then
    run_rclone_setup_interactive
  fi

  # 2. Configure & start Dashboard (Glance) LAST with automatic Jellyfin/Navidrome API capture
  if [[ "$DASHBOARD" != "none" ]]; then
    if [[ "$DASHBOARD" == "glance" ]]; then
      echo ""
      echo "=== Final Step: Configuring Glance Dashboard ==="
      local api_non_int="$NON_INTERACTIVE"
      [[ "$in_tui" -eq 1 ]] && api_non_int=1
      configure_glance_apis_and_restart "$api_non_int"
    fi
    "${ROOT_DIR}/scripts/generate-configs.sh" "$ENV_FILE"
    "${DOCKER_COMPOSE_CMD[@]}" "${COMPOSE_ARGS[@]}" up -d --remove-orphans "$DASHBOARD"
  else
    "${ROOT_DIR}/scripts/generate-configs.sh" "$ENV_FILE"
  fi

  echo ""
  echo "=== my-home-server Active ==="
  echo "Selected profiles: ${COMPOSE_PROFILES:-none}"
  echo "URL Mode:          ${URL_MODE}"
  if [[ "$DASHBOARD" == "glance" ]]; then
    echo "Glance Dashboard: http://${HOST_IP}:${GLANCE_PORT}"
  elif [[ "$DASHBOARD" == "homarr" ]]; then
    echo "Homarr Dashboard: http://${HOST_IP}:${HOMARR_PORT}"
  elif [[ "$DASHBOARD" == "homer" ]]; then
    echo "Homer Dashboard:  http://${HOST_IP}:${HOMER_PORT}"
  fi
  if [[ "$URL_MODE" == "custom-dns" && "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
    echo "Local Domain:     http://home.${HOMELAB_DOMAIN}"
  fi
  if [[ "$TAILSCALE_ENABLED" -eq 1 && -n "$TAILSCALE_DNS" ]]; then
    echo "Tailscale MagicDNS: https://${TAILSCALE_DNS}"
  fi
  if [[ ",${COMPOSE_PROFILES}," == *",pihole,"* && "$HOMELAB_DOMAIN" != "localhost" ]]; then
    echo "Pi-hole DNS:      ${PIHOLE_DNS_BIND_IP}:${PIHOLE_DNS_PORT} (wildcard *.${HOMELAB_DOMAIN} -> ${HOST_IP})"
  fi
  if [[ "$in_tui" -eq 0 ]]; then
    print_important_summary "$ENV_FILE"
    if [[ "$QR_LOGIN_ENABLED" -eq 1 ]]; then
      ensure_qrencode
      print_service_qr_codes "$ENV_FILE"
    fi
  else
    ensure_qrencode
  fi
  echo "Note: Unrelated Docker containers outside my-home-server were left untouched."
}

# Handle internal actions invoked cleanly from lib/tui.py
if [[ -n "$INTERNAL_ACTION" ]]; then
  [[ -n "$INTERNAL_STATE_FILE" && -f "$INTERNAL_STATE_FILE" ]] || { echo "Missing --state-file" >&2; exit 1; }
  load_state_from_json "$INTERNAL_STATE_FILE"
  case "$INTERNAL_ACTION" in
    tailscale)
      TAILSCALE_MODE="enable"
      setup_tailscale_host "$TAILSCALE_AUTHKEY" 0 "$TAILSCALE_USE_QR" "$TAILSCALE_SSH"
      TAILSCALE_IP="$TAILSCALE_DETECTED_IP"
      TAILSCALE_DNS="$TAILSCALE_DETECTED_DNS"
      if [[ -n "$TAILSCALE_IP" ]]; then HOST_IP="$TAILSCALE_IP"; fi
      export_state_to_json "$INTERNAL_STATE_FILE"
      ;;
    rclone)
      if [[ ",${APPS_LIST}," != *",rclone,"* ]]; then APPS_LIST="${APPS_LIST:+${APPS_LIST},}rclone"; fi
      run_rclone_setup_interactive
      export_state_to_json "$INTERNAL_STATE_FILE"
      ;;
    qr)
      build_profiles_and_env
      ensure_qrencode
      print_service_qr_codes "$ENV_FILE"
      ;;
    glance-refresh)
      ensure_docker_running
      build_profiles_and_env
      configure_glance_apis_and_restart 0
      "${ROOT_DIR}/scripts/generate-configs.sh" "$ENV_FILE"
      "${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "${ROOT_DIR}/compose.yml" up -d --remove-orphans "${DASHBOARD:-glance}"
      export_state_to_json "$INTERNAL_STATE_FILE"
      ;;
    install)
      SKIP_UP=0
      execute_install_pipeline 1
      export_state_to_json "$INTERNAL_STATE_FILE"
      ;;
    *)
      echo "Unknown internal action: $INTERNAL_ACTION" >&2
      exit 1
      ;;
  esac
  exit 0
fi

if [[ "$PRINT_QR_ONLY" -eq 1 ]]; then
  [[ -f "$ENV_FILE" ]] || { echo "Error: ${ENV_FILE} not found. Run ./install.sh first." >&2; exit 1; }
  ensure_qrencode
  print_service_qr_codes "$ENV_FILE"
  exit 0
fi

if [[ "$NON_INTERACTIVE" -eq 1 && "$QR_EXPLICIT" -eq 0 ]]; then
  QR_LOGIN_ENABLED=0
fi

DASHBOARD="${DASHBOARD,,}"
case "$DASHBOARD" in
  glance|homarr|homer|none) ;;
  *) echo "Invalid --dashboard: $DASHBOARD (expected: glance, homarr, homer, or none)" >&2; exit 1 ;;
esac

case "$URL_MODE" in
  direct|custom-dns) ;;
  *) echo "Invalid --url-mode: $URL_MODE (expected: direct or custom-dns)" >&2; exit 1 ;;
esac

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  ensure_curses_tui "$NO_TUI"
  run_archinstall_menu
fi

execute_install_pipeline 0
