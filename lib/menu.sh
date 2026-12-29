#!/usr/bin/env bash
# Interactive menu controller: dispatches to 1/4-3/4 curses split TUI (lib/tui.py)
# on interactive TTYs, or falls back to the plain numbered CLI menu (--no-tui / non-TTY).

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
  echo "  1) glance  (3-column Home: Hot News, Jellyfin Videos, Navidrome Music, Self-Hosted) [default]"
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
    local -a keys=("caddy" "jellyfin" "navidrome" "scrutiny" "rclone")
    local -a descs=(
      "Caddy Reverse Proxy (subdomains + Tailscale HTTPS)"
      "Jellyfin Media Server (defaults to OS Videos folder)"
      "Navidrome Music Server (defaults to OS Music folder, Symfonium)"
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
      a|all) APPS_LIST="caddy,jellyfin,navidrome,scrutiny,rclone" ;;
      n|none) APPS_LIST="" ;;
      *)
        for tok in $input; do
          if [[ "$tok" =~ ^[1-5]$ ]]; then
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
    echo "=== 3) URL Mode & Free Local-Only DNS ==="
    echo "  URL Mode: ${URL_MODE} (direct = IP:port/Tailscale, custom-dns = *.${HOMELAB_DOMAIN})"
    echo "  1) URL Mode: direct        (IP:port / Tailscale HTTPS)"
    echo "  2) URL Mode: custom-dns    (uses *.${HOMELAB_DOMAIN} via Caddy + /etc/hosts)"
    echo "  3) Domain Preset: home.arpa (activates custom-dns)"
    echo "  4) Domain Preset: mylab.lan (activates custom-dns)"
    echo "  5) Custom any-name domain  (current: ${HOMELAB_DOMAIN}; activates custom-dns)"
    echo "  6) /etc/hosts entries      : ${hosts_mode}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) URL_MODE="direct" ;;
      2)
        [[ "$HOMELAB_DOMAIN" == "localhost" ]] && HOMELAB_DOMAIN="home.arpa"
        URL_MODE="custom-dns"
        service_is_selected "caddy" || toggle_service "caddy"
        [[ "$WRITE_HOSTS_MODE" == "prompt" ]] && WRITE_HOSTS_MODE="enable"
        ;;
      3)
        HOMELAB_DOMAIN="home.arpa"; DOMAIN_EXPLICIT=1; URL_MODE="custom-dns"
        service_is_selected "caddy" || toggle_service "caddy"
        [[ "$WRITE_HOSTS_MODE" == "prompt" ]] && WRITE_HOSTS_MODE="enable"
        ;;
      4)
        HOMELAB_DOMAIN="mylab.lan"; DOMAIN_EXPLICIT=1; URL_MODE="custom-dns"
        service_is_selected "caddy" || toggle_service "caddy"
        [[ "$WRITE_HOSTS_MODE" == "prompt" ]] && WRITE_HOSTS_MODE="enable"
        ;;
      5)
        HOMELAB_DOMAIN="$(prompt_with_default "Enter custom local domain" "$HOMELAB_DOMAIN")"
        DOMAIN_EXPLICIT=1
        if [[ "$HOMELAB_DOMAIN" != "localhost" ]]; then
          URL_MODE="custom-dns"
          service_is_selected "caddy" || toggle_service "caddy"
          [[ "$WRITE_HOSTS_MODE" == "prompt" ]] && WRITE_HOSTS_MODE="enable"
        fi
        ;;
      6)
        if prompt_yes_no "Write *.${HOMELAB_DOMAIN} entries to /etc/hosts?" "Y"; then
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
    echo "  4) Service Ports     : Caddy=${CADDY_HTTP_PORT}/${CADDY_HTTPS_PORT}, Jellyfin=${JELLYFIN_PORT}, Navidrome=${NAVIDROME_PORT}, Rclone=${RCLONE_PORT}, Scrutiny=${SCRUTINY_PORT}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) HOST_IP="$(prompt_with_default "Host LAN or Tailscale IP" "$HOST_IP")"; LAN_IP="$HOST_IP" ;;
      2) HOMELAB_SUBNET="$(prompt_with_default "homelab_net CIDR subnet" "$HOMELAB_SUBNET")" ;;
      3)
        GLANCE_PORT="$(prompt_with_default "Glance port" "$GLANCE_PORT")"
        HOMARR_PORT="$(prompt_with_default "Homarr port" "$HOMARR_PORT")"
        HOMER_PORT="$(prompt_with_default "Homer port" "$HOMER_PORT")"
        ;;
      4)
        CADDY_HTTP_PORT="$(prompt_with_default "Caddy HTTP port" "$CADDY_HTTP_PORT")"
        CADDY_HTTPS_PORT="$(prompt_with_default "Caddy HTTPS port" "$CADDY_HTTPS_PORT")"
        JELLYFIN_PORT="$(prompt_with_default "Jellyfin port" "$JELLYFIN_PORT")"
        NAVIDROME_PORT="$(prompt_with_default "Navidrome port" "$NAVIDROME_PORT")"
        RCLONE_PORT="$(prompt_with_default "Rclone WebUI port" "$RCLONE_PORT")"
        SCRUTINY_PORT="$(prompt_with_default "Scrutiny port" "$SCRUTINY_PORT")"
        ;;
    esac
  done
}

cli_worldwide_location_search() {
  local q=""
  q="$(prompt_with_default "Search worldwide (Continent/Country/State/City or city name)" "")"
  if command -v python3 >/dev/null 2>&1; then
    python3 -c '
import sys
sys.path.insert(0, sys.argv[1])
import tui
for i, r in enumerate(tui.search_locations_worldwide(sys.argv[2])[:15], 1):
    print(f"  {i}) {r[\"label\"]}")
' "${ROOT_DIR}/lib" "$q" || true
  fi
  local custom=""
  custom="$(prompt_with_default "Enter Continent/Country/State/City (or City, Country)" "$GLANCE_WEATHER_LOCATION")"
  if [[ "$custom" == */* ]]; then
    GLANCE_WEATHER_LABEL="$custom"
    local city="${custom##*/}"
    local rest="${custom#*/}"
    local country="${rest%%/*}"
    GLANCE_WEATHER_LOCATION="${city}, ${country}"
  else
    GLANCE_WEATHER_LABEL="$custom"
    GLANCE_WEATHER_LOCATION="$custom"
  fi
}

menu_glance_widgets() {
  while true; do
    local jf_state="unset" nd_state="unset"
    [[ -n "$JELLYFIN_API_KEY" ]] && jf_state="configured"
    [[ -n "$NAVIDROME_USER" && -n "$NAVIDROME_PASS" ]] && nd_state="configured (${NAVIDROME_USER})"
    echo ""
    echo "=== 5) Glance Widgets & Locations ==="
    echo "  1) Weather Location   : ${GLANCE_WEATHER_LABEL:-$GLANCE_WEATHER_LOCATION}"
    echo "  2) Weather Units      : ${GLANCE_WEATHER_UNITS} (metric / imperial)"
    echo "  3) Clock Time Format  : ${GLANCE_HOUR_FORMAT} (24h / 12h)"
    echo "  4) Calendar Start Day : ${GLANCE_FIRST_DAY} (monday / sunday)"
    echo "  5) Hot News Feeds     : ${GLANCE_NEWS_FEEDS} (world+tech / tech / world / custom RSS URL)"
    echo "  6) Community Feeds    : ${GLANCE_COMMUNITY_FEEDS} (selfh+dev / dev / custom RSS URL)"
    echo "  7) Jellyfin Videos    : ${jf_state} (Last Played -> Most Viewed)"
    echo "  8) Navidrome Music    : ${nd_state} (Last Played Music in Market slot)"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1) cli_worldwide_location_search ;;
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
        ;;
      4)
        if [[ "$GLANCE_FIRST_DAY" == "monday" ]]; then
          GLANCE_FIRST_DAY="sunday"
        else
          GLANCE_FIRST_DAY="monday"
        fi
        ;;
      5)
        echo "  Presets: world+tech (BBC/NYT/Ars), tech (Ars/Verge/HN), world (BBC/Guardian/NYT), or paste https://... RSS URL"
        GLANCE_NEWS_FEEDS="$(prompt_with_default "Hot News preset or custom RSS URL" "$GLANCE_NEWS_FEEDS")"
        ;;
      6)
        echo "  Presets: selfh+dev (selfh.st/DEV/GitHub Blog), dev (DEV/GitHub/StackOverflow), or paste https://... RSS URL"
        GLANCE_COMMUNITY_FEEDS="$(prompt_with_default "Community Feeds preset or custom RSS URL" "$GLANCE_COMMUNITY_FEEDS")"
        ;;
      7)
        read -r -s -p "Enter Jellyfin API key (empty to skip): " JELLYFIN_API_KEY
        echo >&2
        ;;
      8)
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
        if [[ "$TAILSCALE_MODE" == "enable" ]]; then TAILSCALE_MODE="skip"; else TAILSCALE_MODE="enable"; fi
        ;;
      2)
        TAILSCALE_MODE="enable"
        if [[ "$TAILSCALE_USE_QR" -eq 1 ]]; then TAILSCALE_USE_QR=0; else TAILSCALE_USE_QR=1; fi
        ;;
      3)
        TAILSCALE_MODE="enable"
        read -r -s -p "Enter Tailscale auth key (empty to clear): " TAILSCALE_AUTHKEY
        echo >&2
        ;;
      4)
        TAILSCALE_MODE="enable"
        if [[ "$TAILSCALE_SSH" -eq 1 ]]; then TAILSCALE_SSH=0; else TAILSCALE_SSH=1; fi
        ;;
      5)
        if [[ "$TAILSCALE_SERVE_MODE" == "enable" ]]; then TAILSCALE_SERVE_MODE="skip"; else TAILSCALE_SERVE_MODE="enable"; fi
        ;;
    esac
  done
}

menu_credentials() {
  while true; do
    local rc="auto" jf="unset" nd="unset"
    [[ -n "$RCLONE_PASS" ]] && rc="custom set"
    [[ -n "$JELLYFIN_API_KEY" ]] && jf="set"
    [[ -n "$NAVIDROME_USER" && -n "$NAVIDROME_PASS" ]] && nd="set (${NAVIDROME_USER})"
    echo ""
    echo "=== 9) Credentials & API Keys ==="
    echo "  1) Rclone WebUI Login     : user=${RCLONE_USER}, pass=${rc}"
    echo "  2) Jellyfin API Key       : ${jf}"
    echo "  3) Navidrome Login        : ${nd}"
    echo "  b) Back"
    local choice
    read -r -p "Select option: " choice
    case "${choice,,}" in
      b|"") return 0 ;;
      1)
        RCLONE_USER="$(prompt_with_default "Rclone WebUI username" "$RCLONE_USER")"
        RCLONE_PASS="$(prompt_password_confirm "Rclone WebUI password")"
        ;;
      2)
        read -r -s -p "Enter Jellyfin API key: " JELLYFIN_API_KEY
        echo >&2
        ;;
      3)
        NAVIDROME_USER="$(prompt_with_default "Navidrome username" "${NAVIDROME_USER:-admin}")"
        read -r -s -p "Enter Navidrome password: " NAVIDROME_PASS
        echo >&2
        ;;
    esac
  done
}

export_state_to_json() {
  local out_file="$1"
  MHS_DASHBOARD="$DASHBOARD" \
  MHS_APPS_LIST="$APPS_LIST" \
  MHS_HOST_IP="$HOST_IP" \
  MHS_LAN_IP="$LAN_IP" \
  MHS_TAILSCALE_IP="$TAILSCALE_IP" \
  MHS_TAILSCALE_DNS="$TAILSCALE_DNS" \
  MHS_URL_MODE="$URL_MODE" \
  MHS_HOMELAB_DOMAIN="$HOMELAB_DOMAIN" \
  MHS_DOMAIN_EXPLICIT="$DOMAIN_EXPLICIT" \
  MHS_HOMELAB_SUBNET="$HOMELAB_SUBNET" \
  MHS_TZ_VAL="$TZ_VAL" \
  MHS_PUID="$PUID" \
  MHS_PGID="$PGID" \
  MHS_TAILSCALE_MODE="$TAILSCALE_MODE" \
  MHS_TAILSCALE_SERVE_MODE="$TAILSCALE_SERVE_MODE" \
  MHS_TAILSCALE_SERVE_ENABLED="$TAILSCALE_SERVE_ENABLED" \
  MHS_TAILSCALE_AUTHKEY="$TAILSCALE_AUTHKEY" \
  MHS_TAILSCALE_USE_QR="$TAILSCALE_USE_QR" \
  MHS_TAILSCALE_SSH="$TAILSCALE_SSH" \
  MHS_LAZYDOCKER_MODE="$LAZYDOCKER_MODE" \
  MHS_WRITE_HOSTS_MODE="$WRITE_HOSTS_MODE" \
  MHS_QR_LOGIN_ENABLED="$QR_LOGIN_ENABLED" \
  MHS_GLANCE_PORT="$GLANCE_PORT" \
  MHS_GLANCE_WEATHER_LOCATION="$GLANCE_WEATHER_LOCATION" \
  MHS_GLANCE_WEATHER_LABEL="$GLANCE_WEATHER_LABEL" \
  MHS_GLANCE_WEATHER_UNITS="$GLANCE_WEATHER_UNITS" \
  MHS_GLANCE_HOUR_FORMAT="$GLANCE_HOUR_FORMAT" \
  MHS_GLANCE_FIRST_DAY="$GLANCE_FIRST_DAY" \
  MHS_GLANCE_NEWS_FEEDS="$GLANCE_NEWS_FEEDS" \
  MHS_GLANCE_COMMUNITY_FEEDS="$GLANCE_COMMUNITY_FEEDS" \
  MHS_JELLYFIN_API_KEY="$JELLYFIN_API_KEY" \
  MHS_JELLYFIN_USER="$JELLYFIN_USER" \
  MHS_JELLYFIN_PASS="$JELLYFIN_PASS" \
  MHS_NAVIDROME_USER="$NAVIDROME_USER" \
  MHS_NAVIDROME_PASS="$NAVIDROME_PASS" \
  MHS_HOMARR_PORT="$HOMARR_PORT" \
  MHS_HOMER_PORT="$HOMER_PORT" \
  MHS_JELLYFIN_PORT="$JELLYFIN_PORT" \
  MHS_JELLYFIN_MEDIA_DIR="$JELLYFIN_MEDIA_DIR" \
  MHS_NAVIDROME_PORT="$NAVIDROME_PORT" \
  MHS_NAVIDROME_MUSIC_DIR="$NAVIDROME_MUSIC_DIR" \
  MHS_NAVIDROME_PLAYLISTS_DIR="$NAVIDROME_PLAYLISTS_DIR" \
  MHS_SCRUTINY_PORT="$SCRUTINY_PORT" \
  MHS_RCLONE_PORT="$RCLONE_PORT" \
  MHS_RCLONE_USER="$RCLONE_USER" \
  MHS_RCLONE_PASS="$RCLONE_PASS" \
  MHS_CLOUD_DATA_DIR="$CLOUD_DATA_DIR" \
  MHS_CADDY_HTTP_PORT="$CADDY_HTTP_PORT" \
  MHS_CADDY_HTTPS_PORT="$CADDY_HTTPS_PORT" \
  python3 -c '
import json, os, sys
prefix = "MHS_"
data = {k[len(prefix):]: v for k, v in os.environ.items() if k.startswith(prefix)}
with open(sys.argv[1], "w", encoding="utf-8") as f:
    json.dump(data, f, indent=2)
' "$out_file"
}

load_state_from_json() {
  local in_file="$1"
  local parsed=""
  parsed="$(python3 -c '
import json, shlex, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
for k, v in data.items():
    if k.startswith("_") and k != "_ACTION":
        continue
    print(f"{k}={shlex.quote(str(v))}")
' "$in_file")"
  eval "$parsed"
}

run_curses_split_tui() {
  local state_file=""
  state_file="$(mktemp)"
  export_state_to_json "$state_file"

  if ! python3 "${ROOT_DIR}/lib/tui.py" --state-file "$state_file" --install-script "${ROOT_DIR}/install.sh"; then
    rm -f "$state_file"
    echo "TUI exited."
    exit 1
  fi

  # shellcheck disable=SC2034
  local _ACTION="quit"
  load_state_from_json "$state_file"
  rm -f "$state_file"

  case "${_ACTION:-quit}" in
    done)
      if command -v print_important_summary >/dev/null 2>&1 && [[ -f "${ROOT_DIR}/.env" ]]; then
        print_important_summary "${ROOT_DIR}/.env"
      fi
      exit 0
      ;;
    install)
      # shellcheck disable=SC2034
      SKIP_UP=0
      return 0
      ;;
    dry)
      # shellcheck disable=SC2034
      SKIP_UP=1
      return 0
      ;;
    *)
      echo "Cancelled."
      exit 0
      ;;
  esac
}

run_archinstall_menu() {
  if [[ "$DOMAIN_EXPLICIT" -eq 0 && "$HOMELAB_DOMAIN" == "localhost" ]]; then
    HOMELAB_DOMAIN="home.arpa"
  fi
  if [[ "$APPS_SET_EXPLICIT" -eq 0 && -z "$APPS_LIST" ]]; then
    APPS_LIST="caddy,jellyfin,navidrome"
  fi
  [[ "$TAILSCALE_MODE" == "prompt" ]] && TAILSCALE_MODE="skip"
  [[ "$LAZYDOCKER_MODE" == "prompt" ]] && LAZYDOCKER_MODE="skip"

  if [[ "${TUI_USE_CURSES:-0}" -eq 1 ]]; then
    run_curses_split_tui
    return 0
  fi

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
    printf '  3) URLs & Free DNS      : %s (%s)\n' "$URL_MODE" "$HOMELAB_DOMAIN"
    printf '  4) Host IP & Subnet     : %s (%s)\n' "$HOST_IP" "$HOMELAB_SUBNET"
    printf '  5) Glance Widgets/Locs  : %s (%s) | Clock=%s | Cal=%s\n' \
      "${GLANCE_WEATHER_LABEL:-$GLANCE_WEATHER_LOCATION}" "$GLANCE_WEATHER_UNITS" "$GLANCE_HOUR_FORMAT" "$GLANCE_FIRST_DAY"
    printf '  6) Media & Cloud Paths  : Media=%s | Music=%s | Cloud=%s\n' \
      "$JELLYFIN_MEDIA_DIR" "$NAVIDROME_MUSIC_DIR" "$CLOUD_DATA_DIR"
    printf '  7) Tailscale VPN        : %s\n' "$ts_summary"
    printf '  8) LazyDocker Host TUI  : %s\n' "$LAZYDOCKER_MODE"
    printf '  9) Credentials & Keys   : Rclone=%s | Jellyfin/Navidrome\n' "$RCLONE_USER"
    printf ' 10) Phone Hub QR Codes   : %s\n' "$qr_summary"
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
