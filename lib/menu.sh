#!/usr/bin/env bash
# Archinstall-style interactive configuration menu for install.sh

service_is_selected() {
  local svc="$1"
  [[ ",${APPS_LIST}," == *",${svc},"* ]]
}

toggle_service() {
  local svc="$1"
  local -a cur=()
  local -a out=()
  local item
  IFS=',' read -r -a cur <<< "$APPS_LIST"
  local found=0
  for item in "${cur[@]:-}"; do
    [[ -z "$item" ]] && continue
    if [[ "$item" == "$svc" ]]; then
      found=1
    else
      out+=("$item")
    fi
  done
  if [[ "$found" -eq 0 ]]; then
    out+=("$svc")
  fi
  APPS_LIST="$(IFS=','; echo "${out[*]:-}")"
}

menu_dashboard() {
  echo ""
  echo "=== 1) Select Dashboard ==="
  echo "  1) glance  (3-column Home: Hot News, Jellyfin Videos, Navidrome Music, Weather) [default]"
  echo "  2) homarr  (ghcr.io/homarr-labs/homarr)"
  echo "  3) homer   (b4bz/homer)"
  echo "  4) none    (headless services only)"
  local choice
  choice="$(prompt_with_default "Choose dashboard" "$DASHBOARD")"
  case "${choice,,}" in
    1|glance) DASHBOARD="glance" ;;
    2|homarr) DASHBOARD="homarr" ;;
    3|homer) DASHBOARD="homer" ;;
    4|none) DASHBOARD="none" ;;
    *) echo "Invalid option: $choice" ;;
  esac
}

menu_services() {
  while true; do
    echo ""
    echo "=== 2) Toggle Services (strictly ONLY checked items will run) ==="
    local -a keys=("caddy" "pihole" "jellyfin" "navidrome" "scrutiny" "rclone")
    local -a descs=(
      "Caddy Reverse Proxy (subdomains + Tailscale HTTPS)"
      "Pi-hole DNS Ad-Blocker (free wildcard local DNS)"
      "Jellyfin Media Server"
      "Navidrome Music Server"
      "Scrutiny S.M.A.R.T. Disk Health"
      "Rclone Online Cloud Disks (Drive, Dropbox, iCloud, S3)"
    )
    local i mark
    for i in "${!keys[@]}"; do
      mark=" "
      service_is_selected "${keys[$i]}" && mark="x"
      printf '  %d) [%s] %-10s - %s\n' "$((i + 1))" "$mark" "${keys[$i]}" "${descs[$i]}"
    done
    echo "  a) Select all   n) Clear all   b) Back"
    local input tok
    read -r -p "Toggle numbers (e.g. '1 2 3'), a, n, or b: " input
    case "${input,,}" in
      b|"") return 0 ;;
      a|all) APPS_LIST="caddy,pihole,jellyfin,navidrome,scrutiny,rclone" ;;
      n|none) APPS_LIST="" ;;
      *)
        for tok in $input; do
          if [[ "$tok" =~ ^[1-6]$ ]]; then
            toggle_service "${keys[$((tok - 1))]}"
          fi
        done
        ;;
    esac
  done
}

menu_local_dns() {
  while true; do
    local hosts_mode="prompt"
    [[ "$WRITE_HOSTS_MODE" == "enable" ]] && hosts_mode="yes (/etc/hosts)"
    [[ "$WRITE_HOSTS_MODE" == "skip" ]] && hosts_mode="no"
    echo ""
    echo "=== 3) Free Local-Only DNS (No Paid Domain Required) ==="
    echo "  Current domain: ${HOMELAB_DOMAIN}"
    echo "  1) Preset: home.arpa       (RFC 8375 local domain - recommended)"
    echo "  2) Preset: mylab.lan       (LAN domain)"
    echo "  3) Preset: homelab.local   (mDNS/local domain)"
    echo "  4) Custom any-name domain  (type anything like nas.home, box.internal)"
    echo "  5) Disable custom DNS      (use localhost / IP:port)"
    echo "  6) /etc/hosts fallback     : ${hosts_mode} (used when Pi-hole is off)"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) HOMELAB_DOMAIN="home.arpa"; DOMAIN_EXPLICIT=1 ;;
      2) HOMELAB_DOMAIN="mylab.lan"; DOMAIN_EXPLICIT=1 ;;
      3) HOMELAB_DOMAIN="homelab.local"; DOMAIN_EXPLICIT=1 ;;
      4)
        HOMELAB_DOMAIN="$(prompt_with_default "Enter custom local domain" "$HOMELAB_DOMAIN")"
        DOMAIN_EXPLICIT=1
        ;;
      5) HOMELAB_DOMAIN="localhost"; DOMAIN_EXPLICIT=1 ;;
      6)
        if prompt_yes_no "Write *.${HOMELAB_DOMAIN} entries to /etc/hosts when Pi-hole is disabled?" "Y"; then
          WRITE_HOSTS_MODE="enable"
        else
          WRITE_HOSTS_MODE="skip"
        fi
        ;;
    esac
  done
}

menu_network() {
  while true; do
    echo ""
    echo "=== 4) Network, Host IP & Ports ==="
    echo "  1) Host IP           : ${HOST_IP}"
    echo "  2) Docker Subnet     : ${HOMELAB_SUBNET}"
    echo "  3) Dashboard Ports   : Glance=${GLANCE_PORT}, Homarr=${HOMARR_PORT}, Homer=${HOMER_PORT}"
    echo "  4) Service Ports     : Caddy=${CADDY_HTTP_PORT}/${CADDY_HTTPS_PORT}, Pi-hole=${PIHOLE_PORT}, Jellyfin=${JELLYFIN_PORT}, Navidrome=${NAVIDROME_PORT}, Rclone=${RCLONE_PORT}, Scrutiny=${SCRUTINY_PORT}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) HOST_IP="$(prompt_with_default "Host LAN or Tailscale IP" "$HOST_IP")" ;;
      2) HOMELAB_SUBNET="$(prompt_with_default "homelab_net CIDR subnet" "$HOMELAB_SUBNET")" ;;
      3)
        GLANCE_PORT="$(prompt_with_default "Glance port" "$GLANCE_PORT")"
        HOMARR_PORT="$(prompt_with_default "Homarr port" "$HOMARR_PORT")"
        HOMER_PORT="$(prompt_with_default "Homer port" "$HOMER_PORT")"
        ;;
      4)
        CADDY_HTTP_PORT="$(prompt_with_default "Caddy HTTP port" "$CADDY_HTTP_PORT")"
        CADDY_HTTPS_PORT="$(prompt_with_default "Caddy HTTPS port" "$CADDY_HTTPS_PORT")"
        PIHOLE_PORT="$(prompt_with_default "Pi-hole web port" "$PIHOLE_PORT")"
        JELLYFIN_PORT="$(prompt_with_default "Jellyfin port" "$JELLYFIN_PORT")"
        NAVIDROME_PORT="$(prompt_with_default "Navidrome port" "$NAVIDROME_PORT")"
        RCLONE_PORT="$(prompt_with_default "Rclone WebUI port" "$RCLONE_PORT")"
        SCRUTINY_PORT="$(prompt_with_default "Scrutiny port" "$SCRUTINY_PORT")"
        ;;
    esac
  done
}

menu_glance_widgets() {
  while true; do
    local jf_state="unset" nd_state="unset"
    [[ -n "$JELLYFIN_API_KEY" ]] && jf_state="configured"
    [[ -n "$NAVIDROME_USER" && -n "$NAVIDROME_PASS" ]] && nd_state="configured (${NAVIDROME_USER})"
    echo ""
    echo "=== 5) Glance Widgets & Locations ==="
    echo "  1) Weather Location  : ${GLANCE_WEATHER_LOCATION} (${GLANCE_WEATHER_UNITS})"
    echo "  2) Weather Units     : ${GLANCE_WEATHER_UNITS} (metric / imperial)"
    echo "  3) Clock & Calendar  : ${GLANCE_HOUR_FORMAT}, week starts ${GLANCE_FIRST_DAY}"
    echo "  4) Hot News Feeds    : ${GLANCE_NEWS_FEEDS} (world+tech / tech / world / custom RSS URL)"
    echo "  5) Reddit Communities: ${GLANCE_SUBREDDITS}"
    echo "  6) Jellyfin Videos   : ${jf_state} (Last Played -> Most Viewed)"
    echo "  7) Navidrome Music   : ${nd_state} (Last Played Music in Market slot)"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) GLANCE_WEATHER_LOCATION="$(prompt_with_default "City/Region for Weather widget" "$GLANCE_WEATHER_LOCATION")" ;;
      2)
        if [[ "$GLANCE_WEATHER_UNITS" == "metric" ]]; then
          GLANCE_WEATHER_UNITS="imperial"
        else
          GLANCE_WEATHER_UNITS="metric"
        fi
        ;;
      3)
        if [[ "$GLANCE_HOUR_FORMAT" == "24h" ]]; then
          GLANCE_HOUR_FORMAT="12h"
        else
          GLANCE_HOUR_FORMAT="24h"
        fi
        if [[ "$GLANCE_FIRST_DAY" == "monday" ]]; then
          GLANCE_FIRST_DAY="sunday"
        else
          GLANCE_FIRST_DAY="monday"
        fi
        ;;
      4)
        echo "  Presets: world+tech (BBC/NYT/Ars), tech (Ars/Verge/HN), world (BBC/Guardian/NYT), or paste https://... RSS URL"
        GLANCE_NEWS_FEEDS="$(prompt_with_default "Hot News preset or custom RSS URL" "$GLANCE_NEWS_FEEDS")"
        ;;
      5) GLANCE_SUBREDDITS="$(prompt_with_default "Comma-separated subreddits" "$GLANCE_SUBREDDITS")" ;;
      6)
        read -r -s -p "Enter Jellyfin API key (empty to skip): " JELLYFIN_API_KEY
        echo >&2
        ;;
      7)
        NAVIDROME_USER="$(prompt_with_default "Navidrome username" "${NAVIDROME_USER:-admin}")"
        read -r -s -p "Enter Navidrome password: " NAVIDROME_PASS
        echo >&2
        ;;
    esac
  done
}

menu_paths() {
  while true; do
    echo ""
    echo "=== 6) Media, Cloud & Runtime Paths ==="
    echo "  1) Jellyfin Media Dir     : ${JELLYFIN_MEDIA_DIR}"
    echo "  2) Navidrome Music Dir    : ${NAVIDROME_MUSIC_DIR}"
    echo "  3) Navidrome Playlists    : ${NAVIDROME_PLAYLISTS_DIR}"
    echo "  4) Rclone Cloud Data Dir  : ${CLOUD_DATA_DIR}"
    echo "  5) Timezone / PUID / PGID : ${TZ_VAL} / ${PUID}:${PGID}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) JELLYFIN_MEDIA_DIR="$(prompt_with_default "Jellyfin media directory" "$JELLYFIN_MEDIA_DIR")" ;;
      2) NAVIDROME_MUSIC_DIR="$(prompt_with_default "Navidrome music directory" "$NAVIDROME_MUSIC_DIR")" ;;
      3) NAVIDROME_PLAYLISTS_DIR="$(prompt_with_default "Navidrome playlists directory" "$NAVIDROME_PLAYLISTS_DIR")" ;;
      4) CLOUD_DATA_DIR="$(prompt_with_default "Shared cloud storage directory" "$CLOUD_DATA_DIR")" ;;
      5)
        TZ_VAL="$(prompt_with_default "Container timezone" "$TZ_VAL")"
        PUID="$(prompt_with_default "PUID" "$PUID")"
        PGID="$(prompt_with_default "PGID" "$PGID")"
        ;;
    esac
  done
}

menu_tailscale() {
  while true; do
    local ak_state="none"
    [[ -n "$TAILSCALE_AUTHKEY" ]] && ak_state="set"
    echo ""
    echo "=== 7) Tailscale VPN & Caddy HTTPS Serve ==="
    echo "  1) Status           : ${TAILSCALE_MODE} (enable / skip)"
    echo "  2) Login via QR     : ${TAILSCALE_USE_QR} (1 = show terminal QR with tailscale up --qr)"
    echo "  3) Auth Key         : ${ak_state}"
    echo "  4) Tailscale SSH    : ${TAILSCALE_SSH} (1 = enable --ssh)"
    echo "  5) Tailscale Serve  : ${TAILSCALE_SERVE_MODE} (link Caddy & active ports over Tailscale HTTPS)"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1)
        if [[ "$TAILSCALE_MODE" == "enable" ]]; then
          TAILSCALE_MODE="skip"
        else
          TAILSCALE_MODE="enable"
        fi
        ;;
      2)
        TAILSCALE_MODE="enable"
        if [[ "$TAILSCALE_USE_QR" -eq 1 ]]; then
          TAILSCALE_USE_QR=0
        else
          TAILSCALE_USE_QR=1
        fi
        ;;
      3)
        TAILSCALE_MODE="enable"
        read -r -s -p "Enter Tailscale auth key (empty to clear): " TAILSCALE_AUTHKEY
        echo >&2
        ;;
      4)
        TAILSCALE_MODE="enable"
        if [[ "$TAILSCALE_SSH" -eq 1 ]]; then
          TAILSCALE_SSH=0
        else
          TAILSCALE_SSH=1
        fi
        ;;
      5)
        if [[ "$TAILSCALE_SERVE_MODE" == "enable" ]]; then
          TAILSCALE_SERVE_MODE="skip"
        else
          TAILSCALE_SERVE_MODE="enable"
        fi
        ;;
    esac
  done
}

menu_credentials() {
  while true; do
    local ph="auto" rc="auto" jf="unset" nd="unset"
    [[ -n "$PIHOLE_PASSWORD" ]] && ph="custom set"
    [[ -n "$RCLONE_PASS" ]] && rc="custom set"
    [[ -n "$JELLYFIN_API_KEY" ]] && jf="set"
    [[ -n "$NAVIDROME_USER" && -n "$NAVIDROME_PASS" ]] && nd="set (${NAVIDROME_USER})"
    echo ""
    echo "=== 9) Credentials & API Keys ==="
    echo "  1) Pi-hole Web Password   : ${ph}"
    echo "  2) Rclone WebUI Login     : user=${RCLONE_USER}, pass=${rc}"
    echo "  3) Jellyfin API Key       : ${jf}"
    echo "  4) Navidrome Login        : ${nd}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) PIHOLE_PASSWORD="$(prompt_password_confirm "Pi-hole web password")" ;;
      2)
        RCLONE_USER="$(prompt_with_default "Rclone WebUI username" "$RCLONE_USER")"
        RCLONE_PASS="$(prompt_password_confirm "Rclone WebUI password")"
        ;;
      3)
        read -r -s -p "Enter Jellyfin API key: " JELLYFIN_API_KEY
        echo >&2
        ;;
      4)
        NAVIDROME_USER="$(prompt_with_default "Navidrome username" "${NAVIDROME_USER:-admin}")"
        read -r -s -p "Enter Navidrome password: " NAVIDROME_PASS
        echo >&2
        ;;
    esac
  done
}

run_archinstall_menu() {
  # Sensible interactive defaults if user hasn't explicitly set apps yet
  if [[ "$DOMAIN_EXPLICIT" -eq 0 && "$HOMELAB_DOMAIN" == "localhost" ]]; then
    HOMELAB_DOMAIN="home.arpa"
  fi
  if [[ "$APPS_SET_EXPLICIT" -eq 0 && -z "$APPS_LIST" ]]; then
    APPS_LIST="caddy,pihole,jellyfin,navidrome"
  fi
  [[ "$TAILSCALE_MODE" == "prompt" ]] && TAILSCALE_MODE="skip"
  [[ "$LAZYDOCKER_MODE" == "prompt" ]] && LAZYDOCKER_MODE="skip"

  while true; do
    local ts_summary="${TAILSCALE_MODE}"
    [[ "$TAILSCALE_MODE" == "enable" && "$TAILSCALE_USE_QR" -eq 1 ]] && ts_summary="enable (QR login)"
    local qr_summary="enabled"
    [[ "$QR_LOGIN_ENABLED" -eq 0 ]] && qr_summary="disabled"

    echo ""
    echo "=========================================================="
    echo "          my-home-server Setup (archinstall menu)         "
    echo "=========================================================="
    printf '  1) Dashboard            : %s\n' "$DASHBOARD"
    printf '  2) Services             : %s\n' "${APPS_LIST:-none}"
    printf '  3) Free Local DNS       : %s\n' "$HOMELAB_DOMAIN"
    printf '  4) Host IP & Subnet     : %s (%s)\n' "$HOST_IP" "$HOMELAB_SUBNET"
    printf '  5) Glance Widgets/Locs  : %s (%s) | News=%s | Reddit=%s\n' \
      "$GLANCE_WEATHER_LOCATION" "$GLANCE_WEATHER_UNITS" "$GLANCE_NEWS_FEEDS" "$GLANCE_SUBREDDITS"
    printf '  6) Media & Cloud Paths  : Media=%s | Music=%s | Cloud=%s\n' \
      "$JELLYFIN_MEDIA_DIR" "$NAVIDROME_MUSIC_DIR" "$CLOUD_DATA_DIR"
    printf '  7) Tailscale VPN        : %s\n' "$ts_summary"
    printf '  8) LazyDocker Host TUI  : %s\n' "$LAZYDOCKER_MODE"
    printf '  9) Credentials & Keys   : Rclone=%s | Pi-hole/Jellyfin/Navidrome\n' "$RCLONE_USER"
    printf ' 10) QR Code Logins/Links : %s\n' "$qr_summary"
    echo "----------------------------------------------------------"
    echo "  i / 0) Install & Start selected containers"
    echo "  d)     Dry-run (generate .env & configs only, no Docker up)"
    echo "  q)     Quit without changes"
    echo ""

    local action
    read -r -p "Choose number [1-10] or action [i/d/q]: " action
    case "${action,,}" in
      1) menu_dashboard ;;
      2) menu_services ;;
      3) menu_local_dns ;;
      4) menu_network ;;
      5) menu_glance_widgets ;;
      6) menu_paths ;;
      7) menu_tailscale ;;
      8)
        if [[ "$LAZYDOCKER_MODE" == "enable" ]]; then
          LAZYDOCKER_MODE="skip"
        else
          LAZYDOCKER_MODE="enable"
        fi
        ;;
      9) menu_credentials ;;
      10)
        if [[ "$QR_LOGIN_ENABLED" -eq 1 ]]; then
          QR_LOGIN_ENABLED=0
        else
          QR_LOGIN_ENABLED=1
        fi
        ;;
      i|install|0)
        # shellcheck disable=SC2034
        SKIP_UP=0
        return 0
        ;;
      d|dry|dry-run)
        # shellcheck disable=SC2034
        SKIP_UP=1
        return 0
        ;;
      q|quit|exit)
        echo "Cancelled."
        exit 0
        ;;
      *) echo "Unknown choice: $action" ;;
    esac
  done
}
