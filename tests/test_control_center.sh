#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
export HOME="${WORK_DIR}/fake_home"
mkdir -p "$HOME"

cp -a "${REPO_ROOT}/compose.yml" "${REPO_ROOT}/install.sh" "${REPO_ROOT}/stop.sh" "${REPO_ROOT}/uninstall.sh" "${REPO_ROOT}/.env.example" "$WORK_DIR/"
cp -a "${REPO_ROOT}/lib" "${REPO_ROOT}/scripts" "$WORK_DIR/"

assert_contains() {
  local file="$1"
  local pattern="$2"
  grep -Fq -- "$pattern" "$file" || {
    echo "ASSERTION FAILED: '$pattern' not found in $file" >&2
    exit 1
  }
}

assert_not_contains() {
  local file="$1"
  local pattern="$2"
  if grep -Fq -- "$pattern" "$file"; then
    echo "ASSERTION FAILED: unexpected '$pattern' found in $file" >&2
    exit 1
  fi
}

echo "1) Testing OS default Videos/Music paths + direct URL_MODE + Community RSS..."
(
  cd "$WORK_DIR"
  HOME="${WORK_DIR}/fake_home" ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard glance --apps caddy,jellyfin,navidrome,rclone \
    --host-ip 10.0.0.10 --domain myhome.arpa
)
assert_contains "${WORK_DIR}/.env" 'COMPOSE_PROFILES="glance,caddy,jellyfin,navidrome,rclone"'
assert_contains "${WORK_DIR}/.env" 'URL_MODE="direct"'
assert_contains "${WORK_DIR}/.env" 'SERVICE_BIND_IP="0.0.0.0"'
assert_contains "${WORK_DIR}/.env" "JELLYFIN_MEDIA_DIR=\"${WORK_DIR}/fake_home/Videos\""
assert_contains "${WORK_DIR}/.env" "NAVIDROME_MUSIC_DIR=\"${WORK_DIR}/fake_home/Music\""
assert_contains "${WORK_DIR}/.env" "CLOUD_DATA_DIR=\"${WORK_DIR}/fake_home/cloud\""
assert_contains "${WORK_DIR}/.env" 'JELLYFIN_PUBLISHED_URL="http://10.0.0.10:8096"'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'url: http://10.0.0.10:8096'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'url: http://10.0.0.10:4533'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'title: Community & Self-Hosted'
assert_not_contains "${WORK_DIR}/generated/glance/glance.yml" 'type: reddit'
assert_not_contains "${WORK_DIR}/generated/glance/glance.yml" 'service: pihole-v6'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'title: Hot News'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'type: clock'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'type: calendar'
[[ ! -d "${WORK_DIR}/generated/homer" ]] || { echo "ASSERTION FAILED: unused generated/homer created for glance" >&2; exit 1; }

echo "2) Testing custom-dns URL_MODE + /etc/hosts snippet..."
(
  cd "$WORK_DIR"
  HOME="${WORK_DIR}/fake_home" ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard glance --apps caddy,jellyfin,rclone --url-mode custom-dns \
    --host-ip 10.0.0.10 --domain myhome.arpa
)
assert_contains "${WORK_DIR}/.env" 'URL_MODE="custom-dns"'
assert_contains "${WORK_DIR}/.env" 'SERVICE_BIND_IP="127.0.0.1"'
assert_contains "${WORK_DIR}/.env" 'JELLYFIN_PUBLISHED_URL="http://jellyfin.myhome.arpa"'
assert_contains "${WORK_DIR}/generated/Caddyfile" 'admin 127.0.0.1:2019'
assert_contains "${WORK_DIR}/generated/Caddyfile" 'reverse_proxy glance:8080'
assert_contains "${WORK_DIR}/generated/Caddyfile" 'reverse_proxy rclone:5572'
assert_not_contains "${WORK_DIR}/generated/Caddyfile" 'pihole'
assert_contains "${WORK_DIR}/generated/hosts.snippet" '10.0.0.10 home.myhome.arpa jellyfin.myhome.arpa cloud.myhome.arpa'

saved_rclone_pass="$(grep '^RCLONE_PASS=' "${WORK_DIR}/.env" || true)"
[[ -n "$saved_rclone_pass" ]] || { echo "ASSERTION FAILED: RCLONE_PASS missing" >&2; exit 1; }

echo "3) Testing Glance widget options & live Jellyfin/Navidrome templates..."
(
  cd "$WORK_DIR"
  ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard glance --apps caddy,jellyfin,navidrome \
    --host-ip 10.0.0.10 --domain myhome.arpa \
    --weather-location "Bengaluru, India" --weather-units imperial --hour-format 12h --first-day sunday \
    --news-feeds tech --community-feeds dev \
    --jellyfin-api-key "jf_test_key" \
    --navidrome-user "musicuser" --navidrome-pass "musicpass"
)
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'DatePlayed'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'PlayCount'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'title: Time, Day & Quote'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" '3:04 PM'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'dummyjson.com/quotes/random'
assert_not_contains "${WORK_DIR}/generated/glance/glance.yml" 'Last Played Music (Navidrome)'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" "\${JELLYFIN_API_KEY}"
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'units: imperial'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'hour-format: 12h'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'first-day-of-week: sunday'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'Stack Overflow'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'The Verge'

echo "4) Testing --print-qr outputs only Hub QR + Symfonium URL, --no-tui dry-run, and tui.py self-test..."
(
  cd "$WORK_DIR"
  python3 -m py_compile "${WORK_DIR}/lib/tui.py"
  cat <<'EOF' > "${WORK_DIR}/tui_state.json"
{
  "DASHBOARD": "glance",
  "APPS_LIST": "caddy,navidrome",
  "URL_MODE": "direct",
  "HOMELAB_DOMAIN": "home.arpa",
  "WRITE_HOSTS_MODE": "prompt",
  "HOST_IP": "10.0.0.10",
  "LAN_IP": "10.0.0.10",
  "TAILSCALE_IP": "",
  "TAILSCALE_DNS": "",
  "HOMELAB_SUBNET": "172.28.0.0/24",
  "GLANCE_PORT": "3000",
  "CADDY_HTTP_PORT": "80",
  "CADDY_HTTPS_PORT": "443",
  "JELLYFIN_PORT": "8096",
  "NAVIDROME_PORT": "4533",
  "RCLONE_PORT": "5572",
  "SCRUTINY_PORT": "8086",
  "GLANCE_WEATHER_LOCATION": "Bengaluru, India",
  "GLANCE_WEATHER_LABEL": "Asia/India/Karnataka/Bengaluru",
  "GLANCE_WEATHER_UNITS": "metric",
  "GLANCE_HOUR_FORMAT": "24h",
  "GLANCE_FIRST_DAY": "monday",
  "GLANCE_NEWS_FEEDS": "world+tech",
  "GLANCE_COMMUNITY_FEEDS": "selfh+dev",
  "JELLYFIN_API_KEY": "",
  "NAVIDROME_USER": "",
  "NAVIDROME_PASS": "",
  "JELLYFIN_MEDIA_DIR": "./data/media",
  "NAVIDROME_MUSIC_DIR": "./data/music",
  "NAVIDROME_PLAYLISTS_DIR": "./data/playlists",
  "CLOUD_DATA_DIR": "./data/cloud",
  "TZ_VAL": "UTC",
  "PUID": "1000",
  "PGID": "1000",
  "TAILSCALE_MODE": "skip",
  "TAILSCALE_USE_QR": "0",
  "TAILSCALE_SSH": "0",
  "TAILSCALE_AUTHKEY": "",
  "TAILSCALE_SERVE_MODE": "prompt",
  "LAZYDOCKER_MODE": "skip",
  "RCLONE_USER": "admin",
  "RCLONE_PASS": "",
  "QR_LOGIN_ENABLED": "1"
}
EOF
  python3 "${WORK_DIR}/lib/tui.py" --state-file "${WORK_DIR}/tui_state.json" --self-test
  HOME="${WORK_DIR}/fake_home" bash -c 'printf "8\nd\n" | ./install.sh --no-tui >/dev/null'
  ./install.sh --print-qr > "${WORK_DIR}/qr.txt"
  assert_contains "${WORK_DIR}/qr.txt" 'Glance Dashboard'
  assert_contains "${WORK_DIR}/qr.txt" 'Symfonium / Navidrome'
  assert_not_contains "${WORK_DIR}/qr.txt" '--- Navidrome Music Login ---'
  assert_not_contains "${WORK_DIR}/qr.txt" '--- Jellyfin Login'
  bash -c 'source "$1/lib/common.sh" && print_important_summary "$1/.env"' _ "${WORK_DIR}" > "${WORK_DIR}/summary.txt"
  assert_contains "${WORK_DIR}/summary.txt" 'Important Credentials & Config Glimpse'
  assert_contains "${WORK_DIR}/summary.txt" 'Media Paths'
  assert_contains "${WORK_DIR}/summary.txt" 'Navidrome'
)

echo "5) Testing Caddy + Tailscale DNS linking & stray Caddyfile dir cleanup..."
(
  cd "$WORK_DIR"
  rm -rf "${WORK_DIR}/generated/Caddyfile"
  mkdir -p "${WORK_DIR}/generated/Caddyfile"
  sed -i 's/^TAILSCALE_DNS=.*/TAILSCALE_DNS="homelab.tailnet-abc.ts.net"/' .env
  ./scripts/generate-configs.sh "${WORK_DIR}/.env"
)
[[ -f "${WORK_DIR}/generated/Caddyfile" ]] || { echo "ASSERTION FAILED: generated/Caddyfile should be a regular file" >&2; exit 1; }
assert_contains "${WORK_DIR}/generated/Caddyfile" 'http://homelab.tailnet-abc.ts.net, :80 {'

echo "6) Testing secret preservation on re-run..."
(
  cd "$WORK_DIR"
  ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard homarr --apps rclone --host-ip 10.0.0.10
)
assert_contains "${WORK_DIR}/.env" "$saved_rclone_pass"
assert_contains "${WORK_DIR}/.env" 'JELLYFIN_API_KEY="jf_test_key"'
assert_contains "${WORK_DIR}/.env" 'COMPOSE_PROFILES="homarr,rclone"'

echo "7) Testing empty-apps edge case (dashboard=glance, apps='')..."
(
  cd "$WORK_DIR"
  ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard glance --apps "" --host-ip 10.0.0.10
)
assert_contains "${WORK_DIR}/.env" 'COMPOSE_PROFILES="glance"'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'title: Hot News'
assert_contains "${WORK_DIR}/generated/glance/glance.yml" 'title: Time, Day & Quote'
assert_not_contains "${WORK_DIR}/generated/glance/glance.yml" 'service: pihole-v6'

echo "8) Testing strict single-service selection (dashboard=none, apps=navidrome)..."
(
  cd "$WORK_DIR"
  ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
    --dashboard none --apps navidrome --host-ip 10.0.0.10
)
assert_contains "${WORK_DIR}/.env" 'COMPOSE_PROFILES="navidrome"'
assert_contains "${WORK_DIR}/.env" 'USE_CADDY="0"'
assert_contains "${WORK_DIR}/.env" 'SERVICE_BIND_IP="0.0.0.0"'

echo "9) Testing unknown/removed service rejection (including pihole)..."
if (cd "$WORK_DIR" && ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker --apps invalid_svc >/dev/null 2>&1); then
  echo "ASSERTION FAILED: unknown service should fail" >&2
  exit 1
fi
if (cd "$WORK_DIR" && ./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker --apps pihole >/dev/null 2>&1); then
  echo "ASSERTION FAILED: removed pihole service should be rejected" >&2
  exit 1
fi

echo "10) Testing stop.sh and uninstall.sh dry-run..."
(cd "$WORK_DIR" && ./stop.sh --dry-run --all >/dev/null)
(cd "$WORK_DIR" && ./uninstall.sh --dry-run --all >/dev/null)

echo "All control-center tests passed."
