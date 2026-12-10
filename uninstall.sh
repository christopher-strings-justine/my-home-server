#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${ROOT_DIR}/lib/common.sh"

COMPOSE_FILE="${ROOT_DIR}/generated/compose.homelab.yml"
ENV_FILE="${ROOT_DIR}/.env"
MANIFEST_DIR="${ROOT_DIR}/generated/manifests"
DRY_RUN=0
AUTO_YES=0
REMOVE_DATA=0
TARGET=""

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [OPTIONS] [CHILD_ID]

Remove one individual app or uninstall the entire my-home-server stack.
External media/music drives (like /mnt/mydrive or ~/Music) are NEVER deleted.

Options:
  --all          Uninstall all containers, homelab_net, and generated configs
  --remove-data  Also remove internal app config/databases (never external media)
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

declare -a MF_FILES=()
declare -a MF_IDS=()
declare -a MF_LABELS=()
declare -a MF_SVCS=()

if [[ -d "$MANIFEST_DIR" ]]; then
  while IFS= read -r mf; do
    unset CHILD_ID CHILD_NAME CONTAINER_NAME
    # shellcheck disable=SC1090
    source "$mf"
    svc_key="$CONTAINER_NAME"
    [[ "$CHILD_ID" == "medusa" ]] && svc_key="navidrome"
    [[ "$CHILD_ID" == "dionysus" ]] && svc_key="jellyfin"
    MF_FILES+=("$mf")
    MF_IDS+=("$CHILD_ID")
    MF_LABELS+=("${CHILD_NAME} (${CHILD_ID})")
    MF_SVCS+=("$svc_key")
  done < <(find "$MANIFEST_DIR" -maxdepth 1 -name '*.manifest' 2>/dev/null | sort)
fi

if [[ -z "$TARGET" ]]; then
  echo "=== Uninstall Home Server Apps ==="
  echo "  0) Uninstall ENTIRE my-home-server stack (all containers & homelab_net)"
  for i in "${!MF_LABELS[@]}"; do
    printf '  %d) Remove %s only\n' "$((i + 1))" "${MF_LABELS[$i]}"
  done
  choice="$(prompt_with_default "Choose option number" "0")"
  if [[ "$choice" == "0" ]]; then
    TARGET="ALL"
  elif [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#MF_IDS[@]} )); then
    TARGET="${MF_IDS[$((choice - 1))]}"
  else
    echo "Invalid selection: $choice" >&2
    exit 1
  fi
fi

if [[ "$DRY_RUN" -eq 0 ]]; then
  ensure_docker_running 0
fi

if [[ "${TARGET^^}" == "ALL" ]]; then
  if [[ "$AUTO_YES" -eq 0 ]]; then
    prompt_yes_no "Stop and remove ALL my-home-server containers and homelab_net?" "Y" || exit 0
    if [[ "$REMOVE_DATA" -eq 0 ]]; then
      prompt_yes_no "Also remove internal cloned children/ and service databases (your external media drives are safe)?" "N" && REMOVE_DATA=1 || true
    fi
  fi

  if [[ "$DRY_RUN" -eq 1 ]]; then
    echo "DRY_RUN: ${DOCKER_COMPOSE_CMD[*]} --env-file $ENV_FILE -f $COMPOSE_FILE down --remove-orphans"
    echo "DRY_RUN: docker network rm homelab_net"
    exit 0
  fi

  if [[ -f "$COMPOSE_FILE" ]]; then
    "${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" down --remove-orphans || true
  fi
  if [[ "${DOCKER_COMPOSE_CMD[0]}" == "sudo" ]]; then
    sudo docker network rm homelab_net >/dev/null 2>&1 || true
  else
    docker network rm homelab_net >/dev/null 2>&1 || true
  fi
  rm -rf "${ROOT_DIR}/generated"
  if [[ "$REMOVE_DATA" -eq 1 ]]; then
    rm -rf "${ROOT_DIR}/children" "${ROOT_DIR}/services/pihole/etc-pihole" "${ROOT_DIR}/services/pihole/etc-dnsmasq.d" "${ROOT_DIR}/services/scrutiny/config" "${ROOT_DIR}/services/scrutiny/influxdb"
  fi
  echo "Full uninstall complete. External media/music drives were not touched."
  exit 0
fi

# Individual child uninstall
found_idx=-1
for i in "${!MF_IDS[@]}"; do
  if [[ "${MF_IDS[$i],,}" == "${TARGET,,}" || "${MF_SVCS[$i],,}" == "${TARGET,,}" ]]; then
    found_idx="$i"
    break
  fi
done

[[ "$found_idx" -ge 0 ]] || { echo "Error: app '$TARGET' is not installed." >&2; exit 1; }

child_id="${MF_IDS[$found_idx]}"
svc_key="${MF_SVCS[$found_idx]}"
mf_file="${MF_FILES[$found_idx]}"

if [[ "$AUTO_YES" -eq 0 ]]; then
  prompt_yes_no "Remove ${MF_LABELS[$found_idx]} from my-home-server (external media is safe)?" "Y" || exit 0
fi

if [[ "$DRY_RUN" -eq 1 ]]; then
  echo "DRY_RUN: ${DOCKER_COMPOSE_CMD[*]} --env-file $ENV_FILE -f $COMPOSE_FILE rm -sf $svc_key"
  echo "DRY_RUN: remove $mf_file and re-render dashboard"
  exit 0
fi

if [[ -f "$COMPOSE_FILE" ]]; then
  "${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" rm -sf "$svc_key" || true
fi
rm -f "$mf_file"
"${ROOT_DIR}/scripts/render-dashboard.sh"
if [[ -f "$COMPOSE_FILE" ]]; then
  "${DOCKER_COMPOSE_CMD[@]}" --env-file "$ENV_FILE" -f "$COMPOSE_FILE" up -d --remove-orphans || true
fi
echo "Removed ${MF_LABELS[$found_idx]} and updated dashboard."
