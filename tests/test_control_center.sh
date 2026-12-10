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

echo "[1/6] Checking required scripts, bash syntax, and Python compilation..."
for s in \
  "$ROOT_DIR/install.sh" \
  "$ROOT_DIR/stop.sh" \
  "$ROOT_DIR/uninstall.sh" \
  "$ROOT_DIR/scripts/render-dashboard.sh" \
  "$ROOT_DIR/services/pihole/install.sh" \
  "$ROOT_DIR/services/pihole/install-parent.sh" \
  "$ROOT_DIR/services/scrutiny/install-parent.sh"; do
  assert_file "$s"
  [[ -x "$s" ]] || { echo "FAIL: not executable: $s" >&2; exit 1; }
  bash -n "$s"
done
python3 -m py_compile "$ROOT_DIR/dashboard/server.py"

echo "[2/6] Running dashboard backend unit & integration tests..."
python3 -m unittest discover -s "$ROOT_DIR/tests" -p "test_*.py" -v

echo "[3/6] Testing parent install with Caddy (net-butler) + Pi-hole + Dionysus + medusa..."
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
  --children "pihole,dionysus,medusa,net-butler,scrutiny" \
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
assert_file "$ROOT_DIR/generated/compose.mounts.yml"
assert_file "$ROOT_DIR/dashboard/config/services.json"

docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config -q
RESOLVED_COMPOSE="$(docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config)"

printf '%s\n' "$RESOLVED_COMPOSE" | grep -Fq -- "172.28.0.0/24" || { echo "FAIL: subnet 172.28.0.0/24 missing from resolved compose" >&2; exit 1; }
assert_contains "$ROOT_DIR/generated/compose.mounts.yml" "/mnt/drives/dionysus_0:ro"
assert_contains "$ROOT_DIR/generated/compose.mounts.yml" "/mnt/drives/medusa_0:ro"
assert_contains "$ROOT_DIR/dashboard/docker-compose.yml" "/var/run/docker.sock:/var/run/docker.sock"

assert_contains "$ROOT_DIR/dashboard/config/services.json" "/mnt/drives/dionysus_0"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "/mnt/drives/medusa_0"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://jellyfin.homelab.local/web/#/dashboard"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://music.homelab.local/app/#/settings"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://pihole.homelab.local/admin"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://smart.homelab.local/"
assert_contains "$ROOT_DIR/generated/Caddyfile" "reverse_proxy dashboard:3000"
assert_contains "$ROOT_DIR/generated/Caddyfile" "jellyfin.homelab.local"
assert_contains "$ROOT_DIR/generated/Caddyfile" "reverse_proxy jellyfin:8096"

echo "[4/6] Testing parent install WITHOUT net-butler (WLAN IP + localhost access)..."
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
assert_contains "$ROOT_DIR/.env" "DASHBOARD_BIND_IP=\"0.0.0.0\""
assert_contains "$ROOT_DIR/.env" "DASHBOARD_PORT=\"3000\""
assert_contains "$ROOT_DIR/dashboard/config/services.json" "\"use_caddy\": false"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://192.168.1.50:8096/web/#/dashboard"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://192.168.1.50:4533/app/#/settings"
assert_contains "$ROOT_DIR/dashboard/config/services.json" "http://192.168.1.50:8080/admin"

# Verify stop.sh & uninstall.sh dry-run modes (individual + complete)
"$ROOT_DIR/stop.sh" --dry-run --all | grep -Fq "stop"
"$ROOT_DIR/stop.sh" --dry-run dionysus | grep -Fq "stop jellyfin"
"$ROOT_DIR/uninstall.sh" --dry-run --yes --all | grep -Fq "down --remove-orphans"
"$ROOT_DIR/uninstall.sh" --dry-run --yes dionysus | grep -Fq "rm -sf jellyfin"

echo "[5/6] Testing homepage removal, secret & emoji hygiene, and idempotency..."
[[ ! -d "$ROOT_DIR/homepage" ]] || { echo "FAIL: obsolete homepage/ directory still exists" >&2; exit 1; }
[[ ! -f "$ROOT_DIR/scripts/render-homepage.sh" ]] || { echo "FAIL: obsolete render-homepage.sh still exists" >&2; exit 1; }
assert_not_contains "$ROOT_DIR/dashboard/config/services.json" "Jr.135850"
assert_not_contains "$ROOT_DIR/dashboard/static/index.html" "Powered by"
assert_not_contains "$ROOT_DIR/dashboard/static/app.js" "Powered by"
assert_not_contains "$ROOT_DIR/dashboard/config/services.json" "😎"

if grep -rn -i "homepage" \
  --exclude-dir=.git --exclude-dir=children --exclude-dir=generated \
  --exclude=test_control_center.sh \
  "$ROOT_DIR" >/dev/null; then
  echo "FAIL: leftover 'homepage' references found:" >&2
  grep -rn -i "homepage" \
    --exclude-dir=.git --exclude-dir=children --exclude-dir=generated \
    --exclude=test_control_center.sh \
    "$ROOT_DIR" >&2
  exit 1
fi

svc_count="$(grep -c '"container_name": "jellyfin"' "$ROOT_DIR/dashboard/config/services.json")"
[[ "$svc_count" -eq 1 ]] || { echo "FAIL: duplicate jellyfin entry ($svc_count)" >&2; exit 1; }

# Verify 0-children render produces valid compose.homelab.yml without dangling '- path:'
"$ROOT_DIR/install.sh" --non-interactive --skip-up
docker compose --env-file "$ROOT_DIR/.env" -f "$ROOT_DIR/generated/compose.homelab.yml" config -q
path_count="$(grep -Ec '^[[:space:]]*-[[:space:]]*path:[[:space:]]*$' "$ROOT_DIR/generated/compose.homelab.yml")"
if [[ "$path_count" -ne 1 ]]; then
  echo "FAIL: expected exactly 1 '- path:' in 0-children compose.homelab.yml (got $path_count)" >&2
  exit 1
fi

echo "[6/6] Testing standalone Pi-hole compose validation & password confirmation..."
"$ROOT_DIR/services/pihole/install.sh" --non-interactive --skip-up --etc-dir "$TMP_BASE/pihole-etc" --dnsmasq-dir "$TMP_BASE/pihole-dnsmasq" --port 8080 --tz UTC
docker compose --env-file "$ROOT_DIR/services/pihole/.env" -f "$ROOT_DIR/services/pihole/docker-compose.yml" config -q
assert_contains "$ROOT_DIR/install.sh" "docker network create --driver bridge --subnet"
assert_contains "$ROOT_DIR/install.sh" "--remove-orphans"
assert_contains "$ROOT_DIR/services/pihole/docker-compose.yml" "PIHOLE_DNS_PORT"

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
