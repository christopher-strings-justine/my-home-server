<div align="center">

# my-home-server

**Unified Docker Compose homelab control center with strict service selection, official dashboards, skippable Tailscale, host LazyDocker TUI, and Rclone cloud storage.**

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![CI](https://github.com/christopher-strings-justine/my-home-server/actions/workflows/ci.yml/badge.svg)](https://github.com/christopher-strings-justine/my-home-server/actions/workflows/ci.yml)

---

**[Overview](#overview)** &nbsp;|&nbsp;
**[Services](#included-profiles)** &nbsp;|&nbsp;
**[Quick Start](#quick-start)** &nbsp;|&nbsp;
**[Script Options & Inputs](#script-options--how-to-give-input)** &nbsp;|&nbsp;
**[Cloud Disks & Tailscale](#online-cloud-disks-rclone)** &nbsp;|&nbsp;
**[FAQ](#faq)** &nbsp;|&nbsp;
**[License](LICENSE)**

---

</div>

> **GitHub Tabs:** GitHub automatically displays the **README** tab from this file and the **MIT license** tab from [`LICENSE`](LICENSE) at the top of the repository.

---

## Overview

`my-home-server` consolidates all homelab services into a single profile-gated [`compose.yml`](compose.yml) managed by [`install.sh`](install.sh), [`stop.sh`](stop.sh), and [`uninstall.sh`](uninstall.sh).

### Strict Container Control
- `install.sh` writes your exact dashboard and service selection to `COMPOSE_PROFILES` in `.env`.
- Before starting containers, it runs `docker compose --profile '*' down --remove-orphans` on this stack so **no unselected homelab container** can stay running.
- It **never touches or stops unrelated Docker containers** already running on your host outside `my-home-server`.

---

## Included Profiles

### Dashboards (`--dashboard`)
Pick **one** dashboard (or `none`):

| Option | Image | Default Port | Notes |
| --- | --- | --- | --- |
| `glance` *(default)* | `glanceapp/glance:v0.8.4` | `3000` | Official 3-column layout: Calendar + **Hot News** (left), Hacker News/Lobsters + **Jellyfin Last Played & Most Viewed** + Reddit (center), Weather + Server Stats + **Navidrome Last Played Music** (right), plus `Homelab` monitor tab |
| `homarr` | `ghcr.io/homarr-labs/homarr:v1.14.0` | `7575` | Official Homarr dashboard (`HOMARR_ENCRYPTION_KEY` auto-generated) |
| `homer` | `b4bz/homer:v25.03.2` | `8085` | Lightweight static dashboard generated from selected services |
| `none` | — | — | Run services headless without any dashboard container |

### Services (`--apps`)
Select any comma-separated combination:

| Profile | Image | Default Port | Purpose |
| --- | --- | --- | --- |
| `caddy` | `caddy:2.9.1-alpine` | `80`, `443` | Reverse proxy (`home.<domain>`, `pihole.<domain>`, `jellyfin.<domain>`, `navidrome.<domain>`, `scrutiny.<domain>`, `cloud.<domain>`); admin bound to `127.0.0.1:2019` |
| `pihole` | `pihole/pihole:2025.03.0` | `53`, `8080` | Pi-hole v6 DNS ad-blocker (`FTLCONF_misc_etc_dnsmasq_d=true`) |
| `jellyfin` | `jellyfin/jellyfin:10.10.6` | `8096` | Jellyfin media server (mounts `./data/cloud` read-only at `/cloud`) |
| `navidrome` | `deluan/navidrome:0.55.2` | `4533` | Navidrome music server (mounts `./data/cloud` read-only at `/cloud`) |
| `scrutiny` | `ghcr.io/analogj/scrutiny:v0.8.1-omnibus` | `8086` | S.M.A.R.T. disk health telemetry with auto-detected `/dev/*` passthrough |
| `rclone` | `rclone/rclone:1.69.1` | `5572` | Rclone WebUI + sync/mount for Google Drive, Dropbox, Apple iCloud Drive, OneDrive, S3, etc. |

### Optional Host Tools (No Extra Containers)
- **Tailscale**: Host-side VPN setup (`tailscale up`, auto-detect tailnet IP, optional `tailscale serve`). Completely skippable.
- **LazyDocker**: Host-side terminal UI (`lazydocker`) installed to `~/.local/bin/lazydocker` for managing containers.

---

## Quick Start

### Interactive Mode (`archinstall` 1/4 + 3/4 Split-Pane TUI)
```bash
git clone https://github.com/christopher-strings-justine/my-home-server.git
cd my-home-server
./install.sh
```
Running `./install.sh` on an interactive terminal opens a native Python `curses` **split-screen TUI** (left 1/4 lists categories; right 3/4 shows live submenus, checkboxes, and reactive dependent URLs as you edit). Tailscale QR login, Rclone host-network OAuth (`127.0.0.1:53682` directly into your browser), Worldwide Weather search (`Continent/Country/State/City`), separate Clock (`12h`/`24h`) and Calendar (`monday`/`sunday`) toggles, live **Install & Start** progress, Phone Hub QR, and a **Summary & Logins** panel highlighting generated usernames, passwords, API keys, and key config settings all run inside the TUI. **Glance runs LAST** after backend containers start — automatically completing Jellyfin & Navidrome first-run admin setup, generating/capturing the Glance API key & credentials into `.env`, and starting Glance ready-to-use. Falls back to the numbered CLI menu when piped or run with `--no-tui`.

### Non-Interactive Mode (Flags)
```bash
./install.sh --non-interactive \
  --dashboard glance \
  --apps caddy,pihole,jellyfin,navidrome,rclone \
  --skip-tailscale \
  --skip-lazydocker
```

### Config-Only Dry Generation (Without Starting Docker)
```bash
./install.sh --non-interactive --skip-up --skip-tailscale --skip-lazydocker \
  --dashboard glance --apps jellyfin,rclone
```

---

## Script Options & How to Give Input

### 1. `./install.sh` — All CLI Options

| Flag | Expected Input / Type | Default | Description |
| --- | --- | --- | --- |
| `--non-interactive` | Flag *(no value)* | Interactive | Skip all prompts and use defaults + passed flags |
| `--no-tui` | Flag *(no value)* | Split `curses` TUI | Force plain numbered CLI menu instead of split-pane TUI |
| `--skip-up` | Flag *(no value)* | Starts stack | Generate `.env` and `generated/` configs without starting containers |
| `--dashboard` | `glance` \| `homarr` \| `homer` \| `none` | `glance` | Choose dashboard container (`none` disables dashboard) |
| `--apps` | Comma-separated list *(or `""`)* | Interactive | Any of `caddy,pihole,jellyfin,navidrome,scrutiny,rclone` |
| `--url-mode` | `direct` \| `custom-dns` | `direct` | `direct` uses reachable `IP:port`/Tailscale HTTPS (works out-of-the-box with browser & Symfonium); `custom-dns` uses `*.<domain>` |
| `--host-ip` | IPv4 address | Auto-detected | LAN or Tailscale IP used in dashboard links & Jellyfin URL |
| `--domain` | Domain string | `home.arpa` *(interactive)* / `localhost` *(CLI)* | Free local-only domain (any name, e.g. `home.arpa`, `mylab.lan`) resolved via Pi-hole wildcard DNS or `/etc/hosts` |
| `--subnet` | IPv4 CIDR | `172.28.0.0/24` | Docker bridge subnet for `homelab_net` |
| `--tz` | IANA timezone string | Host timezone | Container timezone (e.g. `Asia/Kolkata`, `UTC`) |
| `--puid` | Unsigned integer | Current `id -u` | User ID for Jellyfin & Navidrome |
| `--pgid` | Unsigned integer | Current `id -g` | Group ID for Jellyfin & Navidrome |
| `--tailscale` | Flag *(no value)* | Prompt | Enable interactive/automated host-side Tailscale setup |
| `--skip-tailscale` | Flag *(no value)* | Prompt | Skip Tailscale setup completely |
| `--tailscale-qr` | Flag *(no value)* | Prompt | Authenticate Tailscale with a terminal QR code (`tailscale up --qr`) |
| `--tailscale-ssh` | Flag *(no value)* | Prompt | Enable Tailscale SSH (`tailscale up --ssh`) |
| `--tailscale-authkey` | Tailscale auth key string | Empty | Implies `--tailscale`; passes `--auth-key` to `tailscale up` |
| `--tailscale-serve` | Flag *(no value)* | Prompt | Link Tailscale HTTPS (`tailscale serve`) to Caddy/dashboard + active ports |
| `--skip-tailscale-serve` | Flag *(no value)* | Prompt | Skip `tailscale serve` linking |
| `--write-hosts` | Flag *(no value)* | Prompt | Add local domain entries to `/etc/hosts` when Pi-hole is not enabled |
| `--skip-hosts` | Flag *(no value)* | Prompt | Do not modify `/etc/hosts` |
| `--qr` / `--skip-qr` | Flag *(no value)* | Enabled *(interactive)* | Show / hide terminal QR login & access codes after install |
| `--print-qr` | Flag *(no value)* | — | Immediately display QR login/access codes for your current `.env` and exit |
| `--lazydocker` | Flag *(no value)* | Prompt | Install host-side LazyDocker TUI binary |
| `--skip-lazydocker` | Flag *(no value)* | Prompt | Skip LazyDocker installation |
| `--jellyfin-media-dir` | Directory path | `./data/media` | Host media folder mounted to Jellyfin `/media:ro` |
| `--navidrome-music-dir` | Directory path | `./data/music` | Host music folder mounted to Navidrome `/music:ro` |
| `--navidrome-playlists-dir` | Directory path | `./data/playlists` | Host playlists folder mounted to Navidrome `/playlists:ro` |
| `--cloud-data-dir` | Directory path | `./data/cloud` | Shared folder for Rclone sync/mount (`/data` in Rclone, `/cloud:ro` in Jellyfin/Navidrome) |
| `--rclone-user` | Username string | `admin` | Rclone WebUI HTTP Basic Auth username |
| `--rclone-pass` | Password string | Auto-generated | Rclone WebUI password (saved in `.env`) |
| `--pihole-password` | Password string | Auto-generated | Pi-hole web UI password (saved in `.env`) |
| `--weather-location` | City/Region string | `New York, United States` | Glance Weather widget location |
| `--weather-units` | `metric` \| `imperial` | `metric` | Glance Weather temperature unit |
| `--hour-format` | `24h` \| `12h` | `24h` | Glance Weather & time format |
| `--first-day` | `monday` \| `sunday` | `monday` | Glance Calendar first day of week |
| `--news-feeds` | Preset or RSS URL | `world+tech` | Glance Hot News (`world+tech`, `tech`, `world`, or custom `https://...` feed) |
| `--community-feeds` | Preset or RSS URL | `selfh+dev` | Glance Community widget (`selfh+dev`, `dev`, or custom `https://...` feed; avoids Reddit `403` errors) |
| `--jellyfin-api-key` | Jellyfin API key | Empty | Enables Glance **Last Played & Most Viewed** Jellyfin video cards |
| `--navidrome-user` | Username string | Empty | Navidrome user for Glance **Last Played Music** widget |
| `--navidrome-pass` | Password string | Empty | Navidrome password for Glance **Last Played Music** widget |
| `-h`, `--help` | Flag *(no value)* | — | Show CLI help message and exit |

### 2. How to Give Interactive Inputs (`./install.sh`)

When running `./install.sh` without `--non-interactive`:
- **Main Menu (`archinstall` style):** Type `1`–`10` to inspect or change any category, `i` (or `0`) to **Install & Start**, `d` to **Dry-run** (generate `.env` & configs only), or `q` to quit.
- **Services Multi-Toggle (`2`):** Enter space-separated numbers (e.g. `1 2 6`), `a` for all, `n` for none, or `b` to go back.
- **QR Code Logins (`7` & `10`):** Choose **QR code (`tailscale up --qr`)** for phone-scan Tailscale login, render QR codes for Rclone OAuth URLs, and display QR access/login codes for all active services (`./install.sh --print-qr` prints them anytime later).
- **Hidden Passwords:** Password/API key prompts use silent input (`read -s`). Leave Pi-hole or Rclone passwords blank and press **Enter** to auto-generate strong random passwords saved to `.env`.

### 3. `./stop.sh` and `./uninstall.sh` Options

| Script | Flag / Argument | Behavior |
| --- | --- | --- |
| `./stop.sh` | `[SERVICE]` or `--all` | Stop all stack containers (default) or a single service (e.g. `./stop.sh jellyfin`) |
| `./stop.sh` | `--dry-run` | Print the `docker compose stop` command without running it |
| `./uninstall.sh` | `[SERVICE]` or `--all` | Remove all stack containers, `homelab_net`, `.env`, and `generated/` (or one service: `./uninstall.sh rclone`) |
| `./uninstall.sh` | `--remove-data` | Also delete internal app state in `./data/{pihole,scrutiny,jellyfin,navidrome,caddy,homarr,rclone}`. **External media, music, and cloud folders outside `./data` are never touched.** |
| `./uninstall.sh` | `--yes` | Skip confirmation prompts |
| `./uninstall.sh` | `--dry-run` | Print the `docker compose down` / `rm` command without executing |

---

## Online Cloud Disks (Rclone)

When `rclone` is enabled (`--apps ...,rclone`):
1. In the TUI (`Rclone Cloud Auth`), pick your provider (Google Drive, Dropbox, OneDrive, iCloud Drive, S3, etc.). OAuth runs on `--network host` and automatically launches your host browser (`http://127.0.0.1:53682`) so authentication succeeds locally without connection refused errors.
2. In CLI mode, `install.sh` starts `rclone` and offers interactive `docker run --rm -it --network host ... rclone config` + optional live FUSE mount into `./data/cloud` (`/cloud:ro` inside Jellyfin & Navidrome).
3. If `/dev/fuse` is available, `install.sh` also offers to mount your configured remote live into `./data/cloud` (`CLOUD_DATA_DIR`), which is automatically shared read-only at `/cloud` inside **Jellyfin** and **Navidrome**.
4. You can also manage transfers visually via the Rclone WebUI at `http://<host-ip>:5572` (credentials saved in `.env`) or add more remotes anytime with `docker exec -it rclone rclone config`.

---

## Tailscale Setup & Free Local-Only DNS

### Linking Tailscale + Caddy
When both `caddy` and Tailscale are enabled:
1. `install.sh` walks interactively through Tailscale login (browser URL or auth key, plus optional `--ssh`) and captures both your Tailscale IP (`100.x.y.z`) and MagicDNS hostname (`<node>.<tailnet>.ts.net`).
2. `tailscale serve` automatically links `https://<node>.<tailnet>.ts.net` -> Caddy (`127.0.0.1:80`) so your dashboard opens directly over Tailscale HTTPS, and also exposes each enabled app on its private tailnet HTTPS port (`https://<node>.<tailnet>.ts.net:<port>`).

### Free Local-Only DNS (No Paid Domain Required)
Pick any local name when prompted (e.g. `home.arpa`, `mylab.lan`, `server.internal` — `.home.arpa` is recommended because `.local` can conflict with mDNS/Avahi):
- **With Pi-hole enabled (recommended):** `scripts/generate-configs.sh` automatically writes `address=/.<domain>/<HOST_IP>` into `./data/pihole/etc-dnsmasq.d/02-homelab-dns.conf`. Set your router DNS (LAN) or Tailscale Split DNS (`<domain>` -> `<HOST_IP>`) so `http://home.<domain>`, `http://jellyfin.<domain>`, `http://cloud.<domain>`, etc. resolve everywhere at zero cost.
- **Without Pi-hole:** `install.sh` offers to write managed entries to `/etc/hosts` on this machine (automatically cleaned up by `./uninstall.sh --all`).

Pass `--skip-tailscale` (or answer `n` at the prompt) to skip Tailscale completely.

---

## FAQ

<details>
<summary><strong>1. How do I make sure no extra or unwanted Docker containers start?</strong></summary>

`install.sh` strictly validates `--dashboard` and `--apps` against an allowlist (`glance`, `homarr`, `homer`, `none` and `caddy`, `pihole`, `jellyfin`, `navidrome`, `scrutiny`, `rclone`), writes only those profiles to `COMPOSE_PROFILES` in `.env`, tears down any previously running stack containers via `docker compose --profile '*' down --remove-orphans`, and runs `docker compose up -d --remove-orphans`. Any containers you already run outside `my-home-server` are never modified or stopped.

</details>

<details>
<summary><strong>2. Can I install only a dashboard with zero extra services, or services with no dashboard?</strong></summary>

Yes:
- Dashboard only: `./install.sh --non-interactive --dashboard glance --apps "" --skip-tailscale --skip-lazydocker`
- Headless services only (no dashboard): `./install.sh --non-interactive --dashboard none --apps jellyfin,navidrome --skip-tailscale --skip-lazydocker`

</details>

<details>
<summary><strong>3. What happens if I re-run ./install.sh to add or remove an app?</strong></summary>

Your existing `PIHOLE_PASSWORD`, `RCLONE_PASS`, and `HOMARR_ENCRYPTION_KEY` in `.env` are automatically preserved unless you explicitly override them with `--pihole-password` or `--rclone-pass`. Unselected homelab containers are stopped and removed, while your `./data` directories and external media/cloud paths remain intact.

</details>

<details>
<summary><strong>4. Why are child service ports bound to 127.0.0.1 when Caddy is enabled?</strong></summary>

When `caddy` is in `--apps`, `install.sh` sets `SERVICE_BIND_IP=127.0.0.1` so Pi-hole, Jellyfin, Navidrome, Scrutiny, and Rclone are accessed cleanly through Caddy subdomains (`http://jellyfin.<domain>`, etc.) instead of bypassing the reverse proxy directly on the LAN. If `caddy` is not enabled, `SERVICE_BIND_IP=0.0.0.0` exposes selected services directly on your host/Tailscale IP.

</details>

<details>
<summary><strong>5. How does Scrutiny detect my drives without hardcoding /dev/sda?</strong></summary>

`scripts/generate-configs.sh` scans for existing `/dev/sd[a-z]` and `/dev/nvme[0-9]n[0-9]` block devices on your host and writes them to `generated/compose.scrutiny-devices.yml`, avoiding Compose failures on machines with different drive names.

</details>

<details>
<summary><strong>6. Where can I verify scripts and Compose configuration?</strong></summary>

```bash
find . -name '*.sh' -exec bash -n {} +
docker compose --env-file .env.example -f compose.yml --profile '*' config -q
bash tests/test_control_center.sh
```

</details>

---

## License

This project is open source under the **MIT License**. See the [`LICENSE`](LICENSE) file for the full text.
