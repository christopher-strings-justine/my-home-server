#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
source "${SCRIPT_DIR}/../../lib/common.sh"

NON_INTERACTIVE=0
SKIP_UP=0
ETC_DIR=""
DNSMASQ_DIR=""
PORT=""
DNS_BIND_IP=""
BIND_IP="0.0.0.0"
TZ_VAL="$(detect_timezone)"
PASSWORD=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --skip-up) SKIP_UP=1; shift ;;
    --etc-dir) ETC_DIR="${2:?missing value for --etc-dir}"; shift 2 ;;
    --dnsmasq-dir) DNSMASQ_DIR="${2:?missing value for --dnsmasq-dir}"; shift 2 ;;
    --port) PORT="${2:?missing value for --port}"; shift 2 ;;
    --dns-bind-ip) DNS_BIND_IP="${2:?missing value for --dns-bind-ip}"; shift 2 ;;
    --bind-ip) BIND_IP="${2:?missing value for --bind-ip}"; shift 2 ;;
    --tz) TZ_VAL="${2:?missing value for --tz}"; shift 2 ;;
    --password) PASSWORD="${2:-}"; shift 2 ;;
    -h|--help)
      echo "Usage: ./install.sh [--non-interactive] [--skip-up] [--etc-dir PATH] [--dnsmasq-dir PATH] [--port PORT] [--dns-bind-ip IP] [--tz TZ]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  ETC_DIR="${ETC_DIR:-$(prompt_with_default "Pi-hole config mount path" "${SCRIPT_DIR}/etc-pihole")}"
  DNSMASQ_DIR="${DNSMASQ_DIR:-$(prompt_with_default "Pi-hole dnsmasq mount path" "${SCRIPT_DIR}/etc-dnsmasq.d")}"
  PORT="${PORT:-$(prompt_with_default "Pi-hole web admin port" "8080")}"
  DNS_BIND_IP="${DNS_BIND_IP:-$(prompt_with_default "DNS port 53 bind IP (use LAN IP if systemd-resolved uses 127.0.0.53)" "0.0.0.0")}"
  TZ_VAL="$(prompt_with_default "Timezone" "$TZ_VAL")"
  if [[ -z "$PASSWORD" ]]; then
    read -r -s -p "Pi-hole web admin password (leave blank to auto-generate): " PASSWORD
    echo
  fi
fi

ETC_DIR="$(ensure_dir "${ETC_DIR:-${SCRIPT_DIR}/etc-pihole}" "$NON_INTERACTIVE")"
DNSMASQ_DIR="$(ensure_dir "${DNSMASQ_DIR:-${SCRIPT_DIR}/etc-dnsmasq.d}" "$NON_INTERACTIVE")"
PORT="${PORT:-8080}"
DNS_BIND_IP="${DNS_BIND_IP:-0.0.0.0}"

validate_port "$PORT" || { echo "Invalid port: $PORT" >&2; exit 1; }

ENV_FILE="${SCRIPT_DIR}/.env"
upsert_env_var "$ENV_FILE" "TZ" "$TZ_VAL"
upsert_env_var "$ENV_FILE" "PIHOLE_PORT" "$PORT"
upsert_env_var "$ENV_FILE" "PIHOLE_BIND_IP" "$BIND_IP"
upsert_env_var "$ENV_FILE" "PIHOLE_DNS_BIND_IP" "$DNS_BIND_IP"
upsert_env_var "$ENV_FILE" "PIHOLE_ETC_DIR" "$ETC_DIR"
upsert_env_var "$ENV_FILE" "PIHOLE_DNSMASQ_DIR" "$DNSMASQ_DIR"
upsert_env_var "$ENV_FILE" "PIHOLE_PASSWORD" "$PASSWORD"

docker compose --env-file "$ENV_FILE" -f "${SCRIPT_DIR}/docker-compose.yml" config -q
echo "Wrote ${ENV_FILE}"

if [[ "$SKIP_UP" -eq 0 ]]; then
  docker compose --env-file "$ENV_FILE" -f "${SCRIPT_DIR}/docker-compose.yml" up -d
fi
