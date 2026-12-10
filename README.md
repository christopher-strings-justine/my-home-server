# my-home-server

## What This Repo Is

`my-home-server` is the **parent control center and custom dashboard** for your self-hosted homelab stack.

When you run `./install.sh`, it:
- Automatically checks/installs `git`, `docker`, and `docker compose` (on `apt`, `pacman`, `dnf`, or `zypper` Linux distros) and starts the Docker daemon if `/var/run/docker.sock` is not running yet.
- Configures a shared Docker bridge network (`homelab_net`, default IP range `172.28.0.0/24`) so all selected services share one subnet.
- Clones/updates your selected child repositories (`Dionysus` for Jellyfin, `medusa` for Navidrome, and optionally `net-butler` for Caddy) using each child's `install-parent.sh`.
- Optionally configures integrated **Pi-hole** and **Scrutiny** S.M.A.R.T. drive telemetry.
- Automatically builds and configures the custom `my-home-server` dashboard (`dashboard/`) to show:
  - **Docker container health & live stats** via `/var/run/docker.sock` (status, health, CPU %, RAM, RX/TX network traffic).
  - **Network health** (direct HTTP/TCP reachability and response latency in ms to each active service's `INTERNAL_URL`).
  - **Storage drive health** (live `os.statvfs` capacity, used/free, and percentage bars for `/` plus every child's mounted disk path bind-mounted read-only into `/mnt/drives/*`).
  - **Direct links to each child's native settings/admin panel** (adapted cleanly for `localhost`, `<HOST_IP>`, or `http://<service>.<domain>/<settings>` when `net-butler` is enabled).

Works on Linux from **`bash`, `zsh`, or `fish`** (`#!/usr/bin/env bash`).

---

## How to Install

```sh
git clone https://github.com/christopher-strings-justine/my-home-server.git
cd my-home-server
./install.sh
```

*(If `my-home-server` already exists in your folder, run `cd my-home-server && git pull && ./install.sh`.)*

---

## What to Enter at Each Prompt

Ports (`3000`, `8080`, `8096`, `4533`, `80`/`443`, `8086`), `PUID`/`PGID`, timezone, subnet (`172.28.0.0/24`), and internal config directories are auto-configured with sensible defaults (and still overridable via CLI flags). All yes/no prompts default to **Yes (`[Y/n]`)**.

### 1. Shared Parent Prompts (`./install.sh`)

| Prompt | Default | What to Enter |
|---|---|---|
| `Host LAN/WLAN IP for home Wi-Fi access [default: <auto-detected>]` | Auto-detected LAN IP | Press `Enter` to use your detected Wi-Fi/LAN IP (works on both `localhost` and from any device on home Wi-Fi using `http://<WLAN_IP>:3000`). |
| `Include Pi-hole (DNS ad-blocker)? [Y/n]` | `Y` | Press `Enter` (`Y`) to include Pi-hole, or `n` to skip. |
| `Include Dionysus (Jellyfin media server)? [Y/n]` | `Y` | Press `Enter` (`Y`) to include Jellyfin, or `n` to skip. |
| `Include medusa (Navidrome music server)? [Y/n]` | `Y` | Press `Enter` (`Y`) to include Navidrome, or `n` to skip. |
| `Include net-butler (Caddy reverse proxy with subdomains)? [Y/n]` | `Y` | Press `Enter` (`Y`) for Caddy subdomains, or `n` to keep everything on `localhost:<port>`. |
| `Reverse-proxy base domain [default: localhost]` *(if `net-butler` = Y)* | `localhost` | Press `Enter` for `.localhost` subdomains, or enter your domain. |
| `Include Scrutiny (optional physical S.M.A.R.T. drive telemetry)? [Y/n]` | `Y` | Press `Enter` (`Y`) to include S.M.A.R.T. monitoring, or `n` to skip. |

### 2. Minimal Per-Child Prompts

- **Pi-hole**: `Pi-hole web admin password [default: auto-generated]` — type a password or press `Enter` to auto-generate.
- **Dionysus (Jellyfin)**: `Media mount disk path [default: ./media]` — enter your movies/TV mount path (also monitored in dashboard storage health).
- **medusa (Navidrome)**: `Music library directory or mount path [default: ./music]` and `Playlists directory path [default: ./playlists]`.
- **net-butler & Scrutiny**: No extra prompts (uses default ports and auto-created config directories).
- **Missing custom mount directory**: `Directory '...' does not exist. Create it? [Y/n]` — press `Enter` (`Y`) to create it or `n` to abort and fix a typo.

---

## Verification

```sh
./tests/test_control_center.sh
```

---

## Advanced Configuration (`advanced.conf`)

On first run, `./install.sh` copies `advanced.conf.example` to `advanced.conf` (git-ignored). To customize ports (`3000`, `8080`, `8096`, `4533`, `80`/`443`), `HOMELAB_SUBNET`, `TZ`, `PUID`/`PGID`, or internal config directories:

```sh
nano advanced.conf
./install.sh
```

See [advanced.conf.example](./advanced.conf.example) for full documentation of every option. CLI flags always take precedence over `advanced.conf`.

---

## Stopping & Uninstalling

### Stop Containers (`./stop.sh`)

```sh
./stop.sh              # Interactive menu: Stop ALL or one specific app
./stop.sh --all        # Stop every container in the stack
./stop.sh jellyfin     # Stop only Jellyfin (or pihole, navidrome, caddy, scrutiny)
```

### Uninstall Apps (`./uninstall.sh`)

External media/music drives (such as `/mnt/mydrive` or `~/Music`) are **never deleted**.

```sh
./uninstall.sh         # Interactive menu: Remove one app or full uninstall
./uninstall.sh dionysus # Remove only Dionysus/Jellyfin and update the dashboard
./uninstall.sh --all   # Remove all containers, homelab_net, and generated configs
```
