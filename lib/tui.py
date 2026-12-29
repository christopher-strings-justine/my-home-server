#!/usr/bin/env python3
"""Archinstall-style split-pane curses TUI (1/4 left categories, 3/4 right submenu)
with reactive dependent linking and in-TUI execution of Tailscale, Rclone, QR, and Install.
"""

from __future__ import annotations

import argparse
import configparser
import curses
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.parse
import urllib.request
from typing import Any

COUNTRY_TO_CONTINENT: dict[str, str] = {
    "DZ": "Africa", "AO": "Africa", "BJ": "Africa", "BW": "Africa", "BF": "Africa",
    "BI": "Africa", "CM": "Africa", "CV": "Africa", "CF": "Africa", "TD": "Africa",
    "KM": "Africa", "CG": "Africa", "CD": "Africa", "CI": "Africa", "DJ": "Africa",
    "EG": "Africa", "GQ": "Africa", "ER": "Africa", "SZ": "Africa", "ET": "Africa",
    "GA": "Africa", "GM": "Africa", "GH": "Africa", "GN": "Africa", "GW": "Africa",
    "KE": "Africa", "LS": "Africa", "LR": "Africa", "LY": "Africa", "MG": "Africa",
    "MW": "Africa", "ML": "Africa", "MR": "Africa", "MU": "Africa", "MA": "Africa",
    "MZ": "Africa", "NA": "Africa", "NE": "Africa", "NG": "Africa", "RW": "Africa",
    "ST": "Africa", "SN": "Africa", "SC": "Africa", "SL": "Africa", "SO": "Africa",
    "ZA": "Africa", "SS": "Africa", "SD": "Africa", "TZ": "Africa", "TG": "Africa",
    "TN": "Africa", "UG": "Africa", "ZM": "Africa", "ZW": "Africa",
    "AF": "Asia", "AM": "Asia", "AZ": "Asia", "BH": "Asia", "BD": "Asia",
    "BT": "Asia", "BN": "Asia", "KH": "Asia", "CN": "Asia", "CY": "Asia",
    "GE": "Asia", "HK": "Asia", "IN": "Asia", "ID": "Asia", "IR": "Asia",
    "IQ": "Asia", "IL": "Asia", "JP": "Asia", "JO": "Asia", "KZ": "Asia",
    "KW": "Asia", "KG": "Asia", "LA": "Asia", "LB": "Asia", "MO": "Asia",
    "MY": "Asia", "MV": "Asia", "MN": "Asia", "MM": "Asia", "NP": "Asia",
    "KP": "Asia", "OM": "Asia", "PK": "Asia", "PS": "Asia", "PH": "Asia",
    "QA": "Asia", "SA": "Asia", "SG": "Asia", "KR": "Asia", "LK": "Asia",
    "SY": "Asia", "TW": "Asia", "TJ": "Asia", "TH": "Asia", "TL": "Asia",
    "TR": "Asia", "TM": "Asia", "AE": "Asia", "UZ": "Asia", "VN": "Asia",
    "YE": "Asia",
    "AL": "Europe", "AD": "Europe", "AT": "Europe", "BY": "Europe", "BE": "Europe",
    "BA": "Europe", "BG": "Europe", "HR": "Europe", "CZ": "Europe", "DK": "Europe",
    "EE": "Europe", "FI": "Europe", "FR": "Europe", "DE": "Europe", "GR": "Europe",
    "HU": "Europe", "IS": "Europe", "IE": "Europe", "IT": "Europe", "XK": "Europe",
    "LV": "Europe", "LI": "Europe", "LT": "Europe", "LU": "Europe", "MT": "Europe",
    "MD": "Europe", "MC": "Europe", "ME": "Europe", "NL": "Europe", "MK": "Europe",
    "NO": "Europe", "PL": "Europe", "PT": "Europe", "RO": "Europe", "RU": "Europe",
    "SM": "Europe", "RS": "Europe", "SK": "Europe", "SI": "Europe", "ES": "Europe",
    "SE": "Europe", "CH": "Europe", "UA": "Europe", "GB": "Europe", "VA": "Europe",
    "AG": "North America", "BS": "North America", "BB": "North America", "BZ": "North America",
    "CA": "North America", "CR": "North America", "CU": "North America", "DM": "North America",
    "DO": "North America", "SV": "North America", "GD": "North America", "GT": "North America",
    "HT": "North America", "HN": "North America", "JM": "North America", "MX": "North America",
    "NI": "North America", "PA": "North America", "KN": "North America", "LC": "North America",
    "VC": "North America", "TT": "North America", "US": "North America",
    "AR": "South America", "BO": "South America", "BR": "South America", "CL": "South America",
    "CO": "South America", "EC": "South America", "GY": "South America", "PY": "South America",
    "PE": "South America", "SR": "South America", "UY": "South America", "VE": "South America",
    "AU": "Oceania", "FJ": "Oceania", "KI": "Oceania", "MH": "Oceania", "FM": "Oceania",
    "NR": "Oceania", "NZ": "Oceania", "PW": "Oceania", "PG": "Oceania", "WS": "Oceania",
    "SB": "Oceania", "TO": "Oceania", "TV": "Oceania", "VU": "Oceania",
}

OFFLINE_LOCATIONS: list[tuple[str, str, str, str]] = [
    ("Africa", "Egypt", "Cairo", "Cairo"),
    ("Africa", "Kenya", "Nairobi", "Nairobi"),
    ("Africa", "Morocco", "Casablanca-Settat", "Casablanca"),
    ("Africa", "Nigeria", "Lagos", "Lagos"),
    ("Africa", "South Africa", "Western Cape", "Cape Town"),
    ("Africa", "South Africa", "Gauteng", "Johannesburg"),
    ("Asia", "China", "Beijing", "Beijing"),
    ("Asia", "China", "Shanghai", "Shanghai"),
    ("Asia", "India", "Delhi", "New Delhi"),
    ("Asia", "India", "Karnataka", "Bengaluru"),
    ("Asia", "India", "Kerala", "Kochi"),
    ("Asia", "India", "Maharashtra", "Mumbai"),
    ("Asia", "India", "Tamil Nadu", "Chennai"),
    ("Asia", "India", "Telangana", "Hyderabad"),
    ("Asia", "Indonesia", "Jakarta", "Jakarta"),
    ("Asia", "Japan", "Tokyo", "Tokyo"),
    ("Asia", "Japan", "Osaka", "Osaka"),
    ("Asia", "Malaysia", "Kuala Lumpur", "Kuala Lumpur"),
    ("Asia", "Philippines", "Metro Manila", "Manila"),
    ("Asia", "Singapore", "Central Singapore", "Singapore"),
    ("Asia", "South Korea", "Seoul", "Seoul"),
    ("Asia", "Thailand", "Bangkok", "Bangkok"),
    ("Asia", "United Arab Emirates", "Dubai", "Dubai"),
    ("Asia", "Vietnam", "Ho Chi Minh", "Ho Chi Minh City"),
    ("Europe", "France", "Ile-de-France", "Paris"),
    ("Europe", "Germany", "Berlin", "Berlin"),
    ("Europe", "Germany", "Bavaria", "Munich"),
    ("Europe", "Ireland", "Leinster", "Dublin"),
    ("Europe", "Italy", "Lazio", "Rome"),
    ("Europe", "Netherlands", "North Holland", "Amsterdam"),
    ("Europe", "Poland", "Masovia", "Warsaw"),
    ("Europe", "Portugal", "Lisbon", "Lisbon"),
    ("Europe", "Spain", "Madrid", "Madrid"),
    ("Europe", "Sweden", "Stockholm", "Stockholm"),
    ("Europe", "Switzerland", "Zurich", "Zurich"),
    ("Europe", "United Kingdom", "England", "London"),
    ("Europe", "United Kingdom", "Scotland", "Edinburgh"),
    ("North America", "Canada", "British Columbia", "Vancouver"),
    ("North America", "Canada", "Ontario", "Toronto"),
    ("North America", "Mexico", "Mexico City", "Mexico City"),
    ("North America", "United States", "California", "Los Angeles"),
    ("North America", "United States", "California", "San Francisco"),
    ("North America", "United States", "Illinois", "Chicago"),
    ("North America", "United States", "New York", "New York"),
    ("North America", "United States", "Texas", "Austin"),
    ("North America", "United States", "Washington", "Seattle"),
    ("Oceania", "Australia", "New South Wales", "Sydney"),
    ("Oceania", "Australia", "Victoria", "Melbourne"),
    ("Oceania", "New Zealand", "Auckland", "Auckland"),
    ("South America", "Argentina", "Buenos Aires", "Buenos Aires"),
    ("South America", "Brazil", "Rio de Janeiro", "Rio de Janeiro"),
    ("South America", "Brazil", "Sao Paulo", "Sao Paulo"),
    ("South America", "Chile", "Santiago Metropolitan", "Santiago"),
    ("South America", "Colombia", "Bogota", "Bogota"),
]

ALL_SERVICES = [
    ("caddy", "Caddy Reverse Proxy (local subdomains + Tailscale HTTPS)"),
    ("jellyfin", "Jellyfin Media Server (defaults to OS Videos folder)"),
    ("navidrome", "Navidrome Music Server (defaults to OS Music folder, Symfonium)"),
    ("scrutiny", "Scrutiny S.M.A.R.T. Disk Health"),
    ("rclone", "Rclone Cloud Disks (Drive, Dropbox, iCloud, S3)"),
]

LEFT_SECTIONS = [
    ("dashboard", "Dashboard"),
    ("services", "Services"),
    ("local_dns", "URLs & Home DNS"),
    ("network", "Network & Ports"),
    ("paths", "Media & Paths"),
    ("tailscale", "Tailscale VPN"),
    ("rclone_cloud", "Rclone Cloud Auth"),
    ("lazydocker", "LazyDocker TUI"),
    ("credentials", "Credentials"),
    ("qr_codes", "Phone & Hub QR"),
    ("action_install", "Install & Start"),
    ("glance_widgets", "Glance Setup (Last)"),
    ("summary", "Summary & Logins"),
    ("action_dry", "Dry-run (.env)"),
    ("action_quit", "Quit"),
]


def parse_csv(val: str) -> list[str]:
    return [x.strip() for x in val.split(",") if x.strip()]


def toggle_csv(val: str, item: str) -> str:
    items = parse_csv(val)
    if item in items:
        items = [x for x in items if x != item]
    else:
        items.append(item)
    return ",".join(items)


def recompute_dependents(state: dict[str, Any]) -> None:
    """Propagate every setting change immediately to all dependent values & URLs."""
    svcs = parse_csv(state.get("APPS_LIST", ""))
    use_caddy = "1" if "caddy" in svcs else "0"
    state["USE_CADDY"] = use_caddy

    ts_on = state.get("TAILSCALE_MODE") == "enable"
    ts_ip = state.get("TAILSCALE_IP", "").strip()
    ts_dns = state.get("TAILSCALE_DNS", "").strip()
    lan_ip = state.get("LAN_IP", state.get("HOST_IP", "127.0.0.1")).strip()
    state["LAN_IP"] = lan_ip

    if ts_on and ts_ip:
        state["HOST_IP"] = ts_ip
    elif not ts_on and ts_ip and state.get("HOST_IP") == ts_ip and lan_ip:
        state["HOST_IP"] = lan_ip

    ts_serve_on = ts_on and (state.get("TAILSCALE_SERVE_MODE") == "enable")
    state["TAILSCALE_SERVE_ENABLED"] = "1" if ts_serve_on else "0"

    url_mode = state.get("URL_MODE", "direct")
    domain = state.get("HOMELAB_DOMAIN", "localhost")
    host_ip = state.get("HOST_IP", "127.0.0.1")

    if use_caddy == "1" and url_mode == "custom-dns" and domain != "localhost":
        state["SERVICE_BIND_IP"] = "127.0.0.1"
    else:
        state["SERVICE_BIND_IP"] = "0.0.0.0"

    def eff_url(sub: str, port: str, path: str = "") -> str:
        if url_mode == "custom-dns" and use_caddy == "1" and domain != "localhost":
            return f"http://{sub}.{domain}{path}"
        if ts_serve_on and ts_dns:
            return f"https://{ts_dns}:{port}{path}"
        return f"http://{host_ip}:{port}{path}"

    dash = state.get("DASHBOARD", "glance")
    dash_ports = {
        "glance": state.get("GLANCE_PORT", "3000"),
        "homarr": state.get("HOMARR_PORT", "7575"),
        "homer": state.get("HOMER_PORT", "8085"),
    }
    if dash in dash_ports:
        if ts_serve_on and use_caddy == "1" and ts_dns:
            state["_DASH_URL"] = f"https://{ts_dns}"
        else:
            state["_DASH_URL"] = eff_url("home", dash_ports[dash])
    else:
        state["_DASH_URL"] = "(none)"

    state["_JELLYFIN_URL"] = eff_url("jellyfin", state.get("JELLYFIN_PORT", "8096"))
    state["_NAVIDROME_URL"] = eff_url("navidrome", state.get("NAVIDROME_PORT", "4533"))
    state["_RCLONE_URL"] = eff_url("cloud", state.get("RCLONE_PORT", "5572"))
    state["_SCRUTINY_URL"] = eff_url("scrutiny", state.get("SCRUTINY_PORT", "8086"))


def format_location_path(cont: str, country: str, state: str, city: str) -> str:
    parts = [p.strip() for p in (cont, country, state, city) if p and p.strip()]
    return "/".join(parts)


def continent_from_tz_or_cc(timezone_str: str, country_code: str) -> str:
    if country_code.upper() in COUNTRY_TO_CONTINENT:
        return COUNTRY_TO_CONTINENT[country_code.upper()]
    if timezone_str and "/" in timezone_str:
        prefix = timezone_str.split("/", 1)[0]
        mapping = {
            "Africa": "Africa", "Asia": "Asia", "Europe": "Europe",
            "Australia": "Oceania", "Pacific": "Oceania", "America": "North America",
        }
        if prefix in mapping:
            return mapping[prefix]
    return "World"


def search_locations_worldwide(query: str) -> list[dict[str, str]]:
    """Search offline catalog + live Open-Meteo worldwide geocoding API."""
    q = query.strip().lower()
    seen: set[str] = set()
    results: list[dict[str, str]] = []

    for cont, country, state, city in OFFLINE_LOCATIONS:
        label = format_location_path(cont, country, state, city)
        if not q or q in label.lower():
            if label not in seen:
                seen.add(label)
                results.append({"label": label, "glance_query": f"{city}, {country}"})

    if q:
        url = (
            "https://geocoding-api.open-meteo.com/v1/search?"
            + urllib.parse.urlencode({"name": query.strip(), "count": "25", "language": "en", "format": "json"})
        )
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "my-home-server-tui/1.0"})
            with urllib.request.urlopen(req, timeout=3.0) as resp:
                payload = json.loads(resp.read().decode("utf-8"))
            for item in payload.get("results") or []:
                city = str(item.get("name") or "").strip()
                country = str(item.get("country") or item.get("country_code") or "").strip()
                state = str(item.get("admin1") or item.get("admin2") or country).strip()
                cc = str(item.get("country_code") or "").strip()
                tz = str(item.get("timezone") or "").strip()
                cont = continent_from_tz_or_cc(tz, cc)
                if not city or not country:
                    continue
                label = format_location_path(cont, country, state, city)
                if label not in seen:
                    seen.add(label)
                    results.append({"label": label, "glance_query": f"{city}, {country}"})
        except Exception:
            pass

    return results


def modal_input(stdscr: Any, title: str, initial: str = "", secret: bool = False) -> str | None:
    """Centered modal text box supporting backspace, Enter, and Esc."""
    max_y, max_x = stdscr.getmaxyx()
    w = min(max(44, max_x - 8), 76)
    h = 7
    y = max(1, (max_y - h) // 2)
    x = max(2, (max_x - w) // 2)

    win = curses.newwin(h, w, y, x)
    win.keypad(True)
    buf = list(initial if not secret else "")
    cursor = len(buf)
    curses.curs_set(1)

    try:
        while True:
            win.erase()
            win.box()
            win.addnstr(1, 2, title, w - 4, curses.A_BOLD)
            win.addnstr(2, 2, "Enter to save | Esc to cancel", w - 4, curses.A_DIM)
            display = ("*" * len(buf)) if secret else "".join(buf)
            field_w = w - 6
            start = max(0, cursor - field_w + 1)
            visible = display[start : start + field_w]
            win.addnstr(4, 2, "> " + visible, w - 4, curses.A_REVERSE)
            win.move(4, min(w - 3, 4 + (cursor - start)))
            win.refresh()

            ch = win.get_wch()
            if ch in ("\n", "\r", curses.KEY_ENTER):
                return "".join(buf)
            if ch == "\x1b":
                return None
            if ch in ("\x7f", "\b", curses.KEY_BACKSPACE):
                if cursor > 0:
                    buf.pop(cursor - 1)
                    cursor -= 1
            elif ch == curses.KEY_LEFT:
                cursor = max(0, cursor - 1)
            elif ch == curses.KEY_RIGHT:
                cursor = min(len(buf), cursor + 1)
            elif isinstance(ch, str) and ch.isprintable():
                buf.insert(cursor, ch)
                cursor += 1
    finally:
        curses.curs_set(0)


def location_picker_modal(stdscr: Any, current_label: str, current_query: str) -> tuple[str, str] | None:
    search_query = ""
    entries = search_locations_worldwide("")
    idx = 0
    scroll = 0

    while True:
        max_y, max_x = stdscr.getmaxyx()
        w = min(max(56, max_x - 6), 96)
        h = max(14, max_y - 4)
        y = max(1, (max_y - h) // 2)
        x = max(2, (max_x - w) // 2)
        win = curses.newwin(h, w, y, x)
        win.keypad(True)
        win.erase()
        win.box()

        win.addnstr(1, 2, "Worldwide Weather Location (Continent/Country/State/City)", w - 4, curses.A_BOLD)
        win.addnstr(2, 2, f"Current: {current_label or current_query}", w - 4, curses.A_DIM)
        win.addnstr(3, 2, f"Filter: [{search_query or 'all'}]  (/ to search, c custom, Enter select, Esc back)", w - 4)

        list_top = 5
        list_h = max(3, h - 7)
        if idx >= len(entries):
            idx = max(0, len(entries) - 1)
        if idx < scroll:
            scroll = idx
        elif idx >= scroll + list_h:
            scroll = idx - list_h + 1

        if not entries:
            win.addnstr(list_top, 3, "No matches. Press '/' to search again or 'c' for custom.", w - 6)
        else:
            for row in range(list_h):
                pos = scroll + row
                if pos >= len(entries):
                    break
                attr = curses.A_REVERSE if pos == idx else curses.A_NORMAL
                win.addnstr(list_top + row, 2, f" {entries[pos]['label']} ".ljust(w - 4), w - 4, attr)

        win.addnstr(h - 2, 2, f"{len(entries)} locations loaded", w - 4, curses.A_DIM)
        win.refresh()

        ch = win.get_wch()
        if ch == "\x1b":
            return None
        if ch in (curses.KEY_UP, "k"):
            idx = max(0, idx - 1)
        elif ch in (curses.KEY_DOWN, "j"):
            idx = min(max(0, len(entries) - 1), idx + 1)
        elif ch == curses.KEY_PPAGE:
            idx = max(0, idx - list_h)
        elif ch == curses.KEY_NPAGE:
            idx = min(max(0, len(entries) - 1), idx + list_h)
        elif ch == "/":
            q = modal_input(stdscr, "Search city, state, country, or continent globally", search_query)
            if q is not None:
                search_query = q.strip()
                entries = search_locations_worldwide(search_query)
                idx = 0
                scroll = 0
        elif ch in ("c", "C"):
            custom = modal_input(stdscr, "Enter custom Continent/Country/State/City (or City, Country)", current_label)
            if custom is not None and custom.strip():
                parts = [p.strip() for p in custom.split("/") if p.strip()]
                if len(parts) >= 2:
                    return custom.strip(), f"{parts[-1]}, {parts[1]}"
                return custom.strip(), custom.strip()
        elif ch in ("\n", "\r", curses.KEY_ENTER) and entries:
            chosen = entries[idx]
            return chosen["label"], chosen["glance_query"]


def run_in_tui_shell(stdscr: Any, state_file: str, state: dict[str, Any], install_script: str, action: str) -> str:
    """Suspend curses, execute install.sh --internal-action, reload updated state, and prompt to return or exit."""
    with open(state_file, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)

    curses.def_prog_mode()
    curses.endwin()
    try:
        subprocess.run(
            ["bash", install_script, "--internal-action", action, "--state-file", state_file],
            check=False,
        )
        ans = input("\n[Enter] Return to TUI  |  [q] Finish & Exit: ").strip().lower()
    finally:
        curses.reset_prog_mode()
        stdscr.refresh()

    with open(state_file, "r", encoding="utf-8") as f:
        updated = json.load(f)
    state.clear()
    state.update(updated)
    recompute_dependents(state)
    return ans


def show_popup_box(stdscr: Any, title: str, lines: list[str], wait_key: bool = True) -> None:
    """Render a centered scrollable message box inside curses with line wrapping."""
    import textwrap

    max_y, max_x = stdscr.getmaxyx()
    w = min(max(54, max_x - 6), 96)
    inner_w = max(20, w - 4)
    wrapped: list[str] = []
    for raw in lines:
        if not raw:
            wrapped.append("")
        elif len(raw) <= inner_w:
            wrapped.append(raw)
        else:
            wrapped.extend(textwrap.wrap(raw, width=inner_w, break_long_words=True, break_on_hyphens=False))

    h = min(max(10, len(wrapped) + 5), max_y - 2)
    y = max(0, (max_y - h) // 2)
    x = max(1, (max_x - w) // 2)
    win = curses.newwin(h, w, y, x)
    win.keypad(True)
    body_h = max(3, h - 4)
    max_scroll = max(0, len(wrapped) - body_h)
    scroll = max_scroll if not wait_key else 0

    def _draw() -> None:
        win.erase()
        win.box()
        win.addnstr(1, 2, title, inner_w, curses.A_BOLD)
        for i in range(body_h):
            pos = scroll + i
            if pos >= len(wrapped):
                break
            win.addnstr(2 + i, 2, wrapped[pos], inner_w)
        if wait_key:
            hint = "Up/Down: Scroll | Enter, Esc, Space, q: Continue..." if max_scroll > 0 else "Press Enter, Esc, Space, or q to continue..."
            win.addnstr(h - 2, 2, hint, inner_w, curses.A_DIM)
        win.refresh()

    _draw()
    if wait_key:
        while True:
            ch = win.get_wch()
            if ch in ("\n", "\r", curses.KEY_ENTER, "\x1b", " ", "q", "Q", curses.KEY_LEFT):
                break
            if ch in (curses.KEY_UP, "k") and scroll > 0:
                scroll -= 1
                _draw()
            elif ch in (curses.KEY_DOWN, "j") and scroll < max_scroll:
                scroll += 1
                _draw()


def qr_tui_modal(stdscr: Any, state: dict[str, Any]) -> None:
    """Display Tailscale/Dashboard QR + copyable Symfonium/Jellyfin endpoints inside curses."""
    url = state.get("_DASH_URL", "")
    lines: list[str] = [f"Homelab Hub URL: {url}", ""]
    if url and url != "(none)" and shutil.which("qrencode"):
        res = subprocess.run(["qrencode", "-t", "UTF8", "-m", "1", url], capture_output=True, text=True, check=False)
        if res.returncode == 0 and res.stdout:
            lines.extend(res.stdout.splitlines())
    else:
        lines.append("(Install 'qrencode' to display terminal QR code)")

    lines.append("")
    lines.append("Mobile App / Symfonium Endpoints:")
    svcs = parse_csv(state.get("APPS_LIST", ""))
    if "navidrome" in svcs:
        lines.append(f"  Symfonium / Navidrome : {state.get('_NAVIDROME_URL', '')}")
    if "jellyfin" in svcs:
        lines.append(f"  Jellyfin Mobile/TV    : {state.get('_JELLYFIN_URL', '')}")
    if "rclone" in svcs:
        lines.append(f"  Rclone WebUI          : {state.get('_RCLONE_URL', '')}")
    show_popup_box(stdscr, "Phone & Hub QR Connect", lines)


def read_tailscale_status() -> tuple[str, str, str]:
    """Return (BackendState, ipv4, magic_dns)."""
    if not shutil.which("tailscale"):
        return ("missing", "", "")
    try:
        res = subprocess.run(["tailscale", "status", "--json"], capture_output=True, text=True, timeout=3, check=False)
        if res.returncode != 0 or not res.stdout.strip():
            return ("stopped", "", "")
        data = json.loads(res.stdout)
        backend = str(data.get("BackendState") or "")
        self_node = data.get("Self") or {}
        dns = str(self_node.get("DNSName") or "").rstrip(".")
        ips = self_node.get("TailscaleIPs") or []
        ipv4 = next((str(ip) for ip in ips if "." in str(ip)), "")
        return (backend, ipv4, dns)
    except Exception:
        return ("error", "", "")


def tailscale_tui_connect(stdscr: Any, state: dict[str, Any]) -> None:
    """Keep Tailscale QR login & status completely inside curses."""
    if not shutil.which("tailscale"):
        show_popup_box(stdscr, "Tailscale Not Installed", [
            "Tailscale CLI is not installed yet.",
            "Run 'Install & Start' with Tailscale enabled, or install tailscale first.",
        ])
        return

    backend, ipv4, dns = read_tailscale_status()
    if backend == "Running" and ipv4:
        state["TAILSCALE_MODE"] = "enable"
        state["TAILSCALE_IP"] = ipv4
        state["TAILSCALE_DNS"] = dns
        recompute_dependents(state)
        show_popup_box(stdscr, "Tailscale Already Connected", [
            f"Tailscale IPv4 : {ipv4}",
            f"MagicDNS Host  : {dns}",
            f"Updated Host IP -> {state['HOST_IP']}",
            f"Dashboard URL   -> {state.get('_DASH_URL', '')}",
        ])
        return

    sudo_pw: str | None = None
    if os.geteuid() != 0 and subprocess.run(["sudo", "-n", "true"], capture_output=True, check=False).returncode != 0:
        sudo_pw = modal_input(stdscr, "Enter sudo password for Tailscale", "", secret=True)
        if sudo_pw is None:
            return

    cmd = ["tailscale", "up"]
    if state.get("TAILSCALE_AUTHKEY"):
        cmd.append(f"--auth-key={state['TAILSCALE_AUTHKEY']}")
    elif state.get("TAILSCALE_USE_QR", "1") == "1":
        cmd.append("--qr")
    if state.get("TAILSCALE_SSH") == "1":
        cmd.append("--ssh")

    full_cmd = (["sudo", "-S"] + cmd) if os.geteuid() != 0 else cmd
    proc = subprocess.Popen(
        full_cmd,
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    if sudo_pw is not None and proc.stdin is not None:
        try:
            proc.stdin.write(sudo_pw + "\n")
            proc.stdin.flush()
            proc.stdin.close()
        except Exception:
            pass

    q_lines: queue.Queue[str] = queue.Queue()

    def _reader() -> None:
        assert proc.stdout is not None
        for raw in proc.stdout:
            q_lines.put(raw.rstrip("\n"))
        q_lines.put("__EOF__")

    threading.Thread(target=_reader, daemon=True).start()

    lines_buf: list[str] = ["Connecting to Tailscale..."]
    auth_url = ""
    opened_browser = False

    max_y, max_x = stdscr.getmaxyx()
    w = min(max(60, max_x - 4), 96)
    h = max(18, max_y - 2)
    win = curses.newwin(h, w, max(0, (max_y - h) // 2), max(1, (max_x - w) // 2))
    win.keypad(True)
    win.nodelay(True)

    spinner = ["|", "/", "-", "\\"]
    tick = 0
    try:
        while True:
            while True:
                try:
                    ln = q_lines.get_nowait()
                except queue.Empty:
                    break
                if ln == "__EOF__":
                    continue
                if "Sorry, try again" in ln or "incorrect password" in ln.lower():
                    lines_buf.append(ln)
                elif "[sudo] password" not in ln:
                    lines_buf.append(ln)
                m = re.search(r"https://login\.tailscale\.com/\S+", ln)
                if m:
                    auth_url = m.group(0)
                    if not opened_browser and shutil.which("xdg-open"):
                        opened_browser = True
                        subprocess.Popen(["xdg-open", auth_url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

            backend, ipv4, dns = read_tailscale_status()
            if backend == "Running" and ipv4:
                state["TAILSCALE_MODE"] = "enable"
                state["TAILSCALE_IP"] = ipv4
                state["TAILSCALE_DNS"] = dns
                recompute_dependents(state)
                show_popup_box(stdscr, "Tailscale Connected!", [
                    f"Tailscale IPv4 : {ipv4}",
                    f"MagicDNS Host  : {dns}",
                    f"Updated Host IP -> {state['HOST_IP']}",
                ])
                return

            if proc.poll() is not None and proc.returncode != 0:
                err_lines = lines_buf[-12:]
                if any("invalid key" in l.lower() for l in err_lines):
                    state["TAILSCALE_AUTHKEY"] = ""
                    err_lines.append("")
                    err_lines.append("Cleared invalid Tailscale auth key. Try QR login next!")
                show_popup_box(stdscr, "Tailscale Login Failed", err_lines)
                return

            win.erase()
            win.box()
            spin_ch = spinner[tick % len(spinner)]
            tick += 1
            win.addnstr(1, 2, f"[{spin_ch}] Tailscale Login (Inside TUI - Scan QR or Approve in Browser)", w - 4, curses.A_BOLD)
            if auth_url:
                win.addnstr(2, 2, f"Auth URL: {auth_url}", w - 4)
            display = [ln for ln in lines_buf if ln.strip()][- (h - 6):]
            for i, ln in enumerate(display):
                win.addnstr(3 + i, 2, ln, w - 4)
            win.addnstr(h - 2, 2, f"[{spin_ch}] Waiting for approval... (Esc or q to cancel, o to re-open browser)", w - 4, curses.A_DIM)
            win.refresh()

            try:
                ch = win.get_wch()
                if ch in ("\x1b", "q", "Q"):
                    try:
                        proc.terminate()
                    except Exception:
                        pass
                    return
                if ch in ("o", "O") and auth_url and shutil.which("xdg-open"):
                    subprocess.Popen(["xdg-open", auth_url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except curses.error:
                pass
            time.sleep(0.15)
    finally:
        win.nodelay(False)
        if proc.poll() is None:
            try:
                proc.terminate()
            except Exception:
                pass


def get_docker_cmd(stdscr: Any) -> list[str] | None:
    if subprocess.run(["docker", "info"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False).returncode == 0:
        return ["docker"]
    if subprocess.run(["sudo", "-n", "docker", "info"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False).returncode == 0:
        return ["sudo", "-n", "docker"]
    pw = modal_input(stdscr, "Enter sudo password for Docker (rclone auth)", "", secret=True)
    if pw is None:
        return None
    chk = subprocess.run(["sudo", "-S", "true"], input=pw + "\n", text=True, capture_output=True, check=False)
    if chk.returncode != 0:
        show_popup_box(stdscr, "Sudo Failed", ["Invalid sudo password."])
        return None
    return ["sudo", "-n", "docker"]


def save_rclone_remote_ini(cfg_dir: str, rname: str, rtype: str, token_json: str, cid: str = "", csec: str = "") -> None:
    """Write remote directly into rclone.conf INI without interactive prompts."""
    try:
        os.makedirs(cfg_dir, exist_ok=True)
    except PermissionError:
        subprocess.run(["sudo", "-n", "mkdir", "-p", cfg_dir], check=False)
        subprocess.run(["sudo", "-n", "chown", "-R", f"{os.getuid()}:{os.getgid()}", cfg_dir], check=False)
    if os.path.isdir(cfg_dir) and not os.access(cfg_dir, os.W_OK):
        subprocess.run(["sudo", "-n", "chown", "-R", f"{os.getuid()}:{os.getgid()}", cfg_dir], check=False)
    conf_path = os.path.join(cfg_dir, "rclone.conf")
    if os.path.exists(conf_path) and not os.access(conf_path, os.W_OK):
        subprocess.run(["sudo", "-n", "chown", f"{os.getuid()}:{os.getgid()}", conf_path], check=False)
    cp = configparser.RawConfigParser()
    if os.path.exists(conf_path):
        cp.read(conf_path, encoding="utf-8")
    if not cp.has_section(rname):
        cp.add_section(rname)
    cp.set(rname, "type", rtype)
    if rtype == "drive":
        cp.set(rname, "scope", "drive")
    if cid.strip():
        cp.set(rname, "client_id", cid.strip())
    if csec:
        cp.set(rname, "client_secret", csec)
    cp.set(rname, "token", token_json)
    with open(conf_path, "w", encoding="utf-8") as f:
        cp.write(f)
    try:
        os.chmod(conf_path, 0o600)
    except OSError:
        pass


def modal_choice(stdscr: Any, title: str, subtitle: str, options: list[tuple[str, str]]) -> str | None:
    """Centered modal selector returning the chosen option key or None on cancel."""
    max_y, max_x = stdscr.getmaxyx()
    w = min(max(58, max_x - 8), 84)
    h = len(options) + 6
    win = curses.newwin(h, w, max(1, (max_y - h) // 2), max(2, (max_x - w) // 2))
    win.keypad(True)
    idx = 0

    while True:
        win.erase()
        win.box()
        win.addnstr(1, 2, title, w - 4, curses.A_BOLD)
        win.addnstr(2, 2, subtitle, w - 4, curses.A_DIM)
        for i, (_, label) in enumerate(options):
            attr = curses.A_REVERSE if i == idx else curses.A_NORMAL
            win.addnstr(4 + i, 2, f" {label}".ljust(w - 4), w - 4, attr)
        win.refresh()

        ch = win.get_wch()
        if ch in ("\x1b", "q", "Q", curses.KEY_LEFT):
            return None
        if ch in (curses.KEY_UP, "k"):
            idx = (idx - 1) % len(options)
        elif ch in (curses.KEY_DOWN, "j"):
            idx = (idx + 1) % len(options)
        elif ch in ("\n", "\r", curses.KEY_ENTER):
            return options[idx][0]


def rclone_tui_connect(stdscr: Any, state_file: str, state: dict[str, Any], install_script: str) -> None:
    """In-TUI Cloud Provider picker + host-network OAuth so 127.0.0.1:53682 works in browser."""
    providers = [
        ("drive", "Google Drive (OAuth via host browser)"),
        ("dropbox", "Dropbox (OAuth via host browser)"),
        ("onedrive", "Microsoft OneDrive (OAuth via host browser)"),
        ("box", "Box (OAuth via host browser)"),
        ("pcloud", "pCloud (OAuth via host browser)"),
        ("iclouddrive", "Apple iCloud Drive (interactive 2FA CLI)"),
        ("s3", "Amazon S3 / Compatible (interactive CLI)"),
        ("custom", "Full Rclone Menu (All 60+ providers on host network)"),
    ]

    max_y, max_x = stdscr.getmaxyx()
    picked_type = modal_choice(
        stdscr,
        "Rclone Cloud Storage Setup (--network host OAuth)",
        "Select provider (Enter to connect, Esc/q/Left to cancel):",
        providers,
    )
    if not picked_type:
        return

    if picked_type in ("iclouddrive", "s3", "custom"):
        if install_script:
            run_in_tui_shell(stdscr, state_file, state, install_script, "rclone")
        return

    rname = modal_input(stdscr, f"Remote name for {picked_type} (any label, e.g. {picked_type})", picked_type)
    if rname is None or not rname.strip():
        return
    rname = rname.strip().rstrip(":")

    oauth_mode = modal_choice(
        stdscr,
        f"OAuth Credentials for '{rname}' ({picked_type})",
        "Built-in Rclone OAuth needs no API keys. Custom is optional:",
        [
            ("builtin", "Use built-in Rclone OAuth (Recommended - zero setup)"),
            ("custom", "Enter custom OAuth Client ID & Secret (advanced)"),
        ],
    )
    if oauth_mode is None:
        return

    cid = ""
    csec = ""
    if oauth_mode == "custom":
        cid_in = modal_input(stdscr, "Custom OAuth Client ID (e.g. ...apps.googleusercontent.com)", "")
        if cid_in is None:
            return
        cid = cid_in.strip()
        if cid and picked_type == "drive" and not cid.endswith(".apps.googleusercontent.com"):
            show_popup_box(
                stdscr,
                "Invalid Google Drive OAuth Client ID",
                [
                    f"Entered Client ID '{cid}' is not a Google OAuth Client ID.",
                    "Google Drive Client IDs end with '.apps.googleusercontent.com'.",
                    "(Entering a username/name causes Google Error 401: invalid_client.)",
                    "",
                    "Retry and select 'Use built-in Rclone OAuth' for zero-config login.",
                ],
                wait_key=True,
            )
            return
        if cid:
            csec_in = modal_input(stdscr, "Custom OAuth Client Secret (leave empty if none)", "", secret=True)
            if csec_in is None:
                return
            csec = csec_in.strip()

    docker_cmd = get_docker_cmd(stdscr)
    if not docker_cmd:
        return

    cname = "mhs-rclone-auth"
    subprocess.run(docker_cmd + ["rm", "-f", cname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    auth_cmd = docker_cmd + ["run", "--rm", "--name", cname, "--network", "host", "rclone/rclone:1.69.1", "authorize", picked_type]
    if cid:
        auth_cmd.append(cid)
        if csec:
            auth_cmd.append(csec)

    proc = subprocess.Popen(auth_cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    q_lines: queue.Queue[str] = queue.Queue()

    def _rclone_reader() -> None:
        assert proc.stdout is not None
        for raw in proc.stdout:
            q_lines.put(raw.rstrip("\n"))
        q_lines.put("__EOF__")

    threading.Thread(target=_rclone_reader, daemon=True).start()

    out_lines: list[str] = []
    oauth_url = ""
    opened = False
    token_json = ""
    got_end_paste = False

    w2 = min(max(60, max_x - 6), 92)
    h2 = 14
    win2 = curses.newwin(h2, w2, max(1, (max_y - h2) // 2), max(2, (max_x - w2) // 2))
    win2.keypad(True)
    win2.nodelay(True)

    spinner = ["|", "/", "-", "\\"]
    tick = 0
    start_ts = time.monotonic()
    try:
        while True:
            done_eof = False
            while True:
                try:
                    ln = q_lines.get_nowait()
                except queue.Empty:
                    break
                if ln == "__EOF__":
                    done_eof = True
                    break
                out_lines.append(ln)
                m = re.search(r"http://127\.0\.0\.1:53682/\S+", ln)
                if m:
                    oauth_url = m.group(0)
                    if not opened and shutil.which("xdg-open"):
                        opened = True
                        subprocess.Popen(["xdg-open", oauth_url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                stripped = ln.strip()
                if stripped.startswith("{") and "access_token" in stripped:
                    token_json = stripped
                if "End paste" in stripped:
                    got_end_paste = True

            elapsed = int(time.monotonic() - start_ts)
            spin_ch = spinner[tick % len(spinner)]
            tick += 1
            win2.erase()
            win2.box()
            win2.addnstr(1, 2, f"[{spin_ch}] Authorizing '{rname}' ({picked_type}) via Host Network ({elapsed}s)", w2 - 4, curses.A_BOLD)
            if oauth_url:
                win2.addnstr(3, 2, f"Browser URL: {oauth_url}", w2 - 4)
                win2.addnstr(4, 2, "Opened browser automatically ('o' re-open, Esc or q to cancel).", w2 - 4, curses.A_DIM)
            else:
                win2.addnstr(3, 2, f"[{spin_ch}] Starting Rclone OAuth listener on 127.0.0.1:53682...", w2 - 4)
            for i, ln in enumerate(out_lines[-(h2 - 8):]):
                win2.addnstr(6 + i, 2, ln, w2 - 4, curses.A_DIM)
            win2.refresh()

            if done_eof or (got_end_paste and token_json) or proc.poll() is not None:
                break

            try:
                ch = win2.get_wch()
                if ch in ("\x1b", "q", "Q"):
                    subprocess.run(docker_cmd + ["rm", "-f", cname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
                    return
                if ch in ("o", "O") and oauth_url and shutil.which("xdg-open"):
                    subprocess.Popen(["xdg-open", oauth_url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            except curses.error:
                pass
            time.sleep(0.15)
    finally:
        win2.nodelay(False)
        if proc.poll() is None:
            subprocess.run(docker_cmd + ["rm", "-f", cname], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)

    if not token_json:
        show_popup_box(stdscr, "Rclone Auth Failed", out_lines[-10:] or ["No OAuth token received."])
        return

    win2.erase()
    win2.box()
    win2.addnstr(1, 2, f"Saving remote '{rname}:' ({picked_type})...", w2 - 4, curses.A_BOLD)
    win2.refresh()

    repo_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    cfg_dir = os.path.join(repo_root, "data", "rclone", "config")
    saved_ok = False
    err_msg = ""
    try:
        save_rclone_remote_ini(cfg_dir, rname, picked_type, token_json, cid, csec)
        saved_ok = True
    except PermissionError:
        os.makedirs(cfg_dir, exist_ok=True)
        create_cmd = docker_cmd + [
            "run", "--rm", "--network", "host",
            "-v", f"{cfg_dir}:/config/rclone",
            "rclone/rclone:1.69.1", "config", "create", "--non-interactive", rname, picked_type,
            f"token={token_json}",
        ]
        if cid.strip():
            create_cmd.append(f"client_id={cid.strip()}")
            if csec:
                create_cmd.append(f"client_secret={csec}")
        if picked_type == "drive":
            create_cmd.append("scope=drive")
        try:
            res = subprocess.run(create_cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=15, check=False)
            saved_ok = res.returncode == 0
            err_msg = res.stderr or res.stdout or "Failed to write rclone.conf"
        except Exception as exc:
            err_msg = str(exc)

    if saved_ok:
        if "rclone" not in parse_csv(state["APPS_LIST"]):
            state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], "rclone")
            recompute_dependents(state)
        show_popup_box(stdscr, "Cloud Remote Added!", [
            f"Remote '{rname}:' ({picked_type}) saved to ./data/rclone/config/rclone.conf",
            f"Use Rclone WebUI or 'rclone mount' into {state.get('CLOUD_DATA_DIR', os.path.expanduser('~/cloud'))} after starting.",
        ])
    else:
        show_popup_box(stdscr, "Save Remote Error", [err_msg])


def build_right_items(sec_id: str, state: dict[str, Any]) -> list[tuple[str, str]]:
    svcs = parse_csv(state["APPS_LIST"])
    if sec_id == "dashboard":
        cur = state["DASHBOARD"]
        return [
            ("dash:glance", f"{'(*)' if cur == 'glance' else '( )'} glance  - 3-col Home (Hot News, Jellyfin, Navidrome, Self-Hosted)"),
            ("dash:homarr", f"{'(*)' if cur == 'homarr' else '( )'} homarr  - ghcr.io/homarr-labs/homarr"),
            ("dash:homer", f"{'(*)' if cur == 'homer' else '( )'} homer   - b4bz/homer"),
            ("dash:none", f"{'(*)' if cur == 'none' else '( )'} none    - headless services only"),
            ("info", ""),
            ("info", f"Live Dashboard URL : {state.get('_DASH_URL', '')}"),
        ]
    if sec_id == "services":
        rows = [
            (f"svc:{k}", f"[{'x' if k in svcs else ' '}] {k:<10} - {desc}")
            for k, desc in ALL_SERVICES
        ]
        rows.append(("svc_all", ">> Select ALL services"))
        rows.append(("svc_none", ">> Clear ALL services"))
        rows.append(("info", f"Effective Bind IP  : {state.get('SERVICE_BIND_IP', '0.0.0.0')} | Caddy: {state.get('USE_CADDY', '0')}"))
        return rows
    if sec_id == "local_dns":
        dom = state["HOMELAB_DOMAIN"]
        um = state.get("URL_MODE", "direct")
        hm = state["WRITE_HOSTS_MODE"]
        hm_label = "yes (/etc/hosts)" if hm == "enable" else ("no" if hm == "skip" else "auto when custom-dns")
        dns_hint = (
            f"Active Local DNS   : http://home.{dom}, http://jellyfin.{dom}, http://navidrome.{dom}"
            if (um == "custom-dns" and dom != "localhost")
            else f"Note: URL Mode is 'direct' ({state['HOST_IP']}:port). Select a Domain below to activate *.<domain>."
        )
        return [
            ("um_direct", f"{'(*)' if um == 'direct' else '( )'} URL Mode: direct     (IP:port / Tailscale HTTPS - home LAN & Tailscale VPN)"),
            ("um_dns", f"{'(*)' if um == 'custom-dns' else '( )'} URL Mode: custom-dns (*.{dom} via Caddy reverse proxy + /etc/hosts)"),
            ("dns:home.arpa", f"{'(*)' if dom == 'home.arpa' else '( )'} Domain: home.arpa     (auto-activates custom-dns + /etc/hosts)"),
            ("dns:mylab.lan", f"{'(*)' if dom == 'mylab.lan' else '( )'} Domain: mylab.lan"),
            ("dns:homelab.local", f"{'(*)' if dom == 'homelab.local' else '( )'} Domain: homelab.local"),
            ("dns_custom", f"Custom any-name domain  (current: {dom})"),
            ("dns:localhost", f"{'(*)' if dom == 'localhost' else '( )'} Domain: localhost     (resets URL Mode to direct)"),
            ("dns_hosts", f"Write /etc/hosts entries : {hm_label}"),
            ("info", dns_hint),
            ("info", f"Live Dashboard Link: {state.get('_DASH_URL', '')}"),
            ("info", f"Live Jellyfin Link : {state.get('_JELLYFIN_URL', '')}"),
            ("info", f"Live Navidrome Link: {state.get('_NAVIDROME_URL', '')}"),
        ]
    if sec_id == "network":
        return [
            ("net_host_ip", f"Host IP           : {state['HOST_IP']}"),
            ("net_subnet", f"homelab_net CIDR  : {state['HOMELAB_SUBNET']}"),
            ("net_glance_port", f"Glance Port       : {state['GLANCE_PORT']}  -> {state.get('_DASH_URL', '')}"),
            ("net_caddy_http", f"Caddy HTTP Port   : {state['CADDY_HTTP_PORT']}"),
            ("net_caddy_https", f"Caddy HTTPS Port  : {state['CADDY_HTTPS_PORT']}"),
            ("net_jellyfin", f"Jellyfin Port     : {state['JELLYFIN_PORT']}  -> {state.get('_JELLYFIN_URL', '')}"),
            ("net_navidrome", f"Navidrome Port    : {state['NAVIDROME_PORT']}  -> {state.get('_NAVIDROME_URL', '')}"),
            ("net_rclone", f"Rclone WebUI Port : {state['RCLONE_PORT']}  -> {state.get('_RCLONE_URL', '')}"),
            ("net_scrutiny", f"Scrutiny Port     : {state['SCRUTINY_PORT']}  -> {state.get('_SCRUTINY_URL', '')}"),
        ]
    if sec_id == "glance_widgets":
        jf_status = "configured" if state["JELLYFIN_API_KEY"] else "auto-capture after install"
        nd_status = f"configured ({state['NAVIDROME_USER']})" if (state["NAVIDROME_USER"] and state["NAVIDROME_PASS"]) else "auto-setup/capture after install"
        w_label = state.get("GLANCE_WEATHER_LABEL") or state["GLANCE_WEATHER_LOCATION"]
        return [
            ("act_glance_refresh", "==> Auto-Capture Jellyfin/Navidrome APIs & Start/Reload Glance Now"),
            ("gw_location", f"Weather Location (Worldwide Search) : {w_label}"),
            ("gw_units", f"Weather Units (metric / imperial)   : {state['GLANCE_WEATHER_UNITS']}"),
            ("gw_clock", f"Clock Time Format (24h / 12h)       : {state['GLANCE_HOUR_FORMAT']}"),
            ("gw_cal", f"Calendar Week Starts (monday/sunday): {state['GLANCE_FIRST_DAY']}"),
            ("gw_news", f"Hot News Preset / Custom RSS URL    : {state['GLANCE_NEWS_FEEDS']}"),
            ("gw_comm", f"Community Feeds (selfh+dev/dev/URL) : {state.get('GLANCE_COMMUNITY_FEEDS', 'selfh+dev')}"),
            ("gw_jf", f"Jellyfin Videos API Key             : {jf_status}"),
            ("gw_nd", f"Navidrome Music Login (Market slot) : {nd_status}"),
            ("info", "Glance always configures & starts LAST so API keys auto-connect."),
        ]
    if sec_id == "paths":
        return [
            ("path_jf", f"Jellyfin Media Dir    : {state['JELLYFIN_MEDIA_DIR']}"),
            ("path_nd_m", f"Navidrome Music Dir   : {state['NAVIDROME_MUSIC_DIR']}"),
            ("path_nd_p", f"Navidrome Playlists   : {state['NAVIDROME_PLAYLISTS_DIR']}"),
            ("path_cloud", f"Rclone Cloud Data Dir : {state['CLOUD_DATA_DIR']}"),
            ("path_tz", f"Container Timezone    : {state['TZ_VAL']}"),
            ("path_puid", f"Container PUID        : {state['PUID']}"),
            ("path_pgid", f"Container PGID        : {state['PGID']}"),
        ]
    if sec_id == "tailscale":
        return [
            ("ts_toggle", f"Tailscale Host VPN     : {state['TAILSCALE_MODE']} (toggling updates Host IP & URLs)"),
            ("ts_qr", f"Login with QR (--qr)   : {'enabled' if state['TAILSCALE_USE_QR'] == '1' else 'disabled'}"),
            ("ts_ssh", f"Tailscale SSH (--ssh)  : {'enabled' if state['TAILSCALE_SSH'] == '1' else 'disabled'}"),
            ("ts_key", f"Tailscale Auth Key     : {'set' if state['TAILSCALE_AUTHKEY'] else 'none'}"),
            ("ts_serve", f"Tailscale HTTPS Serve  : {state['TAILSCALE_SERVE_MODE']} (links HTTPS to services)"),
            ("act_tailscale", "==> Connect / Refresh Tailscale Now (runs tailscale up inside TUI)"),
            ("info", f"Detected Tailscale IP  : {state.get('TAILSCALE_IP') or 'not connected yet'}"),
            ("info", f"Detected MagicDNS      : {state.get('TAILSCALE_DNS') or 'not connected yet'}"),
            ("info", f"Linked Host IP / URL   : {state['HOST_IP']} -> {state.get('_DASH_URL', '')}"),
        ]
    if sec_id == "rclone_cloud":
        return [
            ("act_rclone", "==> Authenticate / Mount Cloud Remotes Now (Google Drive, Dropbox, iCloud, S3)"),
            ("path_cloud", f"Shared Cloud Dir       : {state['CLOUD_DATA_DIR']} (/cloud inside Jellyfin & Navidrome)"),
            ("cred_rc_user", f"Rclone WebUI User      : {state['RCLONE_USER']}"),
            ("cred_rc_pass", f"Rclone WebUI Pass      : {'custom set' if state['RCLONE_PASS'] else 'auto-generated'}"),
            ("info", f"Rclone WebUI URL       : {state.get('_RCLONE_URL', '')}"),
        ]
    if sec_id == "lazydocker":
        return [
            ("ld_toggle", f"[{'x' if state['LAZYDOCKER_MODE'] == 'enable' else ' '}] Install LazyDocker TUI on host (no extra container)"),
        ]
    if sec_id == "credentials":
        return [
            ("cred_rc_user", f"Rclone WebUI User    : {state['RCLONE_USER']}"),
            ("cred_rc_pass", f"Rclone WebUI Pass    : {'custom set' if state['RCLONE_PASS'] else 'auto-generated'}"),
            ("cred_jf_key", f"Jellyfin API Key     : {'set' if state['JELLYFIN_API_KEY'] else 'unset'}"),
            ("cred_nd_user", f"Navidrome Username   : {state['NAVIDROME_USER'] or 'unset'}"),
            ("cred_nd_pass", f"Navidrome Password   : {'set' if state['NAVIDROME_PASS'] else 'unset'}"),
        ]
    if sec_id == "qr_codes":
        return [
            ("qr_toggle", f"[{'x' if state['QR_LOGIN_ENABLED'] == '1' else ' '}] Auto-show Homelab Hub / Tailscale QR after install"),
            ("act_qr", "==> Show Phone Connect QR & Mobile App Endpoints Now (Tailscale / Dashboard / Symfonium)"),
            ("info", f"Phone Hub QR Target    : {state.get('_DASH_URL', '')}"),
            ("info", f"Symfonium (Navidrome)  : {state.get('_NAVIDROME_URL', '')}"),
            ("info", f"Jellyfin App Server    : {state.get('_JELLYFIN_URL', '')}"),
        ]
    if sec_id == "action_install":
        return [
            ("do_install", f"==> Install & Start ({state['DASHBOARD']} + {state['APPS_LIST'] or 'none'})"),
            ("info", f"    URL Mode: {state.get('URL_MODE', 'direct')} | Host IP: {state['HOST_IP']}"),
            ("info", f"    Dashboard: {state.get('_DASH_URL', '')} | Jellyfin: {state.get('_JELLYFIN_URL', '')}"),
            ("info", f"    Symfonium/Navidrome: {state.get('_NAVIDROME_URL', '')}"),
            ("info", "    Runs completely inside TUI + shows highlighted logins & config summary."),
        ]
    if sec_id == "summary":
        return [
            ("act_summary", "==> Open Highlighted Credentials, Config Glimpse & Phone QR Viewer"),
            ("info", f"    Dashboard: {state['DASHBOARD']} -> {state.get('_DASH_URL', '')}"),
            ("info", f"    Services : {state.get('APPS_LIST') or 'none'} | Mode: {state.get('URL_MODE', 'direct')}"),
            ("info", f"    Jellyfin : user={state.get('JELLYFIN_USER') or 'admin'} | key={'set' if state.get('JELLYFIN_API_KEY') else 'auto'}"),
            ("info", f"    Navidrome: user={state.get('NAVIDROME_USER') or 'auto'} | pass={'set' if state.get('NAVIDROME_PASS') else 'auto'}"),
            ("info", f"    Rclone   : user={state.get('RCLONE_USER') or 'admin'} | pass={'set' if state.get('RCLONE_PASS') else 'auto'}"),
        ]
    if sec_id == "action_dry":
        return [
            ("do_dry", "==> Generate .env & configs only (SKIP_UP=1)"),
        ]
    return [("do_quit", "==> Exit installer without modifying anything")]


def build_summary_rows(state: dict[str, Any], include_qr: bool = True) -> list[tuple[str, str]]:
    """Build highlighted credentials, important config glimpse, and URLs/QR for TUI summary."""
    svcs = parse_csv(state.get("APPS_LIST", ""))
    rows: list[tuple[str, str]] = []

    rows.append(("header", "=== HIGHLIGHTED LOGINS & PASSWORDS ==="))
    if "jellyfin" in svcs:
        ju = state.get("JELLYFIN_USER") or "admin"
        jp = state.get("JELLYFIN_PASS") or "[existing / set in Jellyfin web]"
        jk = state.get("JELLYFIN_API_KEY") or "[pending wizard/auto-capture]"
        rows.append(("cred", f"  Jellyfin Login   : User = {ju}  |  Pass = {jp}"))
        rows.append(("cred", f"  Jellyfin API Key : {jk}"))
    if "navidrome" in svcs:
        nu = state.get("NAVIDROME_USER") or "[auto on install]"
        np = state.get("NAVIDROME_PASS") or "[auto on install]"
        rows.append(("cred", f"  Navidrome/Symph. : User = {nu}  |  Pass = {np}"))
    if "rclone" in svcs:
        ru = state.get("RCLONE_USER") or "admin"
        rp = state.get("RCLONE_PASS") or "[auto on install]"
        rows.append(("cred", f"  Rclone WebUI     : User = {ru}  |  Pass = {rp}"))
    if not any(x in svcs for x in ("jellyfin", "navidrome", "rclone")):
        rows.append(("norm", "  (No password-protected services selected)"))

    rows.append(("norm", ""))
    rows.append(("header", "=== GLIMPSE OF CONFIG (ALL IMPORTANT SETTINGS) ==="))
    rows.append(("norm", f"  Dashboard        : {state.get('DASHBOARD', 'glance')} -> {state.get('_DASH_URL', '')}"))
    rows.append(("norm", f"  Active Services  : {state.get('APPS_LIST') or 'none'}"))
    rows.append(("norm", f"  URL Mode & Bind  : {state.get('URL_MODE', 'direct')} (SERVICE_BIND_IP={state.get('SERVICE_BIND_IP', '0.0.0.0')})"))
    dom = state.get("HOMELAB_DOMAIN", "home.arpa")
    dom_note = "" if state.get("URL_MODE") == "custom-dns" else " (switch URL Mode -> custom-dns to use *." + dom + ")"
    rows.append(("norm", f"  Host IP / Domain : {state.get('HOST_IP', '127.0.0.1')} | Domain={dom}{dom_note}"))
    if state.get("URL_MODE") == "custom-dns" and dom != "localhost":
        rows.append(("url", f"  Local DNS URLs   : http://home.{dom} | http://jellyfin.{dom} | http://navidrome.{dom}"))
    if state.get("TAILSCALE_DNS") or state.get("TAILSCALE_MODE") == "enable":
        rows.append(("norm", f"  Tailscale VPN    : {state.get('TAILSCALE_MODE')} | DNS={state.get('TAILSCALE_DNS') or 'pending'} | Serve={state.get('TAILSCALE_SERVE_ENABLED', '0')}"))
    rows.append(("norm", f"  Glance Location  : {state.get('GLANCE_WEATHER_LABEL') or state.get('GLANCE_WEATHER_LOCATION')} ({state.get('GLANCE_WEATHER_UNITS')}, {state.get('GLANCE_HOUR_FORMAT')}, {state.get('GLANCE_FIRST_DAY')})"))
    rows.append(("norm", f"  Media / Cloud    : Videos={state.get('JELLYFIN_MEDIA_DIR')} | Music={state.get('NAVIDROME_MUSIC_DIR')} | Cloud={state.get('CLOUD_DATA_DIR')}"))

    rows.append(("norm", ""))
    rows.append(("header", "=== REACHABLE ENDPOINTS & PHONE HUB QR ==="))
    if state.get("_DASH_URL") and state.get("_DASH_URL") != "(none)":
        rows.append(("url", f"  Dashboard (Hub)       : {state.get('_DASH_URL')}"))
    if "jellyfin" in svcs:
        rows.append(("url", f"  Jellyfin Media        : {state.get('_JELLYFIN_URL')}"))
    if "navidrome" in svcs:
        rows.append(("url", f"  Symfonium / Navidrome : {state.get('_NAVIDROME_URL')}"))
    if "rclone" in svcs:
        rows.append(("url", f"  Rclone Cloud WebUI    : {state.get('_RCLONE_URL')}"))
    if "scrutiny" in svcs:
        rows.append(("url", f"  Scrutiny SMART        : {state.get('_SCRUTINY_URL')}"))

    if include_qr and state.get("QR_LOGIN_ENABLED", "1") == "1":
        dash_url = state.get("_DASH_URL", "")
        if dash_url and dash_url != "(none)" and shutil.which("qrencode"):
            res = subprocess.run(["qrencode", "-t", "UTF8", "-m", "1", dash_url], capture_output=True, text=True, check=False)
            if res.returncode == 0 and res.stdout:
                rows.append(("norm", ""))
                rows.append(("header", f"  Phone Connect QR ({dash_url}):"))
                for qline in res.stdout.splitlines():
                    rows.append(("qr", f"  {qline}"))
    return rows


def show_final_summary_tui(stdscr: Any, state: dict[str, Any], header_title: str = "Setup Complete - Logins, Config & QR") -> str:
    """Scrollable highlighted summary screen inside curses. Returns 'r' (menu) or 'q' (exit)."""
    rows = build_summary_rows(state, include_qr=True)
    scroll = 0
    while True:
        max_y, max_x = stdscr.getmaxyx()
        w = max(50, max_x - 2)
        h = max(12, max_y - 2)
        win = curses.newwin(h, w, 1, 1)
        win.keypad(True)
        win.erase()
        win.box()
        win.addnstr(0, 2, f" {header_title} ", w - 4, curses.A_BOLD | (curses.color_pair(3) if curses.has_colors() else 0))

        view_h = max(4, h - 3)
        max_scroll = max(0, len(rows) - view_h)
        scroll = min(max(0, scroll), max_scroll)

        for idx in range(view_h):
            pos = scroll + idx
            if pos >= len(rows):
                break
            tag, text = rows[pos]
            attr = curses.A_NORMAL
            if tag == "header":
                attr = curses.A_BOLD | (curses.color_pair(1) if curses.has_colors() else 0)
            elif tag == "cred":
                attr = curses.A_BOLD | (curses.color_pair(4) if curses.has_colors() else curses.A_REVERSE)
            elif tag == "url":
                attr = curses.color_pair(3) if curses.has_colors() else curses.A_BOLD
            win.addnstr(1 + idx, 1, text, w - 3, attr)

        win.addnstr(h - 1, 2, f" Up/Down/PgUp/PgDn: Scroll ({scroll + 1}/{max(1, len(rows))}) | r/Enter/Esc: Return to TUI | q: Finish & Exit ", w - 4, curses.A_DIM)
        win.refresh()

        ch = win.get_wch()
        if ch in ("q", "Q"):
            return "q"
        if ch in ("r", "R", "\n", "\r", curses.KEY_ENTER, "\x1b"):
            return "r"
        if ch in (curses.KEY_UP, "k"):
            scroll = max(0, scroll - 1)
        elif ch in (curses.KEY_DOWN, "j"):
            scroll = min(max_scroll, scroll + 1)
        elif ch == curses.KEY_PPAGE:
            scroll = max(0, scroll - view_h)
        elif ch == curses.KEY_NPAGE:
            scroll = min(max_scroll, scroll + view_h)


def install_tui_modal(stdscr: Any, state_file: str, state: dict[str, Any], install_script: str, action: str = "install") -> str:
    """Execute install or glance-refresh completely inside curses, then display highlighted summary."""
    # Cache sudo credentials inside TUI before spawning background install thread
    if os.geteuid() != 0 and subprocess.run(["sudo", "-n", "true"], capture_output=True, check=False).returncode != 0:
        pw = modal_input(stdscr, "Enter sudo password for Docker / system setup", "", secret=True)
        if pw is None:
            return "r"
        chk = subprocess.run(["sudo", "-S", "-v"], input=pw + "\n", text=True, capture_output=True, check=False)
        if chk.returncode != 0:
            show_popup_box(stdscr, "Sudo Failed", ["Invalid sudo password."])
            return "r"

    with open(state_file, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)

    proc = subprocess.Popen(
        ["bash", install_script, "--internal-action", action, "--state-file", state_file],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
    )
    q_lines: queue.Queue[str] = queue.Queue()

    def _inst_reader() -> None:
        assert proc.stdout is not None
        for raw in proc.stdout:
            clean = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", raw.rstrip("\n\r"))
            if clean:
                q_lines.put(clean)
        q_lines.put("__EOF__")

    threading.Thread(target=_inst_reader, daemon=True).start()

    logs: list[str] = [f"Starting '{action}' pipeline inside TUI..."]
    spinner = ["|", "/", "-", "\\"]
    tick = 0
    start_ts = time.monotonic()

    max_y, max_x = stdscr.getmaxyx()
    w = max(56, max_x - 4)
    h = max(14, max_y - 4)
    win = curses.newwin(h, w, 2, 2)
    win.keypad(True)
    win.nodelay(True)

    try:
        while True:
            done_eof = False
            while True:
                try:
                    ln = q_lines.get_nowait()
                except queue.Empty:
                    break
                if ln == "__EOF__":
                    done_eof = True
                    break
                logs.append(ln)

            elapsed = int(time.monotonic() - start_ts)
            spin_ch = spinner[tick % len(spinner)]
            tick += 1
            win.erase()
            win.box()
            win.addnstr(1, 2, f"[{spin_ch}] Running '{action}' ({elapsed}s) - Services & Auto-API Capture", w - 4, curses.A_BOLD | (curses.color_pair(1) if curses.has_colors() else 0))
            body_h = max(4, h - 5)
            for i, ln in enumerate(logs[-body_h:]):
                win.addnstr(3 + i, 2, ln, w - 4)
            win.addnstr(h - 2, 2, f"[{spin_ch}] Installing & configuring... please wait", w - 4, curses.A_DIM)
            win.refresh()

            if done_eof and proc.poll() is not None:
                break
            time.sleep(0.15)
    finally:
        win.nodelay(False)

    if proc.returncode != 0:
        show_popup_box(stdscr, f"'{action}' Failed (exit {proc.returncode})", logs[-14:])
        return "r"

    with open(state_file, "r", encoding="utf-8") as f:
        updated = json.load(f)
    state.clear()
    state.update(updated)
    recompute_dependents(state)
    return show_final_summary_tui(stdscr, state, "Setup Complete - Highlighted Logins, Config Glimpse & QR")


def run_tui(stdscr: Any, state: dict[str, Any], state_file: str, install_script: str) -> dict[str, Any]:
    curses.curs_set(0)
    if curses.has_colors():
        curses.start_color()
        curses.use_default_colors()
        curses.init_pair(1, curses.COLOR_CYAN, -1)
        curses.init_pair(2, curses.COLOR_MAGENTA, -1)
        curses.init_pair(3, curses.COLOR_GREEN, -1)
        curses.init_pair(4, curses.COLOR_YELLOW, -1)
    stdscr.keypad(True)
    recompute_dependents(state)

    left_idx = 0
    right_idx = 0
    focus = "left"

    while True:
        recompute_dependents(state)
        max_y, max_x = stdscr.getmaxyx()
        left_w = max(22, min(34, max_x // 4))
        right_w = max(30, max_x - left_w)
        body_h = max(12, max_y - 4)

        stdscr.erase()
        stdscr.addnstr(0, 1, "my-home-server Setup (archinstall split TUI)", max_x - 2, curses.A_BOLD | (curses.color_pair(2) if curses.has_colors() else 0))
        stdscr.addnstr(1, 1, f"Dash: {state['DASHBOARD']} ({state.get('_DASH_URL','')}) | Apps: {state['APPS_LIST'] or 'none'} | Mode: {state.get('URL_MODE','direct')}", max_x - 2, curses.A_DIM)

        left_win = stdscr.derwin(body_h, left_w, 2, 0)
        left_win.box()
        left_win.addnstr(0, 2, " Menu ", left_w - 4, curses.A_BOLD | (curses.color_pair(1) if focus == "left" and curses.has_colors() else 0))
        for i, (_, title) in enumerate(LEFT_SECTIONS):
            if i + 2 >= body_h:
                break
            attr = curses.A_REVERSE if i == left_idx else curses.A_NORMAL
            if i == left_idx and focus == "right":
                attr = curses.A_BOLD | (curses.color_pair(1) if curses.has_colors() else 0)
            left_win.addnstr(i + 1, 1, f" {title}".ljust(left_w - 2), left_w - 2, attr)

        sec_id, sec_title = LEFT_SECTIONS[left_idx]
        right_items = build_right_items(sec_id, state)
        if right_idx >= len(right_items):
            right_idx = max(0, len(right_items) - 1)

        right_win = stdscr.derwin(body_h, right_w, 2, left_w)
        right_win.box()
        right_win.addnstr(0, 2, f" {sec_title} ", right_w - 4, curses.A_BOLD | (curses.color_pair(3) if focus == "right" and curses.has_colors() else 0))
        for i, (key, text) in enumerate(right_items):
            if i + 2 >= body_h:
                break
            attr = curses.A_DIM if key == "info" else (curses.A_REVERSE if (focus == "right" and i == right_idx) else curses.A_NORMAL)
            right_win.addnstr(i + 1, 2, text.ljust(right_w - 4), right_w - 4, attr)

        stdscr.addnstr(max_y - 1, 1, "Up/Down: Move | Enter/Right/Tab: Select/Run | Space: Toggle | Left/Esc: Back | q: Quit", max_x - 2, curses.A_DIM)
        stdscr.refresh()

        ch = stdscr.get_wch()
        if ch in ("q", "Q"):
            state["_ACTION"] = "quit"
            return state

        if focus == "left":
            if ch in (curses.KEY_UP, "k"):
                left_idx = (left_idx - 1) % len(LEFT_SECTIONS)
                right_idx = 0
            elif ch in (curses.KEY_DOWN, "j"):
                left_idx = (left_idx + 1) % len(LEFT_SECTIONS)
                right_idx = 0
            elif ch in ("\t", curses.KEY_RIGHT, "l"):
                focus = "right"
                right_idx = 0
            elif ch in ("\n", "\r", curses.KEY_ENTER):
                if sec_id == "action_install":
                    if install_script:
                        if install_tui_modal(stdscr, state_file, state, install_script, "install") == "q":
                            state["_ACTION"] = "done"
                            return state
                    else:
                        state["_ACTION"] = "install"
                        return state
                elif sec_id == "summary":
                    if show_final_summary_tui(stdscr, state, "Config Glimpse, Logins & QR") == "q":
                        state["_ACTION"] = "done"
                        return state
                elif sec_id == "action_dry":
                    state["_ACTION"] = "dry"
                    return state
                elif sec_id == "action_quit":
                    state["_ACTION"] = "quit"
                    return state
                else:
                    focus = "right"
                    right_idx = 0
        else:
            if ch in (curses.KEY_LEFT, "h", "\x1b", "\t"):
                focus = "left"
            elif ch in (curses.KEY_UP, "k"):
                right_idx = (right_idx - 1) % max(1, len(right_items))
            elif ch in (curses.KEY_DOWN, "j"):
                right_idx = (right_idx + 1) % max(1, len(right_items))
            elif ch in ("\n", "\r", curses.KEY_ENTER, " ") and right_items:
                act, _ = right_items[right_idx]
                if act == "info":
                    continue
                if act.startswith("dash:"):
                    state["DASHBOARD"] = act.split(":", 1)[1]
                elif act.startswith("svc:"):
                    state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], act.split(":", 1)[1])
                elif act == "svc_all":
                    state["APPS_LIST"] = ",".join(k for k, _ in ALL_SERVICES)
                elif act == "svc_none":
                    state["APPS_LIST"] = ""
                elif act == "um_direct":
                    state["URL_MODE"] = "direct"
                elif act == "um_dns":
                    if state.get("HOMELAB_DOMAIN", "localhost") == "localhost":
                        state["HOMELAB_DOMAIN"] = "home.arpa"
                    state["URL_MODE"] = "custom-dns"
                    if "caddy" not in parse_csv(state["APPS_LIST"]):
                        state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], "caddy")
                    if state.get("WRITE_HOSTS_MODE") == "prompt":
                        state["WRITE_HOSTS_MODE"] = "enable"
                elif act.startswith("dns:"):
                    dom = act.split(":", 1)[1]
                    state["HOMELAB_DOMAIN"] = dom
                    state["DOMAIN_EXPLICIT"] = "1"
                    if dom == "localhost":
                        state["URL_MODE"] = "direct"
                    else:
                        state["URL_MODE"] = "custom-dns"
                        if "caddy" not in parse_csv(state["APPS_LIST"]):
                            state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], "caddy")
                        if state.get("WRITE_HOSTS_MODE") == "prompt":
                            state["WRITE_HOSTS_MODE"] = "enable"
                elif act == "dns_custom":
                    val = modal_input(stdscr, "Custom Free Local Domain (any name)", state["HOMELAB_DOMAIN"])
                    if val is not None and val.strip():
                        state["HOMELAB_DOMAIN"] = val.strip()
                        state["DOMAIN_EXPLICIT"] = "1"
                        if val.strip() != "localhost":
                            state["URL_MODE"] = "custom-dns"
                            if "caddy" not in parse_csv(state["APPS_LIST"]):
                                state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], "caddy")
                            if state.get("WRITE_HOSTS_MODE") == "prompt":
                                state["WRITE_HOSTS_MODE"] = "enable"
                elif act == "dns_hosts":
                    state["WRITE_HOSTS_MODE"] = "skip" if state["WRITE_HOSTS_MODE"] == "enable" else "enable"
                elif act == "net_host_ip":
                    val = modal_input(stdscr, "Host IP", state["HOST_IP"])
                    if val is not None and val.strip():
                        state["HOST_IP"] = val.strip()
                        state["LAN_IP"] = val.strip()
                elif act == "net_subnet":
                    val = modal_input(stdscr, "homelab_net CIDR Subnet", state["HOMELAB_SUBNET"])
                    if val is not None and val.strip():
                        state["HOMELAB_SUBNET"] = val.strip()
                elif act == "net_glance_port":
                    val = modal_input(stdscr, "Glance Port", state["GLANCE_PORT"])
                    if val is not None and val.strip():
                        state["GLANCE_PORT"] = val.strip()
                elif act == "net_caddy_http":
                    val = modal_input(stdscr, "Caddy HTTP Port", state["CADDY_HTTP_PORT"])
                    if val is not None and val.strip():
                        state["CADDY_HTTP_PORT"] = val.strip()
                elif act == "net_caddy_https":
                    val = modal_input(stdscr, "Caddy HTTPS Port", state["CADDY_HTTPS_PORT"])
                    if val is not None and val.strip():
                        state["CADDY_HTTPS_PORT"] = val.strip()
                elif act == "net_jellyfin":
                    val = modal_input(stdscr, "Jellyfin Port", state["JELLYFIN_PORT"])
                    if val is not None and val.strip():
                        state["JELLYFIN_PORT"] = val.strip()
                elif act == "net_navidrome":
                    val = modal_input(stdscr, "Navidrome Port", state["NAVIDROME_PORT"])
                    if val is not None and val.strip():
                        state["NAVIDROME_PORT"] = val.strip()
                elif act == "net_rclone":
                    val = modal_input(stdscr, "Rclone WebUI Port", state["RCLONE_PORT"])
                    if val is not None and val.strip():
                        state["RCLONE_PORT"] = val.strip()
                elif act == "net_scrutiny":
                    val = modal_input(stdscr, "Scrutiny Port", state["SCRUTINY_PORT"])
                    if val is not None and val.strip():
                        state["SCRUTINY_PORT"] = val.strip()
                elif act == "gw_location":
                    picked = location_picker_modal(stdscr, state.get("GLANCE_WEATHER_LABEL", ""), state["GLANCE_WEATHER_LOCATION"])
                    if picked is not None:
                        state["GLANCE_WEATHER_LABEL"], state["GLANCE_WEATHER_LOCATION"] = picked
                elif act == "gw_units":
                    state["GLANCE_WEATHER_UNITS"] = "imperial" if state["GLANCE_WEATHER_UNITS"] == "metric" else "metric"
                elif act == "gw_clock":
                    state["GLANCE_HOUR_FORMAT"] = "12h" if state["GLANCE_HOUR_FORMAT"] == "24h" else "24h"
                elif act == "gw_cal":
                    state["GLANCE_FIRST_DAY"] = "sunday" if state["GLANCE_FIRST_DAY"] == "monday" else "monday"
                elif act == "gw_news":
                    presets = ["world+tech", "tech", "world"]
                    cur_n = state["GLANCE_NEWS_FEEDS"]
                    if ch == " " and cur_n in presets:
                        state["GLANCE_NEWS_FEEDS"] = presets[(presets.index(cur_n) + 1) % len(presets)]
                    else:
                        val = modal_input(stdscr, "Hot News preset (world+tech/tech/world) or RSS URL", cur_n)
                        if val is not None and val.strip():
                            state["GLANCE_NEWS_FEEDS"] = val.strip()
                elif act == "gw_comm":
                    presets = ["selfh+dev", "dev"]
                    cur_c = state.get("GLANCE_COMMUNITY_FEEDS", "selfh+dev")
                    if ch == " " and cur_c in presets:
                        state["GLANCE_COMMUNITY_FEEDS"] = presets[(presets.index(cur_c) + 1) % len(presets)]
                    else:
                        val = modal_input(stdscr, "Community Feeds (selfh+dev / dev / custom RSS URL)", cur_c)
                        if val is not None and val.strip():
                            state["GLANCE_COMMUNITY_FEEDS"] = val.strip()
                elif act in ("gw_jf", "cred_jf_key"):
                    val = modal_input(stdscr, "Jellyfin API Key", state["JELLYFIN_API_KEY"], secret=True)
                    if val is not None:
                        state["JELLYFIN_API_KEY"] = val.strip()
                elif act == "gw_nd":
                    u = modal_input(stdscr, "Navidrome Username", state["NAVIDROME_USER"] or "admin")
                    if u is not None:
                        state["NAVIDROME_USER"] = u.strip()
                        p = modal_input(stdscr, "Navidrome Password", state["NAVIDROME_PASS"], secret=True)
                        if p is not None:
                            state["NAVIDROME_PASS"] = p
                elif act == "path_jf":
                    val = modal_input(stdscr, "Jellyfin Media Directory", state["JELLYFIN_MEDIA_DIR"])
                    if val is not None and val.strip():
                        state["JELLYFIN_MEDIA_DIR"] = val.strip()
                elif act == "path_nd_m":
                    val = modal_input(stdscr, "Navidrome Music Directory", state["NAVIDROME_MUSIC_DIR"])
                    if val is not None and val.strip():
                        state["NAVIDROME_MUSIC_DIR"] = val.strip()
                elif act == "path_nd_p":
                    val = modal_input(stdscr, "Navidrome Playlists Directory", state["NAVIDROME_PLAYLISTS_DIR"])
                    if val is not None and val.strip():
                        state["NAVIDROME_PLAYLISTS_DIR"] = val.strip()
                elif act == "path_cloud":
                    val = modal_input(stdscr, "Rclone Cloud Directory", state["CLOUD_DATA_DIR"])
                    if val is not None and val.strip():
                        state["CLOUD_DATA_DIR"] = val.strip()
                elif act == "path_tz":
                    val = modal_input(stdscr, "Container Timezone", state["TZ_VAL"])
                    if val is not None and val.strip():
                        state["TZ_VAL"] = val.strip()
                elif act == "path_puid":
                    val = modal_input(stdscr, "PUID", state["PUID"])
                    if val is not None and val.strip():
                        state["PUID"] = val.strip()
                elif act == "path_pgid":
                    val = modal_input(stdscr, "PGID", state["PGID"])
                    if val is not None and val.strip():
                        state["PGID"] = val.strip()
                elif act == "ts_toggle":
                    state["TAILSCALE_MODE"] = "skip" if state["TAILSCALE_MODE"] == "enable" else "enable"
                elif act == "ts_qr":
                    state["TAILSCALE_MODE"] = "enable"
                    state["TAILSCALE_USE_QR"] = "0" if state["TAILSCALE_USE_QR"] == "1" else "1"
                elif act == "ts_ssh":
                    state["TAILSCALE_MODE"] = "enable"
                    state["TAILSCALE_SSH"] = "0" if state["TAILSCALE_SSH"] == "1" else "1"
                elif act == "ts_key":
                    state["TAILSCALE_MODE"] = "enable"
                    val = modal_input(stdscr, "Tailscale Auth Key", state["TAILSCALE_AUTHKEY"], secret=True)
                    if val is not None:
                        state["TAILSCALE_AUTHKEY"] = val.strip()
                elif act == "ts_serve":
                    state["TAILSCALE_SERVE_MODE"] = "skip" if state["TAILSCALE_SERVE_MODE"] == "enable" else "enable"
                elif act == "act_tailscale":
                    tailscale_tui_connect(stdscr, state)
                elif act == "act_rclone":
                    rclone_tui_connect(stdscr, state_file, state, install_script)
                elif act == "act_qr":
                    qr_tui_modal(stdscr, state)
                elif act == "act_glance_refresh" and install_script:
                    if install_tui_modal(stdscr, state_file, state, install_script, "glance-refresh") == "q":
                        state["_ACTION"] = "done"
                        return state
                elif act == "act_summary":
                    if show_final_summary_tui(stdscr, state, "Config Glimpse, Logins & QR") == "q":
                        state["_ACTION"] = "done"
                        return state
                elif act == "ld_toggle":
                    state["LAZYDOCKER_MODE"] = "skip" if state["LAZYDOCKER_MODE"] == "enable" else "enable"
                elif act == "cred_rc_user":
                    val = modal_input(stdscr, "Rclone WebUI Username", state["RCLONE_USER"])
                    if val is not None and val.strip():
                        state["RCLONE_USER"] = val.strip()
                elif act == "cred_rc_pass":
                    val = modal_input(stdscr, "Rclone WebUI Password (empty to auto-generate)", state["RCLONE_PASS"], secret=True)
                    if val is not None:
                        state["RCLONE_PASS"] = val
                elif act == "cred_nd_user":
                    val = modal_input(stdscr, "Navidrome Username", state["NAVIDROME_USER"] or "admin")
                    if val is not None:
                        state["NAVIDROME_USER"] = val.strip()
                elif act == "cred_nd_pass":
                    val = modal_input(stdscr, "Navidrome Password", state["NAVIDROME_PASS"], secret=True)
                    if val is not None:
                        state["NAVIDROME_PASS"] = val
                elif act == "qr_toggle":
                    state["QR_LOGIN_ENABLED"] = "0" if state["QR_LOGIN_ENABLED"] == "1" else "1"
                elif act == "do_install":
                    if install_script:
                        if install_tui_modal(stdscr, state_file, state, install_script, "install") == "q":
                            state["_ACTION"] = "done"
                            return state
                    else:
                        state["_ACTION"] = "install"
                        return state
                elif act == "do_dry":
                    state["_ACTION"] = "dry"
                    return state
                elif act == "do_quit":
                    state["_ACTION"] = "quit"
                    return state


def main() -> int:
    parser = argparse.ArgumentParser(description="archinstall split-pane TUI")
    parser.add_argument("--state-file", required=True, help="JSON state input/output file")
    parser.add_argument("--install-script", default="", help="Path to install.sh for in-TUI actions")
    parser.add_argument("--self-test", action="store_true", help="Run non-TTY internal validation")
    args = parser.parse_args()

    with open(args.state_file, "r", encoding="utf-8") as f:
        state = json.load(f)

    recompute_dependents(state)

    if args.self_test:
        offline = search_locations_worldwide("Bengaluru")
        assert any("Asia/India/Karnataka/Bengaluru" in r["label"] for r in offline)
        assert format_location_path("Asia", "Japan", "Tokyo", "Tokyo") == "Asia/Japan/Tokyo/Tokyo"
        state_copy = dict(state)
        state_copy["TAILSCALE_MODE"] = "enable"
        state_copy["TAILSCALE_IP"] = "100.99.88.77"
        state_copy["TAILSCALE_DNS"] = "node.ts.net"
        state_copy["TAILSCALE_SERVE_MODE"] = "enable"
        recompute_dependents(state_copy)
        assert state_copy["HOST_IP"] == "100.99.88.77"
        assert state_copy["_NAVIDROME_URL"] == "https://node.ts.net:4533"
        state_copy["TAILSCALE_MODE"] = "skip"
        recompute_dependents(state_copy)
        assert state_copy["HOST_IP"] == state["HOST_IP"]
        items = build_right_items("glance_widgets", state)
        assert any(k == "gw_clock" for k, _ in items)
        assert any(k == "gw_cal" for k, _ in items)
        sec_ids = [s[0] for s in LEFT_SECTIONS]
        assert sec_ids.index("glance_widgets") > sec_ids.index("action_install")
        srows = build_summary_rows(state, include_qr=False)
        assert any(tag == "cred" and "Navidrome" in txt for tag, txt in srows)
        assert any("GLIMPSE OF CONFIG" in txt for _, txt in srows)
        import tempfile
        with tempfile.TemporaryDirectory() as td:
            save_rclone_remote_ini(td, "drive", "drive", '{"access_token":"tok"}')
            txt = open(os.path.join(td, "rclone.conf"), encoding="utf-8").read()
            assert "[drive]" in txt and "scope = drive" in txt and "access_token" in txt
        print("tui.py self-test OK")
        return 0

    os.environ.setdefault("ESCDELAY", "25")
    updated = curses.wrapper(run_tui, state, args.state_file, args.install_script)
    with open(args.state_file, "w", encoding="utf-8") as f:
        json.dump(updated, f, indent=2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
