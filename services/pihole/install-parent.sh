#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
source "${SCRIPT_DIR}/../../lib/common.sh"

NON_INTERACTIVE=0
ETC_DIR=""
DNSMASQ_DIR=""
PORT=""
DNS_BIND_IP=""
DNS_PORT=""
HOST_IP=""
BIND_IP="127.0.0.1"
TZ_VAL="$(detect_timezone)"
PASSWORD=""
OUT_MANIFEST="${SCRIPT_DIR}/.manifest"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --etc-dir) ETC_DIR="${2:?missing value for --etc-dir}"; shift 2 ;;
    --dnsmasq-dir) DNSMASQ_DIR="${2:?missing value for --dnsmasq-dir}"; shift 2 ;;
    --port) PORT="${2:?missing value for --port}"; shift 2 ;;
    --dns-bind-ip) DNS_BIND_IP="${2:?missing value for --dns-bind-ip}"; shift 2 ;;
    --dns-port) DNS_PORT="${2:?missing value for --dns-port}"; shift 2 ;;
    --host-ip) HOST_IP="${2:?missing value for --host-ip}"; shift 2 ;;
    --bind-ip) BIND_IP="${2:?missing value for --bind-ip}"; shift 2 ;;
    --tz) TZ_VAL="${2:?missing value for --tz}"; shift 2 ;;
    --password) PASSWORD="${2:-}"; shift 2 ;;
    --out-manifest) OUT_MANIFEST="${2:?missing value for --out-manifest}"; shift 2 ;;
    -h|--help)
      echo "Usage: ./install-parent.sh [--non-interactive] [--etc-dir PATH] [--dnsmasq-dir PATH] [--port PORT] [--bind-ip IP] [--dns-bind-ip IP] [--tz TZ] [--out-manifest PATH]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  if [[ -z "$PASSWORD" ]]; then
    PASSWORD="$(prompt_password_confirm "Pi-hole web admin password")"
  fi
fi

ETC_DIR="$(ensure_dir "${ETC_DIR:-${SCRIPT_DIR}/etc-pihole}" 1)"
DNSMASQ_DIR="$(ensure_dir "${DNSMASQ_DIR:-${SCRIPT_DIR}/etc-dnsmasq.d}" 1)"
PORT="${PORT:-8080}"
if [[ -z "$DNS_BIND_IP" || -z "$DNS_PORT" ]]; then
  if command -v ss >/dev/null 2>&1; then
    listening="$(ss -tuln 2>/dev/null || true)"
    if printf '%s\n' "$listening" | grep -qE '(0\.0\.0\.0:53|\*:53|\[::\]:53)\b'; then
      DNS_BIND_IP="${DNS_BIND_IP:-0.0.0.0}"
      DNS_PORT="${DNS_PORT:-5353}"
      echo "Note: Host port 53 is in use on all interfaces; binding Pi-hole DNS to ${DNS_BIND_IP}:${DNS_PORT}."
    elif printf '%s\n' "$listening" | grep -qE ':53\b'; then
      if [[ -n "$HOST_IP" && "$HOST_IP" != "localhost" && "$HOST_IP" != "127.0.0.1" ]] && ! printf '%s\n' "$listening" | grep -qF "${HOST_IP}:53"; then
        DNS_BIND_IP="${DNS_BIND_IP:-$HOST_IP}"
        DNS_PORT="${DNS_PORT:-53}"
        echo "Note: Loopback port 53 is in use (e.g. systemd-resolved); binding Pi-hole DNS to ${DNS_BIND_IP}:53."
      else
        DNS_BIND_IP="${DNS_BIND_IP:-0.0.0.0}"
        DNS_PORT="${DNS_PORT:-5353}"
        echo "Note: Host port 53 is in use; binding Pi-hole DNS to ${DNS_BIND_IP}:${DNS_PORT}."
      fi
    fi
  fi
fi
DNS_BIND_IP="${DNS_BIND_IP:-0.0.0.0}"
DNS_PORT="${DNS_PORT:-53}"

validate_port "$PORT" || { echo "Invalid port: $PORT" >&2; exit 1; }
validate_port "$DNS_PORT" || { echo "Invalid DNS port: $DNS_PORT" >&2; exit 1; }

ENV_FILE="${SCRIPT_DIR}/.env"
upsert_env_var "$ENV_FILE" "TZ" "$TZ_VAL"
upsert_env_var "$ENV_FILE" "PIHOLE_PORT" "$PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_BIND_IP" "$BIND_IP"
upsert_env_var "$ENV_FILE" "PIHOLE_DNS_BIND_IP" "$DNS_BIND_IP"
upsert_env_var "$ENV_FILE" "PIHOLE_DNS_PORT" "$DNS_PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_ETC_DIR" "$ETC_DIR"
upsert_env_var "$ENV_FILE" "PIHOLE_DNSMASQ_DIR" "$DNSMASQ_DIR"
upsert_env_var "$ENV_FILE" "PIHOLE_PASSWORD" "$PASSWORD"

mkdir -p "$(dirname -- "$OUT_MANIFEST")"
cat > "$OUT_MANIFEST" <<EOF
CHILD_ID="pihole"
CHILD_NAME="Pi-hole"
CHILD_GROUP="Network & Security"
CONTAINER_NAME="pihole"
ICON="pi-hole.png"
DESCRIPTION="DNS Ad-Blocker"
INTERNAL_URL="http://pihole:80/admin"
SETTINGS_PATH="/admin"
SUBDOMAIN="pihole"
HOST_PORT="${PORT}"
WIDGET_TYPE="pihole"
MOUNT_PATHS="${ETC_DIR}"
COMPOSE_FILES="docker-compose.yml:compose.parent.yml"
EOF

echo "Wrote ${ENV_FILE} and ${OUT_MANIFEST}"
