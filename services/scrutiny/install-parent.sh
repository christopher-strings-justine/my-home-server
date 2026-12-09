#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../../lib/common.sh
source "${SCRIPT_DIR}/../../lib/common.sh"

NON_INTERACTIVE=0
CONFIG_DIR=""
INFLUX_DIR=""
PORT=""
BIND_IP="127.0.0.1"
OUT_MANIFEST="${SCRIPT_DIR}/.manifest"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --non-interactive) NON_INTERACTIVE=1; shift ;;
    --config-dir) CONFIG_DIR="${2:?missing value for --config-dir}"; shift 2 ;;
    --influx-dir) INFLUX_DIR="${2:?missing value for --influx-dir}"; shift 2 ;;
    --port) PORT="${2:?missing value for --port}"; shift 2 ;;
    --bind-ip) BIND_IP="${2:?missing value for --bind-ip}"; shift 2 ;;
    --out-manifest) OUT_MANIFEST="${2:?missing value for --out-manifest}"; shift 2 ;;
    -h|--help)
      echo "Usage: ./install-parent.sh [--non-interactive] [--config-dir PATH] [--influx-dir PATH] [--port PORT] [--bind-ip IP] [--out-manifest PATH]"
      exit 0
      ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ "$NON_INTERACTIVE" -eq 0 ]]; then
  CONFIG_DIR="${CONFIG_DIR:-$(prompt_with_default "Scrutiny config mount path" "${SCRIPT_DIR}/config")}"
  INFLUX_DIR="${INFLUX_DIR:-$(prompt_with_default "Scrutiny InfluxDB mount path" "${SCRIPT_DIR}/influxdb")}"
  PORT="${PORT:-$(prompt_with_default "Scrutiny web UI port" "8086")}"
fi

CONFIG_DIR="$(ensure_dir "${CONFIG_DIR:-${SCRIPT_DIR}/config}" "$NON_INTERACTIVE")"
INFLUX_DIR="$(ensure_dir "${INFLUX_DIR:-${SCRIPT_DIR}/influxdb}" "$NON_INTERACTIVE")"
PORT="${PORT:-8086}"
validate_port "$PORT" || { echo "Invalid port: $PORT" >&2; exit 1; }

ENV_FILE="${SCRIPT_DIR}/.env"
upsert_env_var "$ENV_FILE" "SCRUTINY_PORT" "$PORT"
upsert_env_var "$ENV_FILE" "SCRUTINY_BIND_IP" "$BIND_IP"
upsert_env_var "$ENV_FILE" "SCRUTINY_CONFIG_DIR" "$CONFIG_DIR"
upsert_env_var "$ENV_FILE" "SCRUTINY_INFLUX_DIR" "$INFLUX_DIR"

mkdir -p "$(dirname -- "$OUT_MANIFEST")"
cat > "$OUT_MANIFEST" <<EOF
CHILD_ID="scrutiny"
CHILD_NAME="Scrutiny S.M.A.R.T."
CHILD_GROUP="System & Storage"
CONTAINER_NAME="scrutiny"
ICON="scrutiny.png"
DESCRIPTION="Physical Drive S.M.A.R.T. Health"
INTERNAL_URL="http://scrutiny:8080"
SETTINGS_PATH="/"
SUBDOMAIN="smart"
HOST_PORT="${PORT}"
WIDGET_TYPE="scrutiny"
MOUNT_PATHS="${CONFIG_DIR}"
COMPOSE_FILES="docker-compose.yml:compose.parent.yml"
EOF

echo "Wrote ${ENV_FILE} and ${OUT_MANIFEST}"
