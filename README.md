# my-home-server

Control center and dashboard (powered by Homepage) for your self-hosted homelab stack. Orchestrates child repositories (`Dionysus`, `medusa`, `net-butler`) alongside integrated `Pi-hole` and optional `Scrutiny` S.M.A.R.T. telemetry on a shared `homelab_net` IP subnet.

## Features

- **Unified Control Center (`install.sh`)**: Prompts once for shared host settings (`HOST_IP`, `HOMELAB_SUBNET`, `TZ`, `PUID`/`PGID`), lets you choose which child services to install, clones them into `children/`, and delegates minimal per-child setup to each child's `install-parent.sh`.
- **Container & Network Health**: Automatically configures Homepage `docker.yaml` + `showStats: true` (status, CPU, RAM, RX/TX network activity) alongside `siteMonitor` HTTP probes and `ping` checks.
- **Storage Drive Health**: Bind-mounts each selected child's storage paths read-only into Homepage (`/mnt/drives/*`) and populates `widgets.yaml` `resources.disk`, with optional `Scrutiny` physical S.M.A.R.T. telemetry.
- **Settings Panel Redirects**: Links each dashboard card directly to its native admin panel (via `net-butler` Caddy subdomains when enabled, or `http://<HOST_IP>:<PORT>/<settings>` fallback).
- **Portable Linux Execution**: Uses `#!/usr/bin/env bash` and runs cleanly from `fish`, `zsh`, or `bash`.

## Quick Start

```sh
git clone https://github.com/christopher-strings-justine/my-home-server.git
cd my-home-server
./install.sh
```

## Verification

Run the automated test suite (validates YAML generation, Caddy/host-port URL modes, spaced mount paths, idempotency, and `docker compose config -q`):

```sh
./tests/test_control_center.sh
```
