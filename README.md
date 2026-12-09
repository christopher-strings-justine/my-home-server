# my-home-server

## What This Repo Is

`my-home-server` is the **parent control center and dashboard** (powered by [Homepage](https://gethomepage.dev/)) for your self-hosted homelab stack.

When you run its installer, it:
- Configures a shared Docker bridge network (`homelab_net`, default IP range `172.28.0.0/24`) so all selected services live on one subnet.
- Clones and configures your selected child repositories (`Dionysus` for Jellyfin, `medusa` for Navidrome, and optionally `net-butler` for Caddy) using each child's `install-parent.sh` script.
- Optionally sets up integrated **Pi-hole** (DNS ad-blocker) and **Scrutiny** (physical S.M.A.R.T. drive telemetry).
- Automatically generates Homepage's configuration to show:
  - **Docker container health & live stats** (status, CPU, RAM, and RX/TX network traffic).
  - **Network health** (`siteMonitor` HTTP reachability and `ping` checks).
  - **Storage drive health** (`resources.disk` bars for `/` plus every child's mounted disk path bind-mounted read-only into `/mnt/drives/*`).
  - **Direct links to each child's native settings/admin panel** (`http://localhost:<PORT>/<settings>` by default, or `http://<service>.<domain>/<settings>` when `net-butler` is enabled).

Works on Linux from **`bash`, `zsh`, or `fish`** (`#!/usr/bin/env bash`).

---

## How to Install

### Prerequisites
- Linux with Docker Engine & Docker Compose v2+ (`docker compose`)
- `git` and `bash`

### Install & Start Everything

```sh
git clone https://github.com/christopher-strings-justine/my-home-server.git
cd my-home-server
./install.sh
```

To use optional Homepage widgets (Pi-hole stats, Jellyfin stream count, Navidrome stats), add your API keys/credentials to `.env` after setup (see `.env.example`) and run:

```sh
docker compose --env-file .env -f generated/compose.homelab.yml up -d
```

---

## What to Enter at Each Prompt

### 1. Shared Parent Prompts (`./install.sh`)

| Prompt | Default | What to Enter |
|---|---|---|
| `Host LAN/Tailscale IP` | `localhost` | Keep `localhost` for local access, or enter your server's LAN/Tailscale IP if accessing from other devices. |
| `Shared homelab_net IP subnet (CIDR)` | `172.28.0.0/24` | Press `Enter` to use `172.28.0.0/24` (or enter another unused Docker bridge CIDR). |
| `Homepage dashboard port` | `3000` | Press `Enter` for port `3000`, or choose another open port. |
| `Shared timezone` | System TZ (e.g. `UTC`) | Press `Enter` to keep detected timezone, or enter an IANA zone like `Asia/Kolkata`. |
| `Shared PUID` | Current UID (`1000`) | Press `Enter` so containers match your Linux user permissions. |
| `Shared PGID` | Current GID (`1000`) | Press `Enter` so containers match your Linux group permissions. |
| `Include Pi-hole (DNS ad-blocker)?` | `Y` | `Y` to install Pi-hole on `homelab_net`; `n` to skip. |
| `Include Dionysus (Jellyfin media server)?` | `Y` | `Y` to clone & install Jellyfin; `n` to skip. |
| `Include medusa (Navidrome music server)?` | `Y` | `Y` to clone & install Navidrome; `n` to skip. |
| `Include net-butler (Caddy reverse proxy with subdomains)?` | `N` | `N` to keep all dashboard links on `localhost:<port>`; `Y` if you want Caddy subdomain routing (`jellyfin.localhost`, `music.localhost`, etc.). |
| `Reverse-proxy base domain` *(only if `net-butler` = Y)* | `localhost` | Keep `localhost` for local `.localhost` subdomains, or enter your real domain (e.g. `homelab.example.com`). |
| `Include Scrutiny (optional physical S.M.A.R.T. drive telemetry)?` | `N` | `Y` to add hardware S.M.A.R.T. monitoring; `N` to rely on per-mount capacity bars only. |

### 2. Per-Child Prompts Asked During Install

After the shared prompts, each selected service asks only for its own mount paths and minimal options:

- **Pi-hole** *(if selected)*:
  - `Pi-hole config mount path` (`./services/pihole/etc-pihole`): Path to store Pi-hole settings/gravity DB.
  - `Pi-hole dnsmasq mount path` (`./services/pihole/etc-dnsmasq.d`): Path for custom dnsmasq rules.
  - `Pi-hole web admin port` (`8080`): Web UI port.
  - `DNS port 53 bind IP` (`0.0.0.0`): Use your LAN IP (e.g. `192.168.1.10`) if `systemd-resolved` already occupies `127.0.0.53:53`.
  - `Pi-hole web admin password`: Enter a strong admin password (hidden input) or press `Enter` to auto-generate one in container logs.
- **Dionysus (Jellyfin)** *(if selected)*:
  - `Media mount disk path` (`./media`): Path to your mounted Movies/TV drive (will also appear in Homepage storage health).
  - `Jellyfin host port` (`8096`): Web UI/streaming port.
- **medusa (Navidrome)** *(if selected)*:
  - `Music library directory or mount path` (`./music`): Path to your music drive (also shown in Homepage storage health).
  - `Playlists directory path` (`./playlists`): Path to `.m3u` / `.nsp` playlists.
  - `Navidrome host port` (`4533`): Web UI/streaming port.
- **net-butler (Caddy)** *(if selected)*:
  - `Caddy data directory` (`./caddy_data`): Path for TLS certificates & Caddy state.
  - `HTTP port` (`80`) & `HTTPS port` (`443`): Reverse proxy ports.
- **Scrutiny** *(if selected)*:
  - `Scrutiny config mount path` (`./config`), `Scrutiny InfluxDB mount path` (`./influxdb`), `Scrutiny web UI port` (`8086`).
- **Directory creation prompt** *(if any entered path does not exist)*:
  - `Directory '...' does not exist. Create it? [Y/n]`: Press `Y` to create it automatically, or `n` to abort and fix a typo.

---

## Verification

```sh
./tests/test_control_center.sh
```
