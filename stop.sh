#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

COMPOSE_FILE="${ROOT_DIR}/compose.yml"
ENV_FILE="${ROOT_DIR}/.env"
DRY_RUN=0
TARGET=""

usage() {
  cat <<'EOF'
Usage: ./stop.sh [OPTIONS] [SERVICE]

Stop all my-home-server containers or a single service.

Options:
  --all       Stop every container in my-home-server
  --dry-run   Print docker compose stop command without executing
  -h, --help  Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) TARGET="ALL"; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) TARGET="$1"; shift ;;
  esac
done

[[ -f "$COMPOSE_FILE" ]] || { echo "Error: ${COMPOSE_FILE} not found." >&2; exit 1; }
[[ -f "$ENV_FILE" ]] || ENV_FILE="${ROOT_DIR}/.env.example"

if [[ "$DRY_RUN" -eq 0 ]]; then
  ensure_docker_running
fi

if [[ -z "$TARGET" ]]; then
  TARGET="ALL"
fi

if [[ "${TARGET^^}" == "ALL" ]]; then
  cmd=("${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" --profile '*' stop)
else
  cmd=("${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" --profile '*' stop "$TARGET")
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN: ${cmd[*]}"
  exit 0
fi

"${cmd[@]}"
echo "Stopped: ${TARGET}"
