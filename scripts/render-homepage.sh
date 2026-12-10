#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${ROOT_DIR}/.env"
MANIFEST_DIR="${ROOT_DIR}/generated/manifests"
CONFIG_DIR="${ROOT_DIR}/homepage/config"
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
HOMEPAGE_PORT="${HOMEPAGE_PORT:-3000}"
USE_CADDY="${USE_CADDY:-0}"

mkdir -p "$CONFIG_DIR" "$GEN_DIR"

# 1. docker.yaml
cat > "${CONFIG_DIR}/docker.yaml" <<'EOF'
---
my-docker:
  socket: /var/run/docker.sock
EOF

# Collect manifests sorted deterministically
mapfile -t MANIFESTS < <(find "$MANIFEST_DIR" -maxdepth 1 -name '*.manifest' 2>/dev/null | sort)

# Track unique groups and disk mount paths
declare -a SERVICE_GROUPS=()
declare -a DISK_PATHS=("/")
declare -a HOMEPAGE_VOLUMES=()
declare -a COMPOSE_INCLUDES=()

add_unique_group() {
  local g="$1"
  local existing
  for existing in "${SERVICE_GROUPS[@]:-}"; do
    [[ "$existing" == "$g" ]] && return 0
  done
  SERVICE_GROUPS+=("$g")
}

# Parse manifests to build volumes, disks, groups, includes, and Caddyfile
CADDY_BLOCKS=""
if [[ "$USE_CADDY" == "1" ]]; then
  CADDY_BLOCKS+="http://home.${HOMELAB_DOMAIN} {
    reverse_proxy homepage:3000
}

"
  if [[ -n "$HOST_IP" && "$HOST_IP" != "localhost" && "$HOST_IP" != "127.0.0.1" ]]; then
    CADDY_BLOCKS+="http://${HOST_IP} {
    reverse_proxy homepage:3000
}

"
  fi
fi

for mf in "${MANIFESTS[@]}"; do
  unset CHILD_ID CHILD_NAME CHILD_GROUP CONTAINER_NAME ICON DESCRIPTION INTERNAL_URL SETTINGS_PATH SUBDOMAIN HOST_PORT WIDGET_TYPE MOUNT_PATHS COMPOSE_FILES SERVICE_DIR
  # shellcheck disable=SC1090
  source "$mf"
  add_unique_group "$CHILD_GROUP"

  # Mount paths -> bind :ro into homepage under /mnt/drives/<child_id>_<idx>
  IFS=':' read -r -a mpaths <<< "${MOUNT_PATHS:-}"
  idx=0
  for mp in "${mpaths[@]:-}"; do
    [[ -z "$mp" ]] && continue
    target="/mnt/drives/${CHILD_ID}_${idx}"
    HOMEPAGE_VOLUMES+=("${mp}:${target}:ro")
    DISK_PATHS+=("$target")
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
done

if [[ "$USE_CADDY" == "1" ]]; then
  CADDY_BLOCKS+="http://proxy.${HOMELAB_DOMAIN} {
    respond \"net-butler proxy healthy\" 200
}
"
  printf '%s' "$CADDY_BLOCKS" > "${GEN_DIR}/Caddyfile"
fi

# 2. settings.yaml
{
  cat <<EOF
---
title: Homelab Control Center
base: http://$([[ "$USE_CADDY" == "1" ]] && echo "home.${HOMELAB_DOMAIN}" || echo "${HOST_IP}:${HOMEPAGE_PORT}")
showStats: true

layout:
EOF
  for g in "${SERVICE_GROUPS[@]:-}"; do
    printf '  %s:\n    style: grid\n    columns: 2\n' "$g"
  done
} > "${CONFIG_DIR}/settings.yaml"

# 3. widgets.yaml
{
  cat <<'EOF'
---
- logo:
    icon: homebox

- datetime:
    text_size: xl
    format:
      dateStyle: long
      timeStyle: short

- resources:
    label: Storage & System Health
    expanded: true
    cpu: true
    memory: true
    disk:
EOF
  for dp in "${DISK_PATHS[@]}"; do
    printf '      - "%s"\n' "$dp"
  done
  cat <<'EOF'

- search:
    provider: duckduckgo
    target: _blank
EOF
} > "${CONFIG_DIR}/widgets.yaml"

# 4. services.yaml
{
  echo "---"
  for g in "${SERVICE_GROUPS[@]:-}"; do
    printf -- '- %s:\n' "$g"
    for mf in "${MANIFESTS[@]}"; do
      unset CHILD_ID CHILD_NAME CHILD_GROUP CONTAINER_NAME ICON DESCRIPTION INTERNAL_URL SETTINGS_PATH SUBDOMAIN HOST_PORT WIDGET_TYPE MOUNT_PATHS COMPOSE_FILES SERVICE_DIR
      # shellcheck disable=SC1090
      source "$mf"
      [[ "$CHILD_GROUP" == "$g" ]] || continue

      if [[ "$USE_CADDY" == "1" && "$CHILD_ID" != "net-butler" ]]; then
        href="http://${SUBDOMAIN}.${HOMELAB_DOMAIN}${SETTINGS_PATH}"
      elif [[ "$USE_CADDY" == "1" && "$CHILD_ID" == "net-butler" ]]; then
        href="http://${SUBDOMAIN}.${HOMELAB_DOMAIN}/"
      else
        href="http://${HOST_IP}:${HOST_PORT}${SETTINGS_PATH}"
      fi

      cat <<EOF
    - ${CHILD_NAME}:
        icon: ${ICON:-docker.png}
        href: ${href}
        description: ${DESCRIPTION:-${CHILD_NAME}}
        server: my-docker
        container: ${CONTAINER_NAME}
        showStats: true
        siteMonitor: ${INTERNAL_URL}
        ping: ${CONTAINER_NAME}
EOF
      case "$WIDGET_TYPE" in
        pihole)
          cat <<EOF
        widget:
          type: pihole
          url: http://pihole:80
          key: \${HOMEPAGE_VAR_PIHOLE_KEY}
EOF
          ;;
        jellyfin)
          cat <<EOF
        widget:
          type: jellyfin
          url: ${INTERNAL_URL}
          key: \${HOMEPAGE_VAR_JELLYFIN_KEY}
EOF
          ;;
        navidrome)
          cat <<EOF
        widget:
          type: navidrome
          url: ${INTERNAL_URL}
          user: \${HOMEPAGE_VAR_NAVIDROME_USER}
          password: \${HOMEPAGE_VAR_NAVIDROME_PASSWORD}
EOF
          ;;
        scrutiny)
          cat <<EOF
        widget:
          type: scrutiny
          url: ${INTERNAL_URL}
EOF
          ;;
      esac
    done
  done
} > "${CONFIG_DIR}/services.yaml"

# 5. generated/compose.mounts.yml (adds :ro drive mounts into homepage)
{
  echo "services:"
  echo "  homepage:"
  echo "    volumes:"
  for vol in "${HOMEPAGE_VOLUMES[@]:-}"; do
    printf '      - "%s"\n' "$vol"
  done
} > "${GEN_DIR}/compose.mounts.yml"

# 6. generated/compose.homelab.yml
{
  echo "include:"
  echo "  - path:"
  echo "      - ../homepage/docker-compose.yml"
  echo "      - ./compose.mounts.yml"
  echo "    env_file: ../.env"
  for inc in "${COMPOSE_INCLUDES[@]:-}"; do
    echo "  - path:"
    printf '%s\n' "$inc"
  done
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
