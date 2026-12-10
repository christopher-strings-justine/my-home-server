#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

COMPOSE_FILE="${ROOT_DIR}/generated/compose.homelab.yml"
ENV_FILE="${ROOT_DIR}/.env"
MANIFEST_DIR="${ROOT_DIR}/generated/manifests"
DRY_RUN=0
TARGET=""

usage() {
  cat <<'EOF'
Usage: ./stop.sh [OPTIONS] [SERVICE]

Stop all homelab containers or a single container interactively.

Options:
  --all       Stop every container in the stack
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

[[ -f "$COMPOSE_FILE" ]] || { echo "Error: ${COMPOSE_FILE} not found. Run ./install.sh first." >&2; exit 1; }

if [[ "$DRY_RUN" -eq 0 ]]; then
  ensure_docker_running 0
fi

# Collect available services (dashboard + active manifests)
declare -a SVC_NAMES=("dashboard")
declare -a SVC_LABELS=("my-home-server Dashboard (my-home-server-dashboard)")
declare -a CHILD_IDS=("dashboard")

if [[ -d "$MANIFEST_DIR" ]]; then
  while IFS= read -r mf; do
    unset CHILD_ID CHILD_NAME CONTAINER_NAME
    # shellcheck disable=SC1090
    source "$mf"
    # Compose service name matches the service key in docker-compose.yml
    svc_key="$CONTAINER_NAME"
    [[ "$CHILD_ID" == "medusa" ]] && svc_key="navidrome"
    [[ "$CHILD_ID" == "dionysus" ]] && svc_key="jellyfin"
    SVC_NAMES+=("$svc_key")
    SVC_LABELS+=("${CHILD_NAME} (${CONTAINER_NAME})")
    CHILD_IDS+=("$CHILD_ID")
  done < <(find "$MANIFEST_DIR" -maxdepth 1 -name '*.manifest' 2>/dev/null | sort)
fi

if [[ -z "$TARGET" ]]; then
  echo "=== Stop Home Server Containers ==="
  echo "  0) Stop ALL containers"
  for i in "${!SVC_LABELS[@]}"; do
    printf '  %d) %s\n' "$((i + 1))" "${SVC_LABELS[$i]}"
  done
  choice="$(prompt_with_default "Choose option number" "0")"
  if [[ "$choice" == "0" ]]; then
    TARGET="ALL"
  elif [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#SVC_NAMES[@]} )); then
    TARGET="${SVC_NAMES[$((choice - 1))]}"
  else
    echo "Invalid selection: $choice" >&2
    exit 1
  fi
fi

# Map child id aliases (e.g. dionysus -> jellyfin, medusa -> navidrome, net-butler -> caddy)
case "${TARGET,,}" in
  all) TARGET="ALL" ;;
  dionysus) TARGET="jellyfin" ;;
  medusa) TARGET="navidrome" ;;
  net-butler) TARGET="caddy" ;;
esac

if [[ "$TARGET" == "ALL" ]]; then
  cmd=("${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" stop)
else
  cmd=("${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" stop "$TARGET")
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN: ${cmd[*]}"
  exit 0
fi

"${cmd[@]}"
echo "Stopped: ${TARGET}"
