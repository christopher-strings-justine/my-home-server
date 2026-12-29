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
URL_MODE="${URL_MODE:-direct}"
TAILSCALE_DNS="${TAILSCALE_DNS:-}"
TAILSCALE_SERVE_ENABLED="${TAILSCALE_SERVE_ENABLED:-0}"
USE_CADDY="${USE_CADDY:-0}"
PIHOLE_DNSMASQ_DIR="${PIHOLE_DNSMASQ_DIR:-${ROOT_DIR}/data/pihole/etc-dnsmasq.d}"
GLANCE_WEATHER_LOCATION="${GLANCE_WEATHER_LOCATION:-New York, United States}"
GLANCE_WEATHER_UNITS="${GLANCE_WEATHER_UNITS:-metric}"
GLANCE_HOUR_FORMAT="${GLANCE_HOUR_FORMAT:-24h}"
GLANCE_FIRST_DAY="${GLANCE_FIRST_DAY:-monday}"
GLANCE_NEWS_FEEDS="${GLANCE_NEWS_FEEDS:-world+tech}"
GLANCE_COMMUNITY_FEEDS="${GLANCE_COMMUNITY_FEEDS:-selfh+dev}"
JELLYFIN_API_KEY="${JELLYFIN_API_KEY:-}"
NAVIDROME_USER="${NAVIDROME_USER:-}"
NAVIDROME_PASS="${NAVIDROME_PASS:-}"

has_profile() {
  local target="$1"
  [[ ",${PROFILES}," == *",${target},"* ]]
}

service_url() {
  local sub="$1"
  local port="$2"
  local path="${3:-}"
  if [[ "$URL_MODE" == "custom-dns" && "$USE_CADDY" == "1" && "$HOMELAB_DOMAIN" != "localhost" ]]; then
    printf 'http://%s.%s%s' "$sub" "$HOMELAB_DOMAIN" "$path"
  elif [[ "$TAILSCALE_SERVE_ENABLED" == "1" && -n "$TAILSCALE_DNS" ]]; then
    printf 'https://%s:%s%s' "$TAILSCALE_DNS" "$port" "$path"
  else
    printf 'http://%s:%s%s' "$HOST_IP" "$port" "$path"
  fi
}

ensure_writable_dir() {
  local dir="$1"
  local recurse="${2:-0}"
  if [[ ! -d "$dir" ]]; then
    if ! mkdir -p "$dir" 2>/dev/null; then
      if command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
        sudo mkdir -p "$dir"
        sudo chown "$(id -u):$(id -g)" "$dir"
      else
        mkdir -p "$dir"
      fi
    fi
  fi
  if [[ -d "$dir" ]]; then
    local needs_chown=0
    [[ ! -w "$dir" ]] && needs_chown=1
    if [[ "$recurse" == "1" ]] && [[ -n "$(find "$dir" -maxdepth 2 ! -writable -print -quit 2>/dev/null || true)" ]]; then
      needs_chown=1
    fi
    if [[ "$needs_chown" -eq 1 ]] && command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
      if [[ "$recurse" == "1" ]]; then
        sudo chown -R "$(id -u):$(id -g)" "$dir"
      else
        sudo chown "$(id -u):$(id -g)" "$dir"
      fi
    fi
  fi
}

ensure_writable_dir "${ROOT_DIR}/generated" 1

ensure_writable_file_target() {
  local target="$1"
  if [[ -d "$target" ]]; then
    if ! rm -rf "$target" 2>/dev/null; then
      if command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
        sudo rm -rf "$target"
      else
        rm -rf "$target"
      fi
    fi
  elif [[ -e "$target" && ! -w "$target" ]] && command -v sudo >/dev/null 2>&1 && { [[ -t 0 ]] || sudo -n true 2>/dev/null; }; then
    sudo chown "$(id -u):$(id -g)" "$target"
  fi
}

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

JELLYFIN_WEB_URL="$(service_url "jellyfin" "${JELLYFIN_PORT:-8096}")"
if has_profile "jellyfin"; then
  HOST_NAMES+=("jellyfin.${HOMELAB_DOMAIN}")
  MONITOR_BLOCKS+=("              - title: Jellyfin Media
                url: ${JELLYFIN_WEB_URL}
                check-url: http://jellyfin:8096/health")
  HOMER_ITEMS+=("      - name: \"Jellyfin\"
        subtitle: \"Media Server\"
        url: \"${JELLYFIN_WEB_URL}\"")
fi

NAVIDROME_WEB_URL="$(service_url "navidrome" "${NAVIDROME_PORT:-4533}")"
if has_profile "navidrome"; then
  HOST_NAMES+=("navidrome.${HOMELAB_DOMAIN}")
  MONITOR_BLOCKS+=("              - title: Navidrome Music
                url: ${NAVIDROME_WEB_URL}
                check-url: http://navidrome:4533/ping")
  HOMER_ITEMS+=("      - name: \"Navidrome\"
        subtitle: \"Music Server\"
        url: \"${NAVIDROME_WEB_URL}\"")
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
# 3-column Home layout:
# - Left: Calendar + Hot News (replaces generic RSS Feed)
# - Center: Hacker News/Lobsters + Videos (Jellyfin Last Played -> Most Viewed) + Reddit
# - Right: Weather + Server Stats + Last Played Navidrome Music (replaces Markets)
# Plus a dedicated Homelab tab for service monitors.
if has_profile "glance"; then
ensure_writable_dir "${ROOT_DIR}/generated/glance" 1
GLANCE_YML="${ROOT_DIR}/generated/glance/glance.yml"
ensure_writable_file_target "$GLANCE_YML"
{
  cat <<EOF
pages:
  - name: Home
    columns:
      - size: small
        widgets:
          - type: clock
            hour-format: ${GLANCE_HOUR_FORMAT}

          - type: calendar
            first-day-of-week: ${GLANCE_FIRST_DAY}

          - type: rss
            title: Hot News
            limit: 12
            collapse-after: 5
            cache: 30m
            feeds:
EOF
  case "$GLANCE_NEWS_FEEDS" in
    tech)
      cat <<'EOF'
              - url: https://feeds.arstechnica.com/arstechnica/index
                title: Ars Technica
              - url: https://www.theverge.com/rss/index.xml
                title: The Verge
              - url: https://hnrss.org/frontpage
                title: Hacker News RSS
EOF
      ;;
    world)
      cat <<'EOF'
              - url: https://feeds.bbci.co.uk/news/world/rss.xml
                title: BBC World
              - url: https://www.theguardian.com/world/rss
                title: The Guardian
              - url: https://rss.nytimes.com/services/xml/rss/nyt/World.xml
                title: NYT World
EOF
      ;;
    http://*|https://*)
      cat <<EOF
              - url: ${GLANCE_NEWS_FEEDS}
                title: Custom Hot News
EOF
      ;;
    *)
      cat <<'EOF'
              - url: https://feeds.bbci.co.uk/news/rss.xml
                title: BBC News
              - url: https://rss.nytimes.com/services/xml/rss/nyt/HomePage.xml
                title: NY Times
              - url: https://feeds.arstechnica.com/arstechnica/index
                title: Ars Technica
EOF
      ;;
  esac

  cat <<'EOF'

      - size: full
        widgets:
          - type: group
            widgets:
              - type: hacker-news
              - type: lobsters
EOF

  if has_profile "jellyfin" && [[ -n "$JELLYFIN_API_KEY" ]]; then
    cat <<EOF
          - type: custom-api
            title: Videos (Jellyfin - Last Played & Most Viewed)
            url: http://jellyfin:8096/Users
            cache: 5m
            headers:
              X-Emby-Token: "\${JELLYFIN_API_KEY}"
            template: |
              {{ \$uid := .JSON.String "0.Id" }}
              {{ if not \$uid }}
                <p class="color-subdue">No Jellyfin users found.</p>
              {{ else }}
                {{ \$played := newRequest (concat "http://jellyfin:8096/Users/" \$uid "/Items") | withParameter "Recursive" "true" | withParameter "IncludeItemTypes" "Movie,Episode,Video" | withParameter "SortBy" "DatePlayed" | withParameter "SortOrder" "Descending" | withParameter "Filters" "IsPlayed" | withParameter "Limit" "6" | withHeader "X-Emby-Token" "\${JELLYFIN_API_KEY}" | getResponse }}
                {{ \$most := newRequest (concat "http://jellyfin:8096/Users/" \$uid "/Items") | withParameter "Recursive" "true" | withParameter "IncludeItemTypes" "Movie,Episode,Video" | withParameter "SortBy" "PlayCount" | withParameter "SortOrder" "Descending" | withParameter "Limit" "6" | withHeader "X-Emby-Token" "\${JELLYFIN_API_KEY}" | getResponse }}
                <div class="size-h5 color-subdue" style="margin-bottom: 6px;">LAST PLAYED</div>
                <div style="display: flex; overflow-x: auto; gap: 12px; padding-bottom: 10px; scroll-snap-type: x mandatory;">
                  {{ range \$played.JSON.Array "Items" }}
                    <a href="${JELLYFIN_WEB_URL}/web/#/details?id={{ .String "Id" }}" target="_blank" rel="noreferrer" style="flex: 0 0 175px; scroll-snap-align: start; text-decoration: none;">
                      <img src="${JELLYFIN_WEB_URL}/Items/{{ .String "Id" }}/Images/Primary?maxWidth=320&quality=80" alt="{{ .String "Name" }}" style="width: 100%; height: 100px; object-fit: cover; border-radius: 6px; background: rgba(255,255,255,0.06);" />
                      <div class="color-primary" style="font-size: 13px; margin-top: 6px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">{{ .String "Name" }}</div>
                      <div class="color-subdue" style="font-size: 11px;">Last Played • {{ .Int "UserData.PlayCount" }} plays</div>
                    </a>
                  {{ else }}
                    <span class="color-subdue">No recently played videos yet.</span>
                  {{ end }}
                </div>
                <div class="size-h5 color-subdue" style="margin: 8px 0 6px 0;">MOST VIEWED</div>
                <div style="display: flex; overflow-x: auto; gap: 12px; padding-bottom: 6px; scroll-snap-type: x mandatory;">
                  {{ range \$most.JSON.Array "Items" }}
                    {{ if gt (.Int "UserData.PlayCount") 0 }}
                    <a href="${JELLYFIN_WEB_URL}/web/#/details?id={{ .String "Id" }}" target="_blank" rel="noreferrer" style="flex: 0 0 175px; scroll-snap-align: start; text-decoration: none;">
                      <img src="${JELLYFIN_WEB_URL}/Items/{{ .String "Id" }}/Images/Primary?maxWidth=320&quality=80" alt="{{ .String "Name" }}" style="width: 100%; height: 100px; object-fit: cover; border-radius: 6px; background: rgba(255,255,255,0.06);" />
                      <div class="color-primary" style="font-size: 13px; margin-top: 6px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">{{ .String "Name" }}</div>
                      <div class="color-subdue" style="font-size: 11px;">{{ .Int "UserData.PlayCount" }} views</div>
                    </a>
                    {{ end }}
                  {{ else }}
                    <span class="color-subdue">No play counts recorded yet.</span>
                  {{ end }}
                </div>
              {{ end }}
EOF
  elif has_profile "jellyfin"; then
    cat <<EOF
          - type: html
            title: Videos (Jellyfin - Last Played & Most Viewed)
            source: |
              <div class="color-subdue" style="padding: 8px 0;">
                <p>Jellyfin is enabled. Add your API key (<strong>Jellyfin &rarr; Dashboard &rarr; API Keys</strong>) as <code>JELLYFIN_API_KEY</code> in <code>.env</code> and re-run <code>./install.sh</code> to display Last Played followed by Most Viewed videos here.</p>
                <p><a class="color-primary" href="${JELLYFIN_WEB_URL}" target="_blank" rel="noreferrer">Open Jellyfin &rarr;</a></p>
              </div>
EOF
  else
    cat <<'EOF'
          - type: html
            title: Videos (Jellyfin)
            source: |
              <div class="color-subdue" style="padding: 8px 0;">
                Enable the <code>jellyfin</code> profile in <code>./install.sh</code> to show Last Played &amp; Most Viewed Jellyfin videos here.
              </div>
EOF
  fi

  cat <<'EOF'
          - type: rss
            title: Community & Self-Hosted
            limit: 12
            collapse-after: 5
            cache: 1h
            feeds:
EOF
  case "$GLANCE_COMMUNITY_FEEDS" in
    dev)
      cat <<'EOF'
              - url: https://dev.to/feed
                title: DEV Community
              - url: https://github.blog/feed/
                title: GitHub Blog
              - url: https://stackoverflow.blog/feed/
                title: Stack Overflow
EOF
      ;;
    http://*|https://*)
      cat <<EOF
              - url: ${GLANCE_COMMUNITY_FEEDS}
                title: Community Feed
EOF
      ;;
    *)
      cat <<'EOF'
              - url: https://selfh.st/rss/
                title: selfh.st
              - url: https://dev.to/feed
                title: DEV Community
              - url: https://github.blog/feed/
                title: GitHub Blog
EOF
      ;;
  esac

  cat <<EOF

      - size: small
        widgets:
          - type: weather
            location: \${GLANCE_WEATHER_LOCATION}
            units: ${GLANCE_WEATHER_UNITS}
            hour-format: ${GLANCE_HOUR_FORMAT}

          - type: server-stats
            servers:
              - type: local
                name: Home Server
EOF

  if has_profile "navidrome" && [[ -n "$NAVIDROME_USER" && -n "$NAVIDROME_PASS" ]]; then
    cat <<EOF
          - type: custom-api
            title: Last Played Music (Navidrome)
            url: http://navidrome:4533/rest/getAlbumList2.view
            cache: 2m
            parameters:
              type: recent
              size: "6"
              u: "\${NAVIDROME_USER}"
              p: "\${NAVIDROME_PASS}"
              v: "1.16.1"
              c: "glance"
              f: "json"
            subrequests:
              nowplaying:
                url: http://navidrome:4533/rest/getNowPlaying.view
                parameters:
                  u: "\${NAVIDROME_USER}"
                  p: "\${NAVIDROME_PASS}"
                  v: "1.16.1"
                  c: "glance"
                  f: "json"
            template: |
              <ul class="list list-gap-10">
                {{ range .Subrequest.nowplaying.JSON.Array "subsonic-response.nowPlaying.entry" }}
                  <li>
                    <a class="size-h4 color-primary" href="${NAVIDROME_WEB_URL}" target="_blank" rel="noreferrer">&#9654; {{ .String "title" }}</a>
                    <div class="color-subdue">{{ .String "artist" }} &bull; Playing now</div>
                  </li>
                {{ end }}
                {{ range .JSON.Array "subsonic-response.albumList2.album" }}
                  <li>
                    <a class="size-h4 color-primary" href="${NAVIDROME_WEB_URL}/app/#/album/{{ .String "id" }}/show" target="_blank" rel="noreferrer">{{ .String "name" }}</a>
                    <div class="color-subdue">{{ .String "artist" }} &bull; {{ .Int "playCount" }} plays</div>
                  </li>
                {{ else }}
                  <li class="color-subdue">No recently played Navidrome tracks yet.</li>
                {{ end }}
              </ul>
EOF
  elif has_profile "navidrome"; then
    cat <<EOF
          - type: html
            title: Last Played Music (Navidrome)
            source: |
              <div class="color-subdue" style="padding: 8px 0;">
                <p>Navidrome is enabled. Set <code>NAVIDROME_USER</code> and <code>NAVIDROME_PASS</code> in <code>.env</code> and re-run <code>./install.sh</code> to show Last Played music here.</p>
                <p><a class="color-primary" href="${NAVIDROME_WEB_URL}" target="_blank" rel="noreferrer">Open Navidrome &rarr;</a></p>
              </div>
EOF
  else
    cat <<'EOF'
          - type: html
            title: Last Played Music (Navidrome)
            source: |
              <div class="color-subdue" style="padding: 8px 0;">
                Enable the <code>navidrome</code> profile in <code>./install.sh</code> to show Last Played Navidrome music here.
              </div>
EOF
  fi

  if [[ ${#MONITOR_BLOCKS[@]} -gt 0 ]]; then
    cat <<'EOF'

  - name: Homelab
    columns:
      - size: full
        widgets:
          - type: monitor
            title: Homelab Services
            cache: 30s
            sites:
EOF
    for block in "${MONITOR_BLOCKS[@]}"; do
      printf '%s\n' "$block"
    done
  fi
} > "$GLANCE_YML"
fi

# 2. Generate Homer config (b4bz/homer)
if has_profile "homer"; then
ensure_writable_dir "${ROOT_DIR}/generated/homer" 1
HOMER_YML="${ROOT_DIR}/generated/homer/config.yml"
ensure_writable_file_target "$HOMER_YML"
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
fi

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
ensure_writable_file_target "$CADDYFILE"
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
ensure_writable_file_target "$HOSTS_SNIPPET"
rm -f "$HOSTS_SNIPPET"
if [[ "$HOMELAB_DOMAIN" != "localhost" && ${#HOST_NAMES[@]} -gt 0 ]]; then
  printf '%s %s\n' "$HOST_IP" "${HOST_NAMES[*]}" > "$HOSTS_SNIPPET"
fi

if has_profile "pihole"; then
  ensure_writable_dir "$PIHOLE_DNSMASQ_DIR" 0
  PIHOLE_DNS_CONF="${PIHOLE_DNSMASQ_DIR}/02-homelab-dns.conf"
  ensure_writable_file_target "$PIHOLE_DNS_CONF"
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
ensure_writable_file_target "$SCRUTINY_OVERRIDE"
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
ensure_writable_file_target "$RCLONE_OVERRIDE"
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
