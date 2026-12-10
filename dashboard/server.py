#!/usr/bin/env python3
"""my-home-server custom dashboard backend.

Stdlib-only HTTP server that:
- Serves the static dark responsive Material-icon frontend
- Queries /var/run/docker.sock over a Unix domain socket for container stats
- Probes each active service's INTERNAL_URL for reachability and latency (ms)
- Reports live filesystem usage via os.statvfs for / and /mnt/drives/*
"""

from __future__ import annotations

import concurrent.futures
import datetime as dt
import http.client
import json
import mimetypes
import os
import socket
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from typing import Any

APP_DIR = Path(__file__).resolve().parent
DEFAULT_STATIC_DIR = APP_DIR / "static"
DEFAULT_CONFIG_PATH = Path(os.environ.get("DASHBOARD_CONFIG", str(APP_DIR / "config" / "services.json")))
DEFAULT_DOCKER_SOCKET = os.environ.get("DOCKER_SOCKET", "/var/run/docker.sock")
DEFAULT_DRIVES_ROOT = os.environ.get("DASHBOARD_DRIVES_ROOT", "/mnt/drives")


class UnixHTTPConnection(http.client.HTTPConnection):
    """HTTPConnection over a Unix domain socket."""

    def __init__(self, socket_path: str, timeout: float = 5.0) -> None:
        super().__init__("localhost", timeout=timeout)
        self.socket_path = socket_path

    def connect(self) -> None:
        sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        sock.settimeout(self.timeout)
        sock.connect(self.socket_path)
        self.sock = sock


class DockerClient:
    """Minimal Docker Engine API client over Unix domain socket."""

    def __init__(self, socket_path: str = DEFAULT_DOCKER_SOCKET, timeout: float = 4.0) -> None:
        self.socket_path = socket_path
        self.timeout = timeout

    def _get_raw(self, path: str) -> tuple[int, bytes]:
        conn = UnixHTTPConnection(self.socket_path, timeout=self.timeout)
        try:
            conn.request("GET", path, headers={"Host": "localhost"})
            resp = conn.getresponse()
            return resp.status, resp.read()
        finally:
            conn.close()

    def _post_empty(self, path: str) -> tuple[int, str]:
        conn = UnixHTTPConnection(self.socket_path, timeout=max(self.timeout, 15.0))
        try:
            conn.request("POST", path, headers={"Host": "localhost", "Content-Length": "0"})
            resp = conn.getresponse()
            raw = resp.read().decode("utf-8", errors="replace").strip()
            return resp.status, raw
        finally:
            conn.close()

    def control_container(self, container_name: str, action: str) -> tuple[bool, str]:
        if action not in ("start", "stop", "restart"):
            return False, f"Unsupported action: {action}"
        quoted = urllib.parse.quote(container_name, safe="")
        try:
            status, body = self._post_empty(f"/containers/{quoted}/{action}")
            if status in (200, 204, 304):
                return True, body or f"{action} ok"
            return False, body or f"Docker returned HTTP {status}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def _get_json(self, path: str) -> tuple[int, Any]:
        status, raw = self._get_raw(path)
        if not raw:
            return status, {}
        return status, json.loads(raw.decode("utf-8"))

    def ping(self) -> tuple[bool, str | None]:
        if not os.path.exists(self.socket_path):
            return False, f"Docker socket not found: {self.socket_path}"
        try:
            status, raw = self._get_raw("/_ping")
            if status == 200:
                return True, None
            body = raw.decode("utf-8", errors="replace").strip()
            return False, f"Docker ping returned HTTP {status}: {body}"
        except Exception as exc:  # noqa: BLE001
            return False, str(exc)

    def get_container_telemetry(self, container_name: str) -> dict[str, Any]:
        """Return state, health, CPU %, memory usage, and RX/TX bytes for a container."""
        quoted = urllib.parse.quote(container_name, safe="")
        try:
            status, inspect_data = self._get_json(f"/containers/{quoted}/json")
        except Exception as exc:  # noqa: BLE001
            return {
                "found": False,
                "state": "error",
                "health": "unknown",
                "status_text": str(exc),
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": 0,
            }

        if status == 404:
            return {
                "found": False,
                "state": "not_found",
                "health": "unknown",
                "status_text": "Container not created",
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": 0,
            }

        if status >= 400:
            return {
                "found": False,
                "state": "error",
                "health": "unknown",
                "status_text": inspect_data.get("message", f"HTTP {status}"),
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": 0,
            }

        state_obj = inspect_data.get("State") or {}
        state = state_obj.get("Status") or ("running" if state_obj.get("Running") else "exited")
        health_obj = state_obj.get("Health") or {}
        health = health_obj.get("Status") or ("healthy" if state == "running" else "none")
        restart_count = int(inspect_data.get("RestartCount") or 0)

        if state != "running":
            return {
                "found": True,
                "state": state,
                "health": health,
                "status_text": state,
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": restart_count,
            }

        try:
            stats_status, stats_data = self._get_json(f"/containers/{quoted}/stats?stream=false")
            if stats_status == 200 and isinstance(stats_data, dict):
                parsed = parse_container_stats(stats_data)
            else:
                parsed = {
                    "cpu_percent": 0.0,
                    "mem_used_bytes": 0,
                    "mem_limit_bytes": 0,
                    "mem_percent": 0.0,
                    "rx_bytes": 0,
                    "tx_bytes": 0,
                }
        except Exception:  # noqa: BLE001
            parsed = {
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
            }

        return {
            "found": True,
            "state": state,
            "health": health,
            "status_text": f"{state} ({health})" if health not in ("none", "unknown") else state,
            "restart_count": restart_count,
            **parsed,
        }


def parse_container_stats(stats: dict[str, Any]) -> dict[str, Any]:
    """Compute CPU %, memory usage, and network RX/TX bytes from Docker stats JSON."""
    cpu_stats = stats.get("cpu_stats") or {}
    precpu_stats = stats.get("precpu_stats") or {}

    total_usage = (cpu_stats.get("cpu_usage") or {}).get("total_usage") or 0
    pre_total_usage = (precpu_stats.get("cpu_usage") or {}).get("total_usage") or 0
    system_usage = cpu_stats.get("system_cpu_usage") or 0
    pre_system_usage = precpu_stats.get("system_cpu_usage") or 0

    cpu_delta = total_usage - pre_total_usage
    system_delta = system_usage - pre_system_usage
    percpu = (cpu_stats.get("cpu_usage") or {}).get("percpu_usage") or []
    online_cpus = cpu_stats.get("online_cpus") or len(percpu) or 1

    cpu_percent = 0.0
    if system_delta > 0 and cpu_delta >= 0:
        cpu_percent = round(min(100.0, (cpu_delta / system_delta) * 100.0), 1)

    mem_stats = stats.get("memory_stats") or {}
    usage = int(mem_stats.get("usage") or 0)
    mem_detail = mem_stats.get("stats") or {}
    cache = int(mem_detail.get("inactive_file", mem_detail.get("cache", 0)) or 0)
    mem_used = max(0, usage - cache)
    mem_limit = int(mem_stats.get("limit") or 0)
    mem_percent = round((mem_used / mem_limit) * 100.0, 2) if mem_limit > 0 else 0.0

    networks = stats.get("networks") or {}
    rx_bytes = sum(int((iface or {}).get("rx_bytes") or 0) for iface in networks.values())
    tx_bytes = sum(int((iface or {}).get("tx_bytes") or 0) for iface in networks.values())

    return {
        "cpu_percent": cpu_percent,
        "mem_used_bytes": mem_used,
        "mem_limit_bytes": mem_limit,
        "mem_percent": mem_percent,
        "rx_bytes": rx_bytes,
        "tx_bytes": tx_bytes,
    }


_DIRECT_OPENER = urllib.request.build_opener(urllib.request.ProxyHandler({}))


def probe_service(url: str, timeout: float = 2.5) -> dict[str, Any]:
    """Check HTTP or TCP reachability and measure response latency in ms."""
    if not url:
        return {
            "url": "",
            "probe_type": "none",
            "reachable": False,
            "status_code": None,
            "latency_ms": None,
            "error": "No INTERNAL_URL configured",
        }

    parsed = urllib.parse.urlparse(url)
    scheme = (parsed.scheme or "").lower()
    start = time.monotonic()

    if scheme in ("http", "https"):
        req = urllib.request.Request(url, method="GET", headers={"User-Agent": "my-home-server-dashboard/1.0"})
        try:
            with _DIRECT_OPENER.open(req, timeout=timeout) as resp:
                code = int(getattr(resp, "status", 200))
                latency = round((time.monotonic() - start) * 1000.0, 1)
                return {
                    "url": url,
                    "probe_type": "http",
                    "reachable": code < 500,
                    "status_code": code,
                    "latency_ms": latency,
                    "error": None if code < 500 else f"HTTP {code}",
                }
        except urllib.error.HTTPError as exc:
            latency = round((time.monotonic() - start) * 1000.0, 1)
            code = int(exc.code)
            exc.close()
            reachable = code < 500
            return {
                "url": url,
                "probe_type": "http",
                "reachable": reachable,
                "status_code": code,
                "latency_ms": latency,
                "error": None if reachable else f"HTTP {code}",
            }
        except Exception as exc:  # noqa: BLE001
            return {
                "url": url,
                "probe_type": "http",
                "reachable": False,
                "status_code": None,
                "latency_ms": None,
                "error": str(exc),
            }

    tcp_parsed = parsed if "://" in url else urllib.parse.urlparse(f"tcp://{url}")
    host = tcp_parsed.hostname or url
    port = tcp_parsed.port or 80
    try:
        with socket.create_connection((host, port), timeout=timeout):
            latency = round((time.monotonic() - start) * 1000.0, 1)
            return {
                "url": url,
                "probe_type": "tcp",
                "reachable": True,
                "status_code": None,
                "latency_ms": latency,
                "error": None,
            }
    except Exception as exc:  # noqa: BLE001
        return {
            "url": url,
            "probe_type": "tcp",
            "reachable": False,
            "status_code": None,
            "latency_ms": None,
            "error": str(exc),
        }


def get_disk_usage(
    configured_disks: list[dict[str, Any]] | None = None,
    drives_root: str = DEFAULT_DRIVES_ROOT,
) -> list[dict[str, Any]]:
    """Collect live filesystem usage via os.statvfs for / and /mnt/drives/*."""
    entries: list[dict[str, Any]] = []
    seen_paths: set[str] = set()

    for item in configured_disks or []:
        path = item.get("path")
        if not path or path in seen_paths:
            continue
        seen_paths.add(path)
        entries.append(dict(item))

    if "/" not in seen_paths:
        seen_paths.add("/")
        entries.insert(0, {"id": "root", "label": "System Root (/)", "path": "/"})

    drives_dir = Path(drives_root)
    if drives_dir.is_dir():
        for child in sorted(drives_dir.iterdir()):
            if child.is_dir():
                cpath = str(child)
                if cpath not in seen_paths:
                    seen_paths.add(cpath)
                    entries.append({
                        "id": child.name,
                        "label": child.name,
                        "path": cpath,
                    })

    results: list[dict[str, Any]] = []
    for entry in entries:
        path = entry["path"]
        if not os.path.exists(path):
            results.append({
                "id": entry.get("id", path),
                "label": entry.get("label", path),
                "path": path,
                "source_path": entry.get("source_path"),
                "available": False,
                "total_bytes": 0,
                "used_bytes": 0,
                "free_bytes": 0,
                "used_percent": 0.0,
                "error": "Mount path not found",
            })
            continue

        try:
            st = os.statvfs(path)
            frsize = st.f_frsize or st.f_bsize
            total_bytes = int(st.f_blocks * frsize)
            free_bytes = int(st.f_bavail * frsize)
            used_bytes = int(max(0, (st.f_blocks - st.f_bfree) * frsize))
            denom = used_bytes + free_bytes
            used_percent = round((used_bytes / denom) * 100.0, 1) if denom > 0 else 0.0
            results.append({
                "id": entry.get("id", path),
                "label": entry.get("label", path),
                "path": path,
                "source_path": entry.get("source_path"),
                "available": True,
                "total_bytes": total_bytes,
                "used_bytes": used_bytes,
                "free_bytes": free_bytes,
                "used_percent": used_percent,
                "error": None,
            })
        except OSError as exc:
            results.append({
                "id": entry.get("id", path),
                "label": entry.get("label", path),
                "path": path,
                "source_path": entry.get("source_path"),
                "available": False,
                "total_bytes": 0,
                "used_bytes": 0,
                "free_bytes": 0,
                "used_percent": 0.0,
                "error": str(exc),
            })

    return results


def get_system_metrics() -> dict[str, Any]:
    """Read host load average, memory, and uptime."""
    load_1m = load_5m = load_15m = 0.0
    try:
        load_1m, load_5m, load_15m = [round(x, 2) for x in os.getloadavg()]
    except OSError:
        pass

    mem_total = 0
    mem_available = 0
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as fh:
            for line in fh:
                if line.startswith("MemTotal:"):
                    mem_total = int(line.split()[1]) * 1024
                elif line.startswith("MemAvailable:"):
                    mem_available = int(line.split()[1]) * 1024
    except OSError:
        pass

    mem_used = max(0, mem_total - mem_available) if mem_total > 0 else 0
    mem_percent = round((mem_used / mem_total) * 100.0, 1) if mem_total > 0 else 0.0

    uptime_seconds = 0
    try:
        with open("/proc/uptime", "r", encoding="utf-8") as fh:
            uptime_seconds = int(float(fh.read().split()[0]))
    except (OSError, ValueError, IndexError):
        pass

    return {
        "load_1m": load_1m,
        "load_5m": load_5m,
        "load_15m": load_15m,
        "cpu_count": os.cpu_count() or 1,
        "mem_total_bytes": mem_total,
        "mem_used_bytes": mem_used,
        "mem_percent": mem_percent,
        "uptime_seconds": uptime_seconds,
    }


def load_config(config_path: Path = DEFAULT_CONFIG_PATH) -> dict[str, Any]:
    """Load dashboard config JSON with safe defaults."""
    if not config_path.exists():
        return {
            "title": "my-home-server",
            "host_ip": "127.0.0.1",
            "domain": "localhost",
            "use_caddy": False,
            "dashboard_port": 3000,
            "disks": [{"id": "root", "label": "System Root (/)", "path": "/"}],
            "services": [],
        }
    with config_path.open("r", encoding="utf-8") as fh:
        data = json.load(fh)
    return data if isinstance(data, dict) else {}


def build_status_payload(
    config_path: Path = DEFAULT_CONFIG_PATH,
    docker_socket: str = DEFAULT_DOCKER_SOCKET,
    drives_root: str = DEFAULT_DRIVES_ROOT,
    docker_client: DockerClient | None = None,
) -> dict[str, Any]:
    """Assemble full /api/status response payload."""
    cfg = load_config(config_path)
    services_cfg = cfg.get("services") or []
    client = docker_client or DockerClient(docker_socket)

    docker_ok, docker_err = client.ping()

    def _inspect_service(svc: dict[str, Any]) -> dict[str, Any]:
        cname = svc.get("container_name") or ""
        if docker_ok and cname:
            docker_info = client.get_container_telemetry(cname)
        elif not cname:
            docker_info = {
                "found": False,
                "state": "unknown",
                "health": "unknown",
                "status_text": "No container configured",
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": 0,
            }
        else:
            docker_info = {
                "found": False,
                "state": "unavailable",
                "health": "unknown",
                "status_text": docker_err or "Docker socket unavailable",
                "cpu_percent": 0.0,
                "mem_used_bytes": 0,
                "mem_limit_bytes": 0,
                "mem_percent": 0.0,
                "rx_bytes": 0,
                "tx_bytes": 0,
                "restart_count": 0,
            }

        probe = probe_service(svc.get("internal_url") or "")
        return {
            **svc,
            "docker": docker_info,
            "probe": probe,
        }

    enriched_services: list[dict[str, Any]] = []
    if services_cfg:
        max_workers = min(8, max(1, len(services_cfg)))
        with concurrent.futures.ThreadPoolExecutor(max_workers=max_workers) as pool:
            enriched_services = list(pool.map(_inspect_service, services_cfg))

    disks = get_disk_usage(cfg.get("disks"), drives_root=drives_root)
    system = get_system_metrics()

    return {
        "title": cfg.get("title", "my-home-server"),
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "host_ip": cfg.get("host_ip", "127.0.0.1"),
        "domain": cfg.get("domain", "localhost"),
        "use_caddy": bool(cfg.get("use_caddy", False)),
        "dashboard_port": int(cfg.get("dashboard_port", 3000)),
        "docker_available": docker_ok,
        "docker_error": docker_err,
        "system": system,
        "disks": disks,
        "services": enriched_services,
    }


def make_handler(
    config_path: Path = DEFAULT_CONFIG_PATH,
    static_dir: Path = DEFAULT_STATIC_DIR,
    docker_socket: str = DEFAULT_DOCKER_SOCKET,
    drives_root: str = DEFAULT_DRIVES_ROOT,
) -> type[BaseHTTPRequestHandler]:
    """Create a request handler bound to specific paths/sockets for testability."""

    class DashboardHandler(BaseHTTPRequestHandler):
        server_version = "my-home-server/1.0"

        def log_message(self, format: str, *args: Any) -> None:  # noqa: A002
            # Keep container stdout concise
            return

        def _send_json(self, status: int, payload: Any) -> None:
            body = json.dumps(payload).encode("utf-8")
            self.send_response(status)
            self.send_header("Content-Type", "application/json; charset=utf-8")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.end_headers()
            self.wfile.write(body)

        def _send_file(self, file_path: Path) -> None:
            if not file_path.is_file():
                self._send_json(404, {"error": "Not found"})
                return
            ctype, _ = mimetypes.guess_type(str(file_path))
            mime = ctype or "application/octet-stream"
            if mime.startswith("text/") or mime in ("application/javascript", "application/json", "image/svg+xml"):
                content_type = f"{mime}; charset=utf-8"
            else:
                content_type = mime
            data = file_path.read_bytes()
            self.send_response(200)
            self.send_header("Content-Type", content_type)
            self.send_header("Content-Length", str(len(data)))
            self.end_headers()
            self.wfile.write(data)

        def do_GET(self) -> None:  # noqa: N802
            parsed = urllib.parse.urlparse(self.path)
            path = parsed.path

            if path == "/api/health":
                self._send_json(200, {"status": "ok"})
                return

            if path == "/api/config":
                self._send_json(200, load_config(config_path))
                return

            if path == "/api/status":
                payload = build_status_payload(
                    config_path=config_path,
                    docker_socket=docker_socket,
                    drives_root=drives_root,
                )
                self._send_json(200, payload)
                return

            if path in ("/", "/index.html"):
                self._send_file(static_dir / "index.html")
                return

            if path.startswith("/static/"):
                rel = urllib.parse.unquote(path[len("/static/"):])
                candidate = (static_dir / rel).resolve()
                static_root = static_dir.resolve()
                if static_root not in candidate.parents:
                    self._send_json(403, {"error": "Forbidden"})
                    return
                self._send_file(candidate)
                return

            self._send_json(404, {"error": "Not found"})

        def do_POST(self) -> None:  # noqa: N802
            parsed = urllib.parse.urlparse(self.path)
            parts = [p for p in parsed.path.split("/") if p]

            # Consume any optional request body
            length = int(self.headers.get("Content-Length") or 0)
            if length > 0:
                self.rfile.read(length)

            cfg = load_config(config_path)
            allowed_containers = {
                svc.get("container_name")
                for svc in cfg.get("services") or []
                if svc.get("container_name")
            }
            client = DockerClient(docker_socket)

            if len(parts) == 4 and parts[0] == "api" and parts[1] == "containers":
                cname = urllib.parse.unquote(parts[2])
                action = parts[3]
                if action not in ("start", "stop", "restart"):
                    self._send_json(400, {"error": "Invalid action"})
                    return
                if cname not in allowed_containers:
                    self._send_json(404, {"error": f"Unknown container: {cname}"})
                    return
                ok, msg = client.control_container(cname, action)
                self._send_json(200 if ok else 502, {"ok": ok, "container": cname, "action": action, "message": msg})
                return

            if len(parts) == 3 and parts[0] == "api" and parts[1] == "stack":
                action = parts[2]
                if action not in ("start", "stop", "restart"):
                    self._send_json(400, {"error": "Invalid stack action"})
                    return
                results = []
                all_ok = True
                for cname in sorted(allowed_containers):
                    ok, msg = client.control_container(cname, action)
                    if not ok:
                        all_ok = False
                    results.append({"container": cname, "ok": ok, "message": msg})
                self._send_json(200 if all_ok else 502, {"ok": all_ok, "action": action, "results": results})
                return

            self._send_json(404, {"error": "Not found"})

    return DashboardHandler


def create_server(
    host: str = "0.0.0.0",
    port: int = 3000,
    config_path: Path = DEFAULT_CONFIG_PATH,
    static_dir: Path = DEFAULT_STATIC_DIR,
    docker_socket: str = DEFAULT_DOCKER_SOCKET,
    drives_root: str = DEFAULT_DRIVES_ROOT,
) -> ThreadingHTTPServer:
    handler_cls = make_handler(
        config_path=config_path,
        static_dir=static_dir,
        docker_socket=docker_socket,
        drives_root=drives_root,
    )
    return ThreadingHTTPServer((host, port), handler_cls)


def main() -> None:
    host = os.environ.get("DASHBOARD_BIND_IP", "0.0.0.0")
    port = int(os.environ.get("DASHBOARD_PORT", "3000"))
    server = create_server(host=host, port=port)
    print(f"my-home-server dashboard listening on http://{host}:{port}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
