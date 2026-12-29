#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${1:-${ROOT_DIR}/.env}"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "Error: env file not found: $ENV_FILE" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1090
source "$ENV_FILE"
set +a

PROFILES="${COMPOSE_PROFILES:-}"
HOST_IP="${HOST_IP:-127.0.0.1}"
HOMELAB_DOMAIN="${HOMELAB_DOMAIN:-localhost}"
TAILSCALE_DNS="${TAILSCALE_DNS:-}"
USE_CADDY="${USE_CADDY:-0}"
PIHOLE_DNSMASQ_DIR="${PIHOLE_DNSMASQ_DIR:-${ROOT_DIR}/data/pihole/etc-dnsmasq.d}"

has_profile() {
  local target="$1"
  [[ ",${PROFILES}," == *",${target},"* ]]
}

service_url() {
  local sub="$1"
  local port="$2"
  local path="${3:-}"
  if [[ "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
    printf 'http://%s.%s%s' "$sub" "$HOMELAB_DOMAIN" "$path"
  elif [[ -n "$TAILSCALE_DNS" && "$USE_CADDY" == "1" ]]; then
    printf 'https://%s:%s%s' "$TAILSCALE_DNS" "$port" "$path"
  else
    printf 'http://%s:%s%s' "$HOST_IP" "$port" "$path"
  fi
}

mkdir -p "${ROOT_DIR}/generated/glance" "${ROOT_DIR}/generated/homer"

# Collect active monitor entries for Glance and Homer
declare -a MONITOR_BLOCKS=()
declare -a HOMER_ITEMS=()
declare -a HOST_NAMES=()

if has_profile "glance" || has_profile "homarr" || has_profile "homer"; then
  HOST_NAMES+=("home.${HOMELAB_DOMAIN}")
fi

if has_profile "pihole"; then
  HOST_NAMES+=("pihole.${HOMELAB_DOMAIN}")
  u="$(service_url "pihole" "${PIHOLE_PORT:-8080}" "/admin")"
  MONITOR_BLOCKS+=("              - title: Pi-hole DNS
                url: ${u}
                check-url: http://pihole:80/admin/login")
  HOMER_ITEMS+=("      - name: \"Pi-hole\"
        subtitle: \"DNS Ad-Blocker\"
        url: \"${u}\"")
fi

if has_profile "jellyfin"; then
  HOST_NAMES+=("jellyfin.${HOMELAB_DOMAIN}")
  u="$(service_url "jellyfin" "${JELLYFIN_PORT:-8096}")"
  MONITOR_BLOCKS+=("              - title: Jellyfin Media
                url: ${u}
                check-url: http://jellyfin:8096/health")
  HOMER_ITEMS+=("      - name: \"Jellyfin\"
        subtitle: \"Media Server\"
        url: \"${u}\"")
fi

if has_profile "navidrome"; then
  HOST_NAMES+=("navidrome.${HOMELAB_DOMAIN}")
  u="$(service_url "navidrome" "${NAVIDROME_PORT:-4533}")"
  MONITOR_BLOCKS+=("              - title: Navidrome Music
                url: ${u}
                check-url: http://navidrome:4533/ping")
  HOMER_ITEMS+=("      - name: \"Navidrome\"
        subtitle: \"Music Server\"
        url: \"${u}\"")
fi

if has_profile "scrutiny"; then
  HOST_NAMES+=("scrutiny.${HOMELAB_DOMAIN}")
  u="$(service_url "scrutiny" "${SCRUTINY_PORT:-8086}")"
  MONITOR_BLOCKS+=("              - title: Scrutiny SMART
                url: ${u}
                check-url: http://scrutiny:8080/api/health")
  HOMER_ITEMS+=("      - name: \"Scrutiny\"
        subtitle: \"Disk S.M.A.R.T. Health\"
        url: \"${u}\"")
fi

if has_profile "rclone"; then
  HOST_NAMES+=("cloud.${HOMELAB_DOMAIN}")
  u="$(service_url "cloud" "${RCLONE_PORT:-5572}")"
  MONITOR_BLOCKS+=("              - title: Rclone Cloud Disks
                url: ${u}
                check-url: http://rclone:5572/")
  HOMER_ITEMS+=("      - name: \"Rclone Cloud\"
        subtitle: \"Drive / Dropbox / iCloud / S3\"
        url: \"${u}\"")
fi

if has_profile "caddy"; then
  caddy_url="http://${HOST_IP}:${CADDY_HTTP_PORT:-80}"
  [[ -n "$TAILSCALE_DNS" ]] && caddy_url="https://${TAILSCALE_DNS}"
  MONITOR_BLOCKS+=("              - title: Caddy Proxy
                url: ${caddy_url}
                check-url: http://caddy:80/")
fi

# 1. Generate Glance config (official glanceapp/glance)
GLANCE_YML="${ROOT_DIR}/generated/glance/glance.yml"
{
  cat <<'EOF'
pages:
  - name: Home
    columns:
      - size: small
        widgets:
          - type: server-stats
            servers:
              - type: local
                name: Home Server
          - type: clock
            hour-format: 24h
      - size: full
        widgets:
EOF
  if [[ ${#MONITOR_BLOCKS[@]} -gt 0 ]]; then
    cat <<'EOF'
          - type: monitor
            title: Homelab Services
            cache: 30s
            sites:
EOF
    for block in "${MONITOR_BLOCKS[@]}"; do
      printf '%s\n' "$block"
    done
  else
    cat <<'EOF'
          - type: bookmarks
            title: Homelab Services
            groups:
              - title: Getting Started
                links:
                  - title: No extra services selected
                    url: "#"
EOF
  fi
} > "$GLANCE_YML"

# 2. Generate Homer config (b4bz/homer)
HOMER_YML="${ROOT_DIR}/generated/homer/config.yml"
{
  cat <<'EOF'
title: "my-home-server"
subtitle: "Homelab Control Center"
columns: "3"
connectivityCheck: true
EOF
  if [[ ${#HOMER_ITEMS[@]} -gt 0 ]]; then
    cat <<'EOF'
services:
  - name: "Services"
    items:
EOF
    for item in "${HOMER_ITEMS[@]}"; do
      printf '%s\n' "$item"
    done
  else
    echo "services: []"
  fi
} > "$HOMER_YML"

# 3. Generate Caddyfile (admin bound strictly to 127.0.0.1:2019; links Tailscale + local DNS)
DASHBOARD_UPSTREAM=""
if has_profile "glance"; then
  DASHBOARD_UPSTREAM="glance:8080"
elif has_profile "homarr"; then
  DASHBOARD_UPSTREAM="homarr:7575"
elif has_profile "homer"; then
  DASHBOARD_UPSTREAM="homer:8080"
fi

CADDYFILE="${ROOT_DIR}/generated/Caddyfile"
{
  cat <<'EOF'
{
	admin 127.0.0.1:2019
}

EOF
  if [[ -n "$DASHBOARD_UPSTREAM" ]]; then
    cat <<EOF
http://home.${HOMELAB_DOMAIN} {
	reverse_proxy ${DASHBOARD_UPSTREAM}
}

EOF
  fi

  has_profile "pihole" && cat <<EOF
http://pihole.${HOMELAB_DOMAIN} {
	reverse_proxy pihole:80
}

EOF
  has_profile "jellyfin" && cat <<EOF
http://jellyfin.${HOMELAB_DOMAIN} {
	reverse_proxy jellyfin:8096
}

EOF
  has_profile "navidrome" && cat <<EOF
http://navidrome.${HOMELAB_DOMAIN} {
	reverse_proxy navidrome:4533
}

EOF
  has_profile "scrutiny" && cat <<EOF
http://scrutiny.${HOMELAB_DOMAIN} {
	reverse_proxy scrutiny:8080
}

EOF
  has_profile "rclone" && cat <<EOF
http://cloud.${HOMELAB_DOMAIN} {
	reverse_proxy rclone:5572
}

EOF

  if [[ -n "$TAILSCALE_DNS" ]]; then
    echo "http://${TAILSCALE_DNS}, :80 {"
  else
    echo ":80 {"
  fi
  if has_profile "pihole"; then
    cat <<'EOF'
	handle /admin* {
		reverse_proxy pihole:80
	}
EOF
  fi
  if [[ -n "$DASHBOARD_UPSTREAM" ]]; then
    cat <<EOF
	handle {
		reverse_proxy ${DASHBOARD_UPSTREAM}
	}
EOF
  else
    cat <<'EOF'
	respond "my-home-server proxy is running" 200
EOF
  fi
  echo "}"
} > "$CADDYFILE"

# 4. Generate free local-only DNS configs (Pi-hole wildcard + /etc/hosts snippet)
HOSTS_SNIPPET="${ROOT_DIR}/generated/hosts.snippet"
rm -f "$HOSTS_SNIPPET"
if [[ "$HOMELAB_DOMAIN" != "localhost" && ${#HOST_NAMES[@]} -gt 0 ]]; then
  printf '%s %s\n' "$HOST_IP" "${HOST_NAMES[*]}" > "$HOSTS_SNIPPET"
fi

if has_profile "pihole"; then
  mkdir -p "$PIHOLE_DNSMASQ_DIR"
  PIHOLE_DNS_CONF="${PIHOLE_DNSMASQ_DIR}/02-homelab-dns.conf"
  if [[ "$HOMELAB_DOMAIN" != "localhost" ]]; then
    cat <<EOF > "$PIHOLE_DNS_CONF"
# Auto-generated by my-home-server for free local-only wildcard DNS
address=/.${HOMELAB_DOMAIN}/${HOST_IP}
EOF
  else
    rm -f "$PIHOLE_DNS_CONF"
  fi
fi

# 5. Generate optional Scrutiny block-device override (only existing devices)
SCRUTINY_OVERRIDE="${ROOT_DIR}/generated/compose.scrutiny-devices.yml"
rm -f "$SCRUTINY_OVERRIDE"
if has_profile "scrutiny"; then
  devices=()
  for dev in /dev/sd[a-z] /dev/nvme[0-9]n[0-9]; do
    [[ -b "$dev" ]] && devices+=("$dev")
  done
  if [[ ${#devices[@]} -gt 0 ]]; then
    {
      echo "services:"
      echo "  scrutiny:"
      echo "    devices:"
      for dev in "${devices[@]}"; do
        echo "      - ${dev}:${dev}"
      done
    } > "$SCRUTINY_OVERRIDE"
  fi
fi

# 6. Generate optional Rclone FUSE mount override when /dev/fuse exists
RCLONE_OVERRIDE="${ROOT_DIR}/generated/compose.rclone-fuse.yml"
rm -f "$RCLONE_OVERRIDE"
if has_profile "rclone" && [[ -c /dev/fuse ]]; then
  cat <<'EOF' > "$RCLONE_OVERRIDE"
services:
  rclone:
    cap_add:
      - SYS_ADMIN
    devices:
      - /dev/fuse:/dev/fuse
    security_opt:
      - apparmor:unconfined
EOF
fi
