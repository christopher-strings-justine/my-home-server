#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_BASE="$(mktemp -d /tmp/mhs-test.XXXXXX)"
trap 'rm -rf "$TMP_BASE"' EXIT

assert_file() {
  local f="$1"
  [[ -f "$f" ]] || { echo "FAIL: missing file $f" >&2; exit 1; }
}

assert_contains() {
  local f="$1"
  local pattern="$2"
  grep -Fq -- "$pattern" "$f" || { echo "FAIL: '$pattern' not found in $f" >&2; exit 1; }
}

assert_not_contains() {
  local f="$1"
  local pattern="$2"
  if grep -Fq -- "$pattern" "$f"; then
    echo "FAIL: unexpected '$pattern' found in $f" >&2
    exit 1
  fi
}

echo "[1/5] Checking required scripts and bash syntax..."
for s in \
  "$ROOT_DIR/install.sh" \
  "$ROOT_DIR/scripts/render-homepage.sh" \
  "$ROOT_DIR/services/pihole/install.sh" \
  "$ROOT_DIR/services/pihole/install-parent.sh" \
  "$ROOT_DIR/services/scrutiny/install-parent.sh"; do
  assert_file "$s"
  [[ -x "$s" ]] || { echo "FAIL: not executable: $s" >&2; exit 1; }
  bash -n "$s"
done

echo "[2/5] Testing parent install with Caddy (net-butler) + Pi-hole + Dionysus + medusa..."
# Stage local copies of child repos so we don't touch sibling git working trees
SRC_DIR="$TMP_BASE/sources"
mkdir -p "$SRC_DIR"
cp -a /home/strings/Projects/Dionysus "$SRC_DIR/Dionysus"
cp -a /home/strings/Projects/medusa "$SRC_DIR/medusa"
cp -a /home/strings/Projects/net-butler "$SRC_DIR/net-butler"

MEDIA_SPACED="$TMP_BASE/Media Drive"
MUSIC_SPACED="$TMP_BASE/Music Library"
mkdir -p "$MEDIA_SPACED" "$MUSIC_SPACED"

"$ROOT_DIR/install.sh" \
  --non-interactive \
  --skip-up \
  --children "pihole,dionysus,medusa,net-butler" \
  --children-source "$SRC_DIR" \
  --host-ip "192.168.1.50" \
  --domain "homelab.local" \
  --subnet "172.28.0.0/24" \
  --tz "UTC" \
  --puid "1000" \
  --pgid "1000" \
  --dionysus-media-dir "$MEDIA_SPACED/" \
  --medusa-music-dir "$MUSIC_SPACED/" \
  --medusa-playlists-dir "$TMP_BASE/playlists/"

assert_file "$ROOT_DIR/generated/compose.homelab.yml"
assert_file "$ROOT_DIR/generated/Caddyfile"
assert_file "$ROOT_DIR/homepage/config/docker.yaml"
assert_file "$ROOT_DIR/homepage/config/settings.yaml"
assert_file "$ROOT_DIR/homepage/config/widgets.yaml"
assert_file "$ROOT_DIR/homepage/config/services.yaml"

docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config -q
RESOLVED_COMPOSE="$(docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config)"

printf '%s\n' "$RESOLVED_COMPOSE" | grep -Fq -- "172.28.0.0/24" || { echo "FAIL: subnet 172.28.0.0/24 missing from resolved compose" >&2; exit 1; }
assert_contains "$ROOT_DIR/generated/compose.mounts.yml" "/mnt/drives/dionysus_0:ro"
assert_contains "$ROOT_DIR/generated/compose.mounts.yml" "/mnt/drives/medusa_0:ro"

assert_contains "$ROOT_DIR/homepage/config/docker.yaml" "/var/run/docker.sock"
assert_contains "$ROOT_DIR/homepage/config/settings.yaml" "showStats: true"
assert_contains "$ROOT_DIR/homepage/config/widgets.yaml" "/mnt/drives/dionysus_0"
assert_contains "$ROOT_DIR/homepage/config/widgets.yaml" "/mnt/drives/medusa_0"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "server: my-docker"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "siteMonitor:"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "ping:"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://jellyfin.homelab.local/web/#/dashboard"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://music.homelab.local/app/#/settings"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://pihole.homelab.local/admin"
assert_contains "$ROOT_DIR/generated/Caddyfile" "jellyfin.homelab.local"
assert_contains "$ROOT_DIR/generated/Caddyfile" "reverse_proxy jellyfin:8096"

echo "[3/5] Testing parent install WITHOUT net-butler (WLAN IP + localhost allowed hosts)..."
"$ROOT_DIR/install.sh" \
  --non-interactive \
  --skip-up \
  --children "pihole,dionysus,medusa" \
  --children-source "$SRC_DIR" \
  --host-ip "192.168.1.50" \
  --domain "homelab.local" \
  --subnet "172.28.0.0/24" \
  --tz "UTC" \
  --puid "1000" \
  --pgid "1000" \
  --dionysus-media-dir "$MEDIA_SPACED" \
  --medusa-music-dir "$MUSIC_SPACED" \
  --medusa-playlists-dir "$TMP_BASE/playlists"

docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config -q
assert_contains "$ROOT_DIR/.env" "HOMEPAGE_BIND_IP=\"0.0.0.0\""
assert_contains "$ROOT_DIR/.env" "localhost:3000,127.0.0.1:3000,192.168.1.50:3000"
assert_contains "$ROOT_DIR/homepage/config/settings.yaml" "base: http://192.168.1.50:3000"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://192.168.1.50:8096/web/#/dashboard"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://192.168.1.50:4533/app/#/settings"
assert_contains "$ROOT_DIR/homepage/config/services.yaml" "http://192.168.1.50:8080/admin"

echo "[4/5] Testing secret & emoji hygiene + idempotency..."
assert_not_contains "$ROOT_DIR/homepage/config/services.yaml" "Jr.135850"
assert_not_contains "$ROOT_DIR/homepage/config/services.yaml" "😎"
svc_count="$(grep -c "container: jellyfin" "$ROOT_DIR/homepage/config/services.yaml")"
[[ "$svc_count" -eq 1 ]] || { echo "FAIL: duplicate jellyfin entry ($svc_count)" >&2; exit 1; }

echo "[5/5] Testing standalone Pi-hole compose validation & password confirmation..."
"$ROOT_DIR/services/pihole/install.sh" --non-interactive --skip-up --etc-dir "$TMP_BASE/pihole-etc" --dnsmasq-dir "$TMP_BASE/pihole-dnsmasq" --port 8080 --tz UTC
docker compose --env-file "$ROOT_DIR/services/pihole/.env" -f "$ROOT_DIR/services/pihole/docker-compose.yml" config -q
assert_contains "$ROOT_DIR/install.sh" "docker network create --driver bridge --subnet"

pw_result="$(
  bash -c '
    source "'"$ROOT_DIR"'/lib/common.sh"
    prompt_password_confirm "Test password"
  ' <<'EOF'
firstpass
wrongpass
secret123
secret123
EOF
)"
[[ "$pw_result" == "secret123" ]] || { echo "FAIL: password confirm mismatch (got '$pw_result')" >&2; exit 1; }

echo "ALL CONTROL CENTER TESTS PASSED"
