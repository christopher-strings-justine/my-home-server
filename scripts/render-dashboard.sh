#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"
MANIFEST_DIR="${ROOT_DIR}/generated/manifests"
CONFIG_DIR="${ROOT_DIR}/dashboard/config"
GEN_DIR="${ROOT_DIR}/generated"

if [[ -f "$ENV_FILE" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
fi

HOST_IP="${HOST_IP:-127.0.0.1}"
HOMELAB_DOMAIN="${HOMELAB_DOMAIN:-localhost}"
HOMELAB_SUBNET="${HOMELAB_SUBNET:-172.28.0.0/24}"
DASHBOARD_PORT="${DASHBOARD_PORT:-3000}"
USE_CADDY="${USE_CADDY:-0}"

mkdir -p "$CONFIG_DIR" "$GEN_DIR"

# Collect manifests sorted deterministically
mapfile -t MANIFESTS < <(find "$MANIFEST_DIR" -maxdepth 1 -name '*.manifest' 2>/dev/null | sort)

declare -a DASHBOARD_VOLUMES=()
declare -a COMPOSE_INCLUDES=()

CADDY_BLOCKS=""
if [[ "$USE_CADDY" == "1" ]]; then
  CADDY_BLOCKS+="http://home.${HOMELAB_DOMAIN} {
    reverse_proxy dashboard:3000
}

"
  if [[ -n "$HOST_IP" && "$HOST_IP" != "localhost" && "$HOST_IP" != "127.0.0.1" ]]; then
    CADDY_BLOCKS+="http://${HOST_IP} {
    reverse_proxy dashboard:3000
}

"
  fi
fi

# Build intermediate TSV records for Python JSON serializer
RECORDS_FILE="$(mktemp)"
DISKS_FILE="$(mktemp)"
trap 'rm -f "$RECORDS_FILE" "$DISKS_FILE"' EXIT

for mf in "${MANIFESTS[@]}"; do
  unset CHILD_ID CHILD_NAME CHILD_GROUP CONTAINER_NAME ICON DESCRIPTION INTERNAL_URL SETTINGS_PATH SUBDOMAIN HOST_PORT WIDGET_TYPE MOUNT_PATHS COMPOSE_FILES SERVICE_DIR
  # shellcheck disable=SC1090
  source "$mf"

  # Mount paths -> bind :ro into dashboard under /mnt/drives/<child_id>_<idx>
  IFS=':' read -r -a mpaths <<< "${MOUNT_PATHS:-}"
  idx=0
  for mp in "${mpaths[@]:-}"; do
    [[ -z "$mp" ]] && continue
    target="/mnt/drives/${CHILD_ID}_${idx}"
    DASHBOARD_VOLUMES+=("${mp}:${target}:ro")
    printf '%s\t%s\t%s\t%s\n' "${CHILD_ID}_${idx}" "${CHILD_NAME} (${mp})" "$target" "$mp" >> "$DISKS_FILE"
    idx=$((idx + 1))
  done

  # Compose include entries
  if [[ -n "${SERVICE_DIR:-}" && -n "${COMPOSE_FILES:-}" ]]; then
    IFS=':' read -r -a cfiles <<< "$COMPOSE_FILES"
    local_paths=""
    for cf in "${cfiles[@]}"; do
      if [[ -z "$local_paths" ]]; then
        local_paths="      - ${SERVICE_DIR}/${cf}"
      else
        local_paths+=$'\n'"      - ${SERVICE_DIR}/${cf}"
      fi
    done
    COMPOSE_INCLUDES+=("$local_paths")
  fi

  # Caddyfile block (skip net-butler itself)
  if [[ "$USE_CADDY" == "1" && "$CHILD_ID" != "net-butler" ]]; then
    upstream_host="${INTERNAL_URL#http://}"
    upstream_host="${upstream_host%%/*}"
    CADDY_BLOCKS+="http://${SUBDOMAIN}.${HOMELAB_DOMAIN} {
    reverse_proxy ${upstream_host}
}

"
  fi

  if [[ "$USE_CADDY" == "1" && "$CHILD_ID" != "net-butler" ]]; then
    href="http://${SUBDOMAIN}.${HOMELAB_DOMAIN}${SETTINGS_PATH}"
    caddy_href="$href"
  elif [[ "$USE_CADDY" == "1" && "$CHILD_ID" == "net-butler" ]]; then
    href="http://${SUBDOMAIN}.${HOMELAB_DOMAIN}/"
    caddy_href="$href"
  else
    href="http://${HOST_IP}:${HOST_PORT}${SETTINGS_PATH}"
    caddy_href=""
  fi

  case "${CHILD_ID}" in
    pihole) mat_icon="dns" ;;
    dionysus) mat_icon="movie" ;;
    medusa) mat_icon="library_music" ;;
    net-butler) mat_icon="router" ;;
    scrutiny) mat_icon="hard_drive" ;;
    *) mat_icon="apps" ;;
  esac

  probe_url="${INTERNAL_URL}"
  if [[ "$CHILD_ID" == "net-butler" ]]; then
    probe_url="http://caddy:80"
  fi

  printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "${CHILD_ID}" \
    "${CHILD_NAME}" \
    "${CHILD_GROUP}" \
    "${CONTAINER_NAME}" \
    "${DESCRIPTION:-${CHILD_NAME}}" \
    "${probe_url}" \
    "${SETTINGS_PATH}" \
    "${SUBDOMAIN}" \
    "${HOST_PORT}" \
    "${href}" \
    "${caddy_href}" \
    "${mat_icon}" >> "$RECORDS_FILE"
done

if [[ "$USE_CADDY" == "1" ]]; then
  CADDY_BLOCKS+="http://proxy.${HOMELAB_DOMAIN}, http://caddy {
    respond \"net-butler proxy healthy\" 200
}
"
  printf '%s' "$CADDY_BLOCKS" > "${GEN_DIR}/Caddyfile"
fi

# 1. dashboard/config/services.json
python3 - "$RECORDS_FILE" "$DISKS_FILE" "${CONFIG_DIR}/services.json" \
  "$HOST_IP" "$HOMELAB_DOMAIN" "$USE_CADDY" "$DASHBOARD_PORT" <<'PY'
import json
import sys

records_path, disks_path, out_path, host_ip, domain, use_caddy, port = sys.argv[1:8]

disks = [{"id": "root", "label": "System Root (/)", "path": "/"}]
with open(disks_path, "r", encoding="utf-8") as fh:
    for line in fh:
        line = line.rstrip("\n")
        if not line:
            continue
        did, label, path, src = line.split("\t")
        disks.append({
            "id": did,
            "label": label,
            "path": path,
            "source_path": src,
        })

services = []
with open(records_path, "r", encoding="utf-8") as fh:
    for line in fh:
        line = line.rstrip("\n")
        if not line:
            continue
        (
            cid,
            name,
            group,
            cname,
            desc,
            internal_url,
            settings_path,
            subdomain,
            host_port,
            href,
            caddy_href,
            icon,
        ) = line.split("\t")
        services.append({
            "id": cid,
            "name": name,
            "group": group,
            "container_name": cname,
            "description": desc,
            "internal_url": internal_url,
            "settings_path": settings_path,
            "subdomain": subdomain,
            "host_port": int(host_port) if host_port.isdigit() else host_port,
            "href": href,
            "caddy_href": caddy_href,
            "icon": icon,
        })

payload = {
    "title": "my-home-server",
    "host_ip": host_ip,
    "domain": domain,
    "use_caddy": use_caddy == "1",
    "dashboard_port": int(port),
    "disks": disks,
    "services": services,
}

with open(out_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2)
    fh.write("\n")
PY

# 2. generated/compose.mounts.yml (adds :ro drive mounts into dashboard)
{
  echo "services:"
  echo "  dashboard:"
  if [[ ${#DASHBOARD_VOLUMES[@]} -eq 0 ]]; then
    echo "    volumes: []"
  else
    echo "    volumes:"
    for vol in "${DASHBOARD_VOLUMES[@]}"; do
      printf '      - "%s"\n' "$vol"
    done
  fi
} > "${GEN_DIR}/compose.mounts.yml"

# 3. generated/compose.homelab.yml
{
  echo "include:"
  echo "  - path:"
  echo "      - ../dashboard/docker-compose.yml"
  echo "      - ./compose.mounts.yml"
  echo "    env_file: ../.env"
  if [[ ${#COMPOSE_INCLUDES[@]} -gt 0 ]]; then
    for inc in "${COMPOSE_INCLUDES[@]}"; do
      echo "  - path:"
      printf '%s\n' "$inc"
    done
  fi
  cat <<EOF

networks:
  homelab_net:
    name: homelab_net
    driver: bridge
    ipam:
      config:
        - subnet: \${HOMELAB_SUBNET:-${HOMELAB_SUBNET}}
EOF
} > "${GEN_DIR}/compose.homelab.yml"
