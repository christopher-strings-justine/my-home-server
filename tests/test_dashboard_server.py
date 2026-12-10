#!/usr/bin/env python3
"""Unit and integration tests for dashboard/server.py."""

from __future__ import annotations

import json
import os
import socket
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT_DIR = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT_DIR / "dashboard"))

import server as dash_server  # noqa: E402


class _MockProbeHandler(BaseHTTPRequestHandler):
    def log_message(self, format: str, *args: object) -> None:  # noqa: A002
        return

    def do_GET(self) -> None:  # noqa: N802
        if self.path == "/ok":
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b"ok")
        elif self.path == "/auth":
            self.send_response(401)
            self.end_headers()
        elif self.path == "/fail":
            self.send_response(503)
            self.end_headers()
        else:
            self.send_response(404)
            self.end_headers()


class _MockUnixDockerServer:
    """Minimal HTTP-over-Unix-socket server mimicking Docker Engine API."""

    def __init__(self, socket_path: str) -> None:
        self.socket_path = socket_path
        self._sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self._sock.bind(socket_path)
        self._sock.listen(16)
        self._sock.settimeout(0.2)
        self._stop = threading.Event()
        self._thread = threading.Thread(target=self._serve, daemon=True)

    def start(self) -> None:
        self._thread.start()

    def stop(self) -> None:
        self._stop.set()
        self._thread.join(timeout=2)
        self._sock.close()
        if os.path.exists(self.socket_path):
            os.unlink(self.socket_path)

    def _serve(self) -> None:
        while not self._stop.is_set():
            try:
                conn, _ = self._sock.accept()
            except socket.timeout:
                continue
            except OSError:
                break
            with conn:
                req = conn.recv(4096).decode("utf-8", errors="ignore")
                first_line = req.splitlines()[0] if req else ""
                parts = first_line.split(" ")
                method = parts[0] if len(parts) > 0 else "GET"
                path = parts[1] if len(parts) > 1 else "/"
                status, body = self._route(path, method=method)
                if isinstance(body, bytes):
                    payload = body
                    ctype = "text/plain"
                else:
                    payload = json.dumps(body).encode("utf-8")
                    ctype = "application/json"
                resp = (
                    f"HTTP/1.1 {status} OK\r\n"
                    f"Content-Type: {ctype}\r\n"
                    f"Content-Length: {len(payload)}\r\n"
                    f"Connection: close\r\n\r\n"
                ).encode("utf-8") + payload
                conn.sendall(resp)

    @staticmethod
    def _route(path: str, method: str = "GET") -> tuple[int, object]:
        if method == "POST" and path.startswith("/containers/") and path.endswith(("/start", "/stop", "/restart")):
            if "/jellyfin/" in path:
                return 204, b""
            return 404, {"message": "No such container"}
        if path == "/_ping":
            return 200, b"OK"
        if path == "/containers/jellyfin/json":
            return 200, {
                "State": {"Status": "running", "Running": True, "Health": {"Status": "healthy"}},
                "RestartCount": 1,
            }
        if path == "/containers/jellyfin/stats?stream=false":
            return 200, {
                "cpu_stats": {
                    "cpu_usage": {"total_usage": 200_000_000, "percpu_usage": [100_000_000, 100_000_000]},
                    "system_cpu_usage": 2_000_000_000,
                    "online_cpus": 2,
                },
                "precpu_stats": {
                    "cpu_usage": {"total_usage": 100_000_000},
                    "system_cpu_usage": 1_000_000_000,
                },
                "memory_stats": {
                    "usage": 524_288_000,
                    "limit": 2_097_152_000,
                    "stats": {"inactive_file": 24_288_000},
                },
                "networks": {
                    "eth0": {"rx_bytes": 1024, "tx_bytes": 2048},
                },
            }
        if path == "/containers/stopped_app/json":
            return 200, {
                "State": {"Status": "exited", "Running": False},
                "RestartCount": 0,
            }
        if path == "/containers/missing_app/json":
            return 404, {"message": "No such container"}
        return 404, {"message": "Not found"}


class DashboardServerTests(unittest.TestCase):
    def test_parse_container_stats_normal_and_zero(self) -> None:
        parsed = dash_server.parse_container_stats({
            "cpu_stats": {
                "cpu_usage": {"total_usage": 300_000_000},
                "system_cpu_usage": 2_000_000_000,
                "online_cpus": 4,
            },
            "precpu_stats": {
                "cpu_usage": {"total_usage": 100_000_000},
                "system_cpu_usage": 1_000_000_000,
            },
            "memory_stats": {
                "usage": 500_000_000,
                "limit": 1_000_000_000,
                "stats": {"inactive_file": 100_000_000},
            },
            "networks": {
                "eth0": {"rx_bytes": 100, "tx_bytes": 200},
                "eth1": {"rx_bytes": 50, "tx_bytes": 25},
            },
        })
        self.assertEqual(parsed["cpu_percent"], 20.0)
        self.assertEqual(parsed["mem_used_bytes"], 400_000_000)
        self.assertEqual(parsed["mem_percent"], 40.0)
        self.assertEqual(parsed["rx_bytes"], 150)
        self.assertEqual(parsed["tx_bytes"], 225)

        empty = dash_server.parse_container_stats({})
        self.assertEqual(empty["cpu_percent"], 0.0)
        self.assertEqual(empty["mem_used_bytes"], 0)
        self.assertEqual(empty["rx_bytes"], 0)

    def test_probe_service_http_statuses_and_errors(self) -> None:
        srv = HTTPServer(("127.0.0.1", 0), _MockProbeHandler)
        port = srv.server_address[1]
        t = threading.Thread(target=srv.serve_forever, daemon=True)
        t.start()
        try:
            ok = dash_server.probe_service(f"http://127.0.0.1:{port}/ok")
            self.assertTrue(ok["reachable"])
            self.assertEqual(ok["status_code"], 200)
            self.assertIsNotNone(ok["latency_ms"])

            auth = dash_server.probe_service(f"http://127.0.0.1:{port}/auth")
            self.assertTrue(auth["reachable"])
            self.assertEqual(auth["status_code"], 401)

            fail = dash_server.probe_service(f"http://127.0.0.1:{port}/fail")
            self.assertFalse(fail["reachable"])
            self.assertEqual(fail["status_code"], 503)

            empty = dash_server.probe_service("")
            self.assertFalse(empty["reachable"])

            tcp_scheme = dash_server.probe_service(f"tcp://127.0.0.1:{port}")
            self.assertTrue(tcp_scheme["reachable"])
            self.assertEqual(tcp_scheme["probe_type"], "tcp")

            tcp_bare = dash_server.probe_service(f"127.0.0.1:{port}")
            self.assertTrue(tcp_bare["reachable"])
            self.assertEqual(tcp_bare["probe_type"], "tcp")
        finally:
            srv.shutdown()
            srv.server_close()

        closed = dash_server.probe_service(f"http://127.0.0.1:{port}/ok", timeout=0.5)
        self.assertFalse(closed["reachable"])
        self.assertIsNone(closed["latency_ms"])

    def test_disk_usage_and_missing_mount(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            drives_root = Path(tmp) / "drives"
            mounted = drives_root / "dionysus_0"
            mounted.mkdir(parents=True)
            disks = dash_server.get_disk_usage(
                configured_disks=[
                    {"id": "root", "label": "Root", "path": "/"},
                    {"id": "missing", "label": "Missing", "path": str(Path(tmp) / "nope")},
                ],
                drives_root=str(drives_root),
            )
            by_id = {d["id"]: d for d in disks}
            self.assertTrue(by_id["root"]["available"])
            self.assertGreater(by_id["root"]["total_bytes"], 0)
            self.assertTrue(by_id["dionysus_0"]["available"])
            self.assertFalse(by_id["missing"]["available"])

    def test_end_to_end_http_and_unix_docker_socket(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            sock_path = str(tmp_path / "docker.sock")
            docker_mock = _MockUnixDockerServer(sock_path)
            docker_mock.start()

            probe_srv = HTTPServer(("127.0.0.1", 0), _MockProbeHandler)
            probe_port = probe_srv.server_address[1]
            probe_thread = threading.Thread(target=probe_srv.serve_forever, daemon=True)
            probe_thread.start()

            cfg_path = tmp_path / "services.json"
            cfg_path.write_text(
                json.dumps({
                    "title": "my-home-server",
                    "host_ip": "127.0.0.1",
                    "domain": "localhost",
                    "use_caddy": False,
                    "dashboard_port": 3000,
                    "disks": [{"id": "root", "label": "System Root (/)", "path": "/"}],
                    "services": [
                        {
                            "id": "dionysus",
                            "name": "Jellyfin",
                            "group": "Media Streaming",
                            "container_name": "jellyfin",
                            "description": "Media Server",
                            "internal_url": f"http://127.0.0.1:{probe_port}/ok",
                            "settings_path": "/web/#/dashboard",
                            "subdomain": "jellyfin",
                            "host_port": 8096,
                            "href": "http://127.0.0.1:8096/web/#/dashboard",
                            "caddy_href": "",
                            "icon": "movie",
                        },
                        {
                            "id": "stopped",
                            "name": "Stopped App",
                            "group": "System",
                            "container_name": "stopped_app",
                            "description": "Stopped",
                            "internal_url": f"http://127.0.0.1:{probe_port}/fail",
                            "settings_path": "/",
                            "subdomain": "stopped",
                            "host_port": 9999,
                            "href": "http://127.0.0.1:9999/",
                            "caddy_href": "",
                            "icon": "apps",
                        },
                        {
                            "id": "missing",
                            "name": "Missing App",
                            "group": "System",
                            "container_name": "missing_app",
                            "description": "Missing",
                            "internal_url": "",
                            "settings_path": "/",
                            "subdomain": "missing",
                            "host_port": 9998,
                            "href": "http://127.0.0.1:9998/",
                            "caddy_href": "",
                            "icon": "apps",
                        },
                    ],
                }),
                encoding="utf-8",
            )

            http_srv = dash_server.create_server(
                host="127.0.0.1",
                port=0,
                config_path=cfg_path,
                static_dir=ROOT_DIR / "dashboard" / "static",
                docker_socket=sock_path,
                drives_root=str(tmp_path / "empty_drives"),
            )
            http_port = http_srv.server_address[1]
            http_thread = threading.Thread(target=http_srv.serve_forever, daemon=True)
            http_thread.start()

            _opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
            try:
                with _opener.open(f"http://127.0.0.1:{http_port}/api/health") as resp:
                    self.assertEqual(resp.status, 200)
                    self.assertEqual(json.loads(resp.read())["status"], "ok")

                with _opener.open(f"http://127.0.0.1:{http_port}/") as resp:
                    html = resp.read().decode("utf-8")
                    self.assertIn("my-home-server", html)
                    self.assertNotIn("Powered by", html)

                with _opener.open(f"http://127.0.0.1:{http_port}/api/status") as resp:
                    status_data = json.loads(resp.read())
                    self.assertTrue(status_data["docker_available"])
                    svcs = {s["id"]: s for s in status_data["services"]}

                    jf = svcs["dionysus"]
                    self.assertEqual(jf["docker"]["state"], "running")
                    self.assertEqual(jf["docker"]["health"], "healthy")
                    self.assertEqual(jf["docker"]["cpu_percent"], 10.0)
                    self.assertEqual(jf["docker"]["mem_used_bytes"], 500_000_000)
                    self.assertEqual(jf["docker"]["rx_bytes"], 1024)
                    self.assertEqual(jf["docker"]["tx_bytes"], 2048)
                    self.assertTrue(jf["probe"]["reachable"])
                    self.assertEqual(jf["probe"]["status_code"], 200)

                    self.assertEqual(svcs["stopped"]["docker"]["state"], "exited")
                    self.assertFalse(svcs["stopped"]["probe"]["reachable"])
                    self.assertEqual(svcs["missing"]["docker"]["state"], "not_found")

                # Test individual container control API (POST /api/containers/<name>/<action>)
                post_req = urllib.request.Request(
                    f"http://127.0.0.1:{http_port}/api/containers/jellyfin/stop",
                    data=b"",
                    method="POST",
                )
                with _opener.open(post_req) as resp:
                    ctrl = json.loads(resp.read())
                    self.assertTrue(ctrl["ok"])
                    self.assertEqual(ctrl["container"], "jellyfin")
                    self.assertEqual(ctrl["action"], "stop")

                bad_req = urllib.request.Request(
                    f"http://127.0.0.1:{http_port}/api/containers/unknown_xyz/stop",
                    data=b"",
                    method="POST",
                )
                with self.assertRaises(urllib.error.HTTPError) as bad_ctx:
                    _opener.open(bad_req)
                self.assertEqual(bad_ctx.exception.code, 404)

                with self.assertRaises(urllib.error.HTTPError) as ctx:
                    _opener.open(f"http://127.0.0.1:{http_port}/static/../server.py")
                self.assertIn(ctx.exception.code, (403, 404))
            finally:
                http_srv.shutdown()
                http_srv.server_close()
                probe_srv.shutdown()
                probe_srv.server_close()
                docker_mock.stop()


if __name__ == "__main__":
    unittest.main()
