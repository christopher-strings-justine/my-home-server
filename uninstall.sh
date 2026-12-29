#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

COMPOSE_FILE="${ROOT_DIR}/compose.yml"
ENV_FILE="${ROOT_DIR}/.env"
DRY_RUN=0
AUTO_YES=0
REMOVE_DATA=0
TARGET="ALL"

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [OPTIONS] [SERVICE]

Remove all my-home-server containers or a single service.
External media, music, and cloud directories are NEVER deleted.

Options:
  --all          Remove all my-home-server containers, homelab_net, and generated configs
  --remove-data  Also remove internal app config/databases (never external media/cloud)
  --yes          Skip confirmation prompts
  --dry-run      Print actions without executing Docker removals
  -h, --help     Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --all) TARGET="ALL"; shift ;;
    --remove-data) REMOVE_DATA=1; shift ;;
    --yes) AUTO_YES=1; shift ;;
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

if [[ "${TARGET^^}" == "ALL" ]]; then
  if [[ "$AUTO_YES" -eq 0 && "$DRY_RUN" -eq 0 ]]; then
    prompt_yes_no "Stop and remove ALL my-home-server containers and homelab_net?" "Y" || exit 0
    if [[ "$REMOVE_DATA" -eq 0 ]]; then
      prompt_yes_no "Also remove internal app state in ./data (external media/cloud drives are safe)?" "N" && REMOVE_DATA=1 || true
    fi
  fi

  cmd=("${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" --profile '*' down --remove-orphans)
  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "DRY_RUN: ${cmd[*]}"
    exit 0
  fi

  "${cmd[@]}" || true
  remove_etc_hosts_block
  rm -rf "${ROOT_DIR}/generated"
  [[ -f "${ROOT_DIR}/.env" ]] && rm -f "${ROOT_DIR}/.env"
  if [[ "$REMOVE_DATA" -eq 1 ]]; then
    rm -rf "${ROOT_DIR}/data/pihole" "${ROOT_DIR}/data/scrutiny" "${ROOT_DIR}/data/jellyfin" \
           "${ROOT_DIR}/data/navidrome" "${ROOT_DIR}/data/caddy" "${ROOT_DIR}/data/homarr" \
           "${ROOT_DIR}/data/rclone"
  fi
  echo "Full uninstall complete. External media, music, and cloud drives were not touched."
  exit 0
fi

# Single service removal
if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN: ${DOCKER_COMPOSE_CMD[*]} --env-file $ENV_FILE -f $COMPOSE_FILE --profile '*' rm -sf $TARGET"
  exit 0
fi

"${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" --profile '*' rm -sf "$TARGET"
echo "Removed container: $TARGET"
