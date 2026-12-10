#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

NON_INTERACTIVE=0
SKIP_UP=0
CHILDREN_LIST=""
CHILDREN_SOURCE=""
HOST_IP="$(detect_host_ip)"
HOMELAB_DOMAIN="localhost"
HOMELAB_SUBNET="172.28.0.0/24"
HOMEPAGE_PORT="3000"
TZ_VAL="$(detect_timezone)"
PUID="$(id -u)"
PGID="$(id -g)"

# Optional per-child non-interactive mount/port overrides
DIONYSUS_MEDIA_DIR=""
MEDUSA_MUSIC_DIR=""
MEDUSA_PLAYLISTS_DIR=""
PIHOLE_ETC_DIR=""
PIHOLE_DNSMASQ_DIR=""
NETBUTLER_DATA_DIR=""

if [[ ! -f "${ROOT_DIR}/advanced.conf" && -f "${ROOT_DIR}/advanced.conf.example" ]]; then
  cp "${ROOT_DIR}/advanced.conf.example" "${ROOT_DIR}/advanced.conf"
fi
if [[ -f "${ROOT_DIR}/advanced.conf" ]]; then
  # shellcheck disable=SC1091
  source "${ROOT_DIR}/advanced.conf"
fi

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Control-center installer for my-home-server.
Selects child services, configures shared homelab_net IP range, mounts storage drives
read-only into Homepage for drive health, and generates dashboard + proxy configs.

Options:
  --non-interactive           Run without interactive prompts
  --skip-up                   Generate configs & validate Compose without starting containers
  --children LIST             Comma-separated children (pihole,dionysus,medusa,net-butler,scrutiny)
  --children-source DIR       Local directory containing child repo clones (for offline/local setups)
  --host-ip IP                Host LAN/tailnet IP for direct links (default: auto-detected)
  --domain DOMAIN             Domain suffix when net-butler Caddy is enabled (default: localhost)
  --subnet CIDR               Shared Docker bridge IP range for homelab_net (default: 172.28.0.0/24)
  --homepage-port PORT        Homepage dashboard port (default: 3000)
  --tz TIMEZONE               Shared container timezone
  --puid UID                  Shared container user ID
  --pgid GID                  Shared container group ID
  --dionysus-media-dir PATH   Media path for Dionysus (Jellyfin)
  --medusa-music-dir PATH     Music path for medusa (Navidrome)
  --medusa-playlists-dir PATH Playlists path for medusa (Navidrome)
  -h, --help                  Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --skip-up) SKIP_UP=1; shift ;;
    --children) CHILDREN_LIST="${2:?missing value for --children}"; shift 2 ;;
    --children-source) CHILDREN_SOURCE="${2:?missing value for --children-source}"; shift 2 ;;
    --host-ip) HOST_IP="${2:?missing value for --host-ip}"; shift 2 ;;
    --domain) HOMELAB_DOMAIN="${2:?missing value for --domain}"; shift 2 ;;
    --subnet) HOMELAB_SUBNET="${2:?missing value for --subnet}"; shift 2 ;;
    --homepage-port) HOMEPAGE_PORT="${2:?missing value for --homepage-port}"; shift 2 ;;
    --tz) TZ_VAL="${2:?missing value for --tz}"; shift 2 ;;
    --puid) PUID="${2:?missing value for --puid}"; shift 2 ;;
    --pgid) PGID="${2:?missing value for --pgid}"; shift 2 ;;
    --dionysus-media-dir) DIONYSUS_MEDIA_DIR="${2:?missing value}"; shift 2 ;;
    --medusa-music-dir) MEDUSA_MUSIC_DIR="${2:?missing value}"; shift 2 ;;
    --medusa-playlists-dir) MEDUSA_PLAYLISTS_DIR="${2:?missing value}"; shift 2 ;;
    --pihole-etc-dir) PIHOLE_ETC_DIR="${2:?missing value}"; shift 2 ;;
    --pihole-dnsmasq-dir) PIHOLE_DNSMASQ_DIR="${2:?missing value}"; shift 2 ;;
    --netbutler-data-dir) NETBUTLER_DATA_DIR="${2:?missing value}"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 1 ;;
  esac
done

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  echo "=== my-home-server Control Center Installer ==="
  HOST_IP="$(prompt_with_default "Host LAN/WLAN IP for home Wi-Fi access (also works on localhost)" "$HOST_IP")"

  selected=()
  prompt_yes_no "Include Pi-hole (DNS ad-blocker)?" "Y" && selected+=("pihole")
  prompt_yes_no "Include Dionysus (Jellyfin media server)?" "Y" && selected+=("dionysus")
  prompt_yes_no "Include medusa (Navidrome music server)?" "Y" && selected+=("medusa")
  if prompt_yes_no "Include net-butler (Caddy reverse proxy with subdomains)?" "Y"; then
    selected+=("net-butler")
    HOMELAB_DOMAIN="$(prompt_with_default "Reverse-proxy base domain" "$HOMELAB_DOMAIN")"
  fi
  prompt_yes_no "Include Scrutiny (optional physical S.M.A.R.T. drive telemetry)?" "Y" && selected+=("scrutiny")
  CHILDREN_LIST="$(IFS=','; echo "${selected[*]}")"
fi

validate_port "$HOMEPAGE_PORT" || { echo "Invalid HOMEPAGE_PORT: $HOMEPAGE_PORT" >&2; exit 1; }
validate_uint "$PUID" || { echo "Invalid PUID: $PUID" >&2; exit 1; }
validate_uint "$PGID" || { echo "Invalid PGID: $PGID" >&2; exit 1; }

USE_CADDY=0
if [[ ",${CHILDREN_LIST}," == *",net-butler,"* ]]; then
  USE_CADDY=1
fi

# Persist parent .env
ENV_FILE="${ROOT_DIR}/.env"
ALLOWED_HOSTS="localhost:${HOMEPAGE_PORT},127.0.0.1:${HOMEPAGE_PORT},${HOST_IP}:${HOMEPAGE_PORT}"
if [[ "$USE_CADDY" -eq 1 ]]; then
  ALLOWED_HOSTS+=",home.${HOMELAB_DOMAIN}"
fi

upsert_env_var "$ENV_FILE" "HOST_IP" "$HOST_IP"
upsert_env_var "$ENV_FILE" "HOMELAB_DOMAIN" "$HOMELAB_DOMAIN"
upsert_env_var "$ENV_FILE" "HOMELAB_SUBNET" "$HOMELAB_SUBNET"
upsert_env_var "$ENV_FILE" "HOMEPAGE_PORT" "$HOMEPAGE_PORT"
upsert_env_var "$ENV_FILE" "HOMEPAGE_BIND_IP" "0.0.0.0"
upsert_env_var "$ENV_FILE" "HOMEPAGE_ALLOWED_HOSTS" "$ALLOWED_HOSTS"
upsert_env_var "$ENV_FILE" "TZ" "$TZ_VAL"
upsert_env_var "$ENV_FILE" "PUID" "$PUID"
upsert_env_var "$ENV_FILE" "PGID" "$PGID"
upsert_env_var "$ENV_FILE" "USE_CADDY" "$USE_CADDY"

MANIFEST_DIR="${ROOT_DIR}/generated/manifests"
CHILDREN_DIR="${ROOT_DIR}/children"
rm -rf "$MANIFEST_DIR"
mkdir -p "$MANIFEST_DIR" "$CHILDREN_DIR"

fetch_child_repo() {
  local repo_name="$1"
  local dest="${CHILDREN_DIR}/${repo_name}"
  if [[ -n "$CHILDREN_SOURCE" ]]; then
    local src="${CHILDREN_SOURCE}/${repo_name}"
    [[ -d "$src" ]] || { echo "Missing child source directory: $src" >&2; exit 1; }
    rm -rf "$dest"
    cp -a "$src" "$dest"
  elif [[ -d "${dest}/.git" ]]; then
    git -C "$dest" pull --ff-only
  else
    git clone "https://github.com/christopher-strings-justine/${repo_name}.git" "$dest"
  fi
}

CHILD_BIND_IP="0.0.0.0"

IFS=',' read -r -a CHILDREN_ARR <<< "$CHILDREN_LIST"
for child in "${CHILDREN_ARR[@]:-}"; do
  child="$(echo "$child" | tr -d '[:space:]')"
  [[ -z "$child" ]] && continue

  case "$child" in
    pihole)
      mf="${MANIFEST_DIR}/01-pihole.manifest"
      args=(--tz "$TZ_VAL" --bind-ip "$CHILD_BIND_IP" --out-manifest "$mf")
      [[ "$NON_INTERACTIVE" -eq 1 ]] && args+=(--non-interactive)
      [[ -n "$PIHOLE_ETC_DIR" ]] && args+=(--etc-dir "$PIHOLE_ETC_DIR")
      [[ -n "$PIHOLE_DNSMASQ_DIR" ]] && args+=(--dnsmasq-dir "$PIHOLE_DNSMASQ_DIR")
      "${ROOT_DIR}/services/pihole/install-parent.sh" "${args[@]}"
      echo "SERVICE_DIR=\"../services/pihole\"" >> "$mf"
      ;;
    dionysus)
      fetch_child_repo "Dionysus"
      mf="${MANIFEST_DIR}/02-dionysus.manifest"
      args=(--tz "$TZ_VAL" --puid "$PUID" --pgid "$PGID" --bind-ip "$CHILD_BIND_IP" --out-manifest "$mf")
      [[ "$NON_INTERACTIVE" -eq 1 ]] && args+=(--non-interactive)
      [[ -n "$DIONYSUS_MEDIA_DIR" ]] && args+=(--media-dir "$DIONYSUS_MEDIA_DIR")
      "${CHILDREN_DIR}/Dionysus/install-parent.sh" "${args[@]}"
      echo "SERVICE_DIR=\"../children/Dionysus\"" >> "$mf"
      ;;
    medusa)
      fetch_child_repo "medusa"
      mf="${MANIFEST_DIR}/03-medusa.manifest"
      args=(--puid "$PUID" --pgid "$PGID" --bind-ip "$CHILD_BIND_IP" --out-manifest "$mf")
      [[ "$NON_INTERACTIVE" -eq 1 ]] && args+=(--non-interactive)
      [[ -n "$MEDUSA_MUSIC_DIR" ]] && args+=(--music-dir "$MEDUSA_MUSIC_DIR")
      [[ -n "$MEDUSA_PLAYLISTS_DIR" ]] && args+=(--playlists-dir "$MEDUSA_PLAYLISTS_DIR")
      "${CHILDREN_DIR}/medusa/install-parent.sh" "${args[@]}"
      echo "SERVICE_DIR=\"../children/medusa\"" >> "$mf"
      ;;
    scrutiny)
      mf="${MANIFEST_DIR}/04-scrutiny.manifest"
      args=(--bind-ip "$CHILD_BIND_IP" --out-manifest "$mf")
      [[ "$NON_INTERACTIVE" -eq 1 ]] && args+=(--non-interactive)
      "${ROOT_DIR}/services/scrutiny/install-parent.sh" "${args[@]}"
      echo "SERVICE_DIR=\"../services/scrutiny\"" >> "$mf"
      ;;
    net-butler)
      fetch_child_repo "net-butler"
      mf="${MANIFEST_DIR}/05-net-butler.manifest"
      args=(--caddyfile "${ROOT_DIR}/generated/Caddyfile" --out-manifest "$mf")
      [[ "$NON_INTERACTIVE" -eq 1 ]] && args+=(--non-interactive)
      [[ -n "$NETBUTLER_DATA_DIR" ]] && args+=(--data-dir "$NETBUTLER_DATA_DIR")
      "${CHILDREN_DIR}/net-butler/install-parent.sh" "${args[@]}"
      echo "SERVICE_DIR=\"../children/net-butler\"" >> "$mf"
      ;;
    *)
      echo "Unknown child module: $child" >&2
      exit 1
      ;;
  esac
done

"${ROOT_DIR}/scripts/render-homepage.sh"

if [[ "$SKIP_UP" -eq 0 ]]; then
  ensure_docker_running 1
fi
docker compose --env-file "$ENV_FILE" -f "${ROOT_DIR}/generated/compose.homelab.yml" config -q
echo "Validated ${ROOT_DIR}/generated/compose.homelab.yml"

if [[ "$SKIP_UP" -eq 0 ]]; then
  if [[ "${DOCKER_COMPOSE_CMD[0]}" == "sudo" ]]; then
    if ! sudo docker network inspect homelab_net >/dev/null 2>&1; then
      sudo docker network create --driver bridge --subnet "${HOMELAB_SUBNET}" homelab_net
    fi
  else
    if ! docker network inspect homelab_net >/dev/null 2>&1; then
      docker network create --driver bridge --subnet "${HOMELAB_SUBNET}" homelab_net
    fi
  fi
  "${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "${ROOT_DIR}/generated/compose.homelab.yml" up -d

  echo ""
  echo "=== my-home-server Installation Complete ==="
  echo "Dashboard (localhost): http://localhost:${HOMEPAGE_PORT}"
  if [[ "$HOST_IP" != "localhost" && "$HOST_IP" != "127.0.0.1" ]]; then
    echo "Dashboard (Home Wi-Fi): http://${HOST_IP}:${HOMEPAGE_PORT}"
  fi
  if [[ "$USE_CADDY" -eq 1 ]]; then
    echo "Dashboard (Caddy):      http://home.${HOMELAB_DOMAIN}"
  fi
  for mf in "${MANIFEST_DIR}"/*.manifest; do
    [[ -f "$mf" ]] || continue
    unset CHILD_ID CHILD_NAME SETTINGS_PATH SUBDOMAIN HOST_PORT
    # shellcheck disable=SC1090
    source "$mf"
    if [[ "$USE_CADDY" -eq 1 && "$CHILD_ID" != "net-butler" ]]; then
      echo "  - ${CHILD_NAME}: http://${SUBDOMAIN}.${HOMELAB_DOMAIN}${SETTINGS_PATH}"
    elif [[ "$USE_CADDY" -eq 1 && "$CHILD_ID" == "net-butler" ]]; then
      echo "  - ${CHILD_NAME}: http://${SUBDOMAIN}.${HOMELAB_DOMAIN}/"
    else
      echo "  - ${CHILD_NAME}: http://${HOST_IP}:${HOST_PORT}${SETTINGS_PATH} (or http://localhost:${HOST_PORT}${SETTINGS_PATH})"
    fi
  done
fi
