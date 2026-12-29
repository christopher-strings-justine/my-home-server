#!/usr/bin/env python3
"""Archinstall-style split-pane curses TUI (1/4 left categories, 3/4 right submenu)."""

from __future__ import annotations

import argparse
import curses
import json
import sys
import urllib.parse
import urllib.request
from typing import Any

# Country code -> Continent mapping for Open-Meteo worldwide search results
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

# Offline worldwide catalog in Continent/Country/State/City format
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
    ("caddy", "Caddy Reverse Proxy (subdomains + Tailscale HTTPS)"),
    ("pihole", "Pi-hole v6 DNS Ad-Blocker (free wildcard DNS)"),
    ("jellyfin", "Jellyfin Media Server"),
    ("navidrome", "Navidrome Music Server"),
    ("scrutiny", "Scrutiny S.M.A.R.T. Disk Health"),
    ("rclone", "Rclone Cloud Disks (Drive, Dropbox, iCloud, S3)"),
]

LEFT_SECTIONS = [
    ("dashboard", "Dashboard"),
    ("services", "Services"),
    ("local_dns", "Free Local DNS"),
    ("network", "Network & Ports"),
    ("glance_widgets", "Glance Widgets"),
    ("paths", "Media & Paths"),
    ("tailscale", "Tailscale VPN"),
    ("lazydocker", "LazyDocker TUI"),
    ("credentials", "Credentials"),
    ("qr_codes", "QR Code Logins"),
    ("action_install", "Install & Start"),
    ("action_dry", "Dry-run (.env)"),
    ("action_quit", "Quit"),
]


def format_location_path(cont: str, country: str, state: str, city: str) -> str:
    parts = [p.strip() for p in (cont, country, state, city) if p and p.strip()]
    return "/".join(parts)


def continent_from_tz_or_cc(timezone_str: str, country_code: str) -> str:
    if timezone_str and "/" in timezone_str:
        prefix = timezone_str.split("/", 1)[0]
        mapping = {
            "Africa": "Africa",
            "Asia": "Asia",
            "Europe": "Europe",
            "Australia": "Oceania",
            "Pacific": "Oceania",
            "America": "North America",
        }
        if country_code.upper() in COUNTRY_TO_CONTINENT:
            return COUNTRY_TO_CONTINENT[country_code.upper()]
        if prefix in mapping:
            return mapping[prefix]
    return COUNTRY_TO_CONTINENT.get(country_code.upper(), "World")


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


def parse_csv(val: str) -> list[str]:
    return [x.strip() for x in val.split(",") if x.strip()]


def toggle_csv(val: str, item: str) -> str:
    items = parse_csv(val)
    if item in items:
        items = [x for x in items if x != item]
    else:
        items.append(item)
    return ",".join(items)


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
    """Worldwide Continent/Country/State/City browser + live search modal."""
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


def build_right_items(sec_id: str, state: dict[str, Any]) -> list[tuple[str, str]]:
    """Return list of (action_key, display_text) for the currently highlighted left section."""
    svcs = parse_csv(state["APPS_LIST"])
    if sec_id == "dashboard":
        cur = state["DASHBOARD"]
        return [
            ("dash:glance", f"{'(*)' if cur == 'glance' else '( )'} glance  - 3-col Home (Hot News, Jellyfin Videos, Navidrome Music)"),
            ("dash:homarr", f"{'(*)' if cur == 'homarr' else '( )'} homarr  - ghcr.io/homarr-labs/homarr"),
            ("dash:homer", f"{'(*)' if cur == 'homer' else '( )'} homer   - b4bz/homer"),
            ("dash:none", f"{'(*)' if cur == 'none' else '( )'} none    - headless services only"),
        ]
    if sec_id == "services":
        rows = [
            (f"svc:{k}", f"[{'x' if k in svcs else ' '}] {k:<10} - {desc}")
            for k, desc in ALL_SERVICES
        ]
        rows.append(("svc_all", ">> Select ALL services"))
        rows.append(("svc_none", ">> Clear ALL services"))
        return rows
    if sec_id == "local_dns":
        dom = state["HOMELAB_DOMAIN"]
        hm = state["WRITE_HOSTS_MODE"]
        hm_label = "yes (/etc/hosts)" if hm == "enable" else ("no" if hm == "skip" else "prompt if needed")
        return [
            ("dns:home.arpa", f"{'(*)' if dom == 'home.arpa' else '( )'} home.arpa      (RFC 8375 free local DNS - recommended)"),
            ("dns:mylab.lan", f"{'(*)' if dom == 'mylab.lan' else '( )'} mylab.lan      (LAN local domain)"),
            ("dns:homelab.local", f"{'(*)' if dom == 'homelab.local' else '( )'} homelab.local  (mDNS local domain)"),
            ("dns_custom", f"Custom any-name domain  (current: {dom})"),
            ("dns:localhost", f"{'(*)' if dom == 'localhost' else '( )'} localhost      (disable custom domain)"),
            ("dns_hosts", f"/etc/hosts fallback when Pi-hole is off : {hm_label}"),
        ]
    if sec_id == "network":
        return [
            ("net_host_ip", f"Host IP           : {state['HOST_IP']}"),
            ("net_subnet", f"homelab_net CIDR  : {state['HOMELAB_SUBNET']}"),
            ("net_glance_port", f"Glance Port       : {state['GLANCE_PORT']}"),
            ("net_caddy_http", f"Caddy HTTP Port   : {state['CADDY_HTTP_PORT']}"),
            ("net_caddy_https", f"Caddy HTTPS Port  : {state['CADDY_HTTPS_PORT']}"),
            ("net_pihole_port", f"Pi-hole Web Port  : {state['PIHOLE_PORT']}"),
            ("net_pihole_dns", f"Pi-hole DNS Port  : {state['PIHOLE_DNS_PORT']}"),
            ("net_jellyfin", f"Jellyfin Port     : {state['JELLYFIN_PORT']}"),
            ("net_navidrome", f"Navidrome Port    : {state['NAVIDROME_PORT']}"),
            ("net_rclone", f"Rclone WebUI Port : {state['RCLONE_PORT']}"),
            ("net_scrutiny", f"Scrutiny Port     : {state['SCRUTINY_PORT']}"),
        ]
    if sec_id == "glance_widgets":
        jf_status = "configured" if state["JELLYFIN_API_KEY"] else "unset"
        nd_status = f"configured ({state['NAVIDROME_USER']})" if (state["NAVIDROME_USER"] and state["NAVIDROME_PASS"]) else "unset"
        w_label = state.get("GLANCE_WEATHER_LABEL") or state["GLANCE_WEATHER_LOCATION"]
        return [
            ("gw_location", f"Weather Location (Worldwide Search) : {w_label}"),
            ("gw_units", f"Weather Units (metric / imperial)   : {state['GLANCE_WEATHER_UNITS']}"),
            ("gw_clock", f"Clock Time Format (24h / 12h)       : {state['GLANCE_HOUR_FORMAT']}"),
            ("gw_cal", f"Calendar Week Starts (monday/sunday): {state['GLANCE_FIRST_DAY']}"),
            ("gw_news", f"Hot News Preset / Custom RSS URL    : {state['GLANCE_NEWS_FEEDS']}"),
            ("gw_reddit", f"Reddit Communities                  : {state['GLANCE_SUBREDDITS']}"),
            ("gw_jf", f"Jellyfin Videos API Key             : {jf_status}"),
            ("gw_nd", f"Navidrome Music Login (Market slot) : {nd_status}"),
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
            ("ts_toggle", f"Tailscale Host VPN     : {state['TAILSCALE_MODE']}"),
            ("ts_qr", f"Login with QR (--qr)   : {'enabled' if state['TAILSCALE_USE_QR'] == '1' else 'disabled'}"),
            ("ts_ssh", f"Tailscale SSH (--ssh)  : {'enabled' if state['TAILSCALE_SSH'] == '1' else 'disabled'}"),
            ("ts_key", f"Tailscale Auth Key     : {'set' if state['TAILSCALE_AUTHKEY'] else 'none'}"),
            ("ts_serve", f"Tailscale HTTPS Serve  : {state['TAILSCALE_SERVE_MODE']}"),
        ]
    if sec_id == "lazydocker":
        return [
            ("ld_toggle", f"[{'x' if state['LAZYDOCKER_MODE'] == 'enable' else ' '}] Install LazyDocker TUI on host (no extra container)"),
        ]
    if sec_id == "credentials":
        return [
            ("cred_pihole", f"Pi-hole Web Password : {'custom set' if state['PIHOLE_PASSWORD'] else 'auto-generated'}"),
            ("cred_rc_user", f"Rclone WebUI User    : {state['RCLONE_USER']}"),
            ("cred_rc_pass", f"Rclone WebUI Pass    : {'custom set' if state['RCLONE_PASS'] else 'auto-generated'}"),
            ("cred_jf_key", f"Jellyfin API Key     : {'set' if state['JELLYFIN_API_KEY'] else 'unset'}"),
            ("cred_nd_user", f"Navidrome Username   : {state['NAVIDROME_USER'] or 'unset'}"),
            ("cred_nd_pass", f"Navidrome Password   : {'set' if state['NAVIDROME_PASS'] else 'unset'}"),
        ]
    if sec_id == "qr_codes":
        return [
            ("qr_toggle", f"[{'x' if state['QR_LOGIN_ENABLED'] == '1' else ' '}] Show QR login & service access codes in terminal"),
        ]
    if sec_id == "action_install":
        return [
            ("do_install", f"==> Install & Start ({state['DASHBOARD']} + {state['APPS_LIST'] or 'none'})"),
            ("info", f"    Free DNS: {state['HOMELAB_DOMAIN']} | Host IP: {state['HOST_IP']}"),
            ("info", "    Unselected homelab containers stopped; your other containers untouched."),
        ]
    if sec_id == "action_dry":
        return [
            ("do_dry", "==> Generate .env & configs only (SKIP_UP=1)"),
        ]
    return [("do_quit", "==> Exit installer without modifying anything")]


def run_tui(stdscr: Any, state: dict[str, Any]) -> dict[str, Any]:
    curses.curs_set(0)
    if curses.has_colors():
        curses.start_color()
        curses.use_default_colors()
        curses.init_pair(1, curses.COLOR_CYAN, -1)
        curses.init_pair(2, curses.COLOR_MAGENTA, -1)
        curses.init_pair(3, curses.COLOR_GREEN, -1)
    stdscr.keypad(True)

    left_idx = 0
    right_idx = 0
    focus = "left"  # left | right

    while True:
        max_y, max_x = stdscr.getmaxyx()
        left_w = max(22, min(34, max_x // 4))
        right_w = max(30, max_x - left_w)
        body_h = max(10, max_y - 4)

        stdscr.erase()
        # Top header
        stdscr.addnstr(0, 1, "my-home-server Setup (archinstall split TUI)", max_x - 2, curses.A_BOLD | (curses.color_pair(2) if curses.has_colors() else 0))
        stdscr.addnstr(1, 1, f"Profile: {state['DASHBOARD']} | Apps: {state['APPS_LIST'] or 'none'} | DNS: {state['HOMELAB_DOMAIN']} | Weather: {state.get('GLANCE_WEATHER_LABEL') or state['GLANCE_WEATHER_LOCATION']}", max_x - 2, curses.A_DIM)

        # Draw Left Pane (1/4)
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

        # Draw Right Pane (3/4)
        sec_id, sec_title = LEFT_SECTIONS[left_idx]
        right_items = build_right_items(sec_id, state)
        if right_idx >= len(right_items):
            right_idx = max(0, len(right_items) - 1)

        right_win = stdscr.derwin(body_h, right_w, 2, left_w)
        right_win.box()
        right_win.addnstr(0, 2, f" {sec_title} ", right_w - 4, curses.A_BOLD | (curses.color_pair(3) if focus == "right" and curses.has_colors() else 0))
        for i, (_, text) in enumerate(right_items):
            if i + 2 >= body_h:
                break
            attr = curses.A_REVERSE if (focus == "right" and i == right_idx) else curses.A_NORMAL
            right_win.addnstr(i + 1, 2, text.ljust(right_w - 4), right_w - 4, attr)

        # Footer
        stdscr.addnstr(max_y - 1, 1, "Up/Down: Move | Enter/Right/Tab: Select Pane/Edit | Space: Toggle | Left/Esc: Back | q: Quit", max_x - 2, curses.A_DIM)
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
                    state["_ACTION"] = "install"
                    return state
                if sec_id == "action_dry":
                    state["_ACTION"] = "dry"
                    return state
                if sec_id == "action_quit":
                    state["_ACTION"] = "quit"
                    return state
                focus = "right"
                right_idx = 0
        else:
            if ch in (curses.KEY_LEFT, "h", "\x1b"):
                focus = "left"
            elif ch == "\t":
                focus = "left"
            elif ch in (curses.KEY_UP, "k"):
                right_idx = (right_idx - 1) % max(1, len(right_items))
            elif ch in (curses.KEY_DOWN, "j"):
                right_idx = (right_idx + 1) % max(1, len(right_items))
            elif ch in ("\n", "\r", curses.KEY_ENTER, " ") and right_items:
                act, _ = right_items[right_idx]
                if act.startswith("dash:"):
                    state["DASHBOARD"] = act.split(":", 1)[1]
                elif act.startswith("svc:"):
                    state["APPS_LIST"] = toggle_csv(state["APPS_LIST"], act.split(":", 1)[1])
                elif act == "svc_all":
                    state["APPS_LIST"] = ",".join(k for k, _ in ALL_SERVICES)
                elif act == "svc_none":
                    state["APPS_LIST"] = ""
                elif act.startswith("dns:"):
                    state["HOMELAB_DOMAIN"] = act.split(":", 1)[1]
                    state["DOMAIN_EXPLICIT"] = "1"
                elif act == "dns_custom":
                    val = modal_input(stdscr, "Custom Free Local Domain (any name)", state["HOMELAB_DOMAIN"])
                    if val is not None and val.strip():
                        state["HOMELAB_DOMAIN"] = val.strip()
                        state["DOMAIN_EXPLICIT"] = "1"
                elif act == "dns_hosts":
                    state["WRITE_HOSTS_MODE"] = "skip" if state["WRITE_HOSTS_MODE"] == "enable" else "enable"
                elif act == "net_host_ip":
                    val = modal_input(stdscr, "Host IP", state["HOST_IP"])
                    if val is not None and val.strip():
                        state["HOST_IP"] = val.strip()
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
                elif act == "net_pihole_port":
                    val = modal_input(stdscr, "Pi-hole Web Port", state["PIHOLE_PORT"])
                    if val is not None and val.strip():
                        state["PIHOLE_PORT"] = val.strip()
                elif act == "net_pihole_dns":
                    val = modal_input(stdscr, "Pi-hole DNS Port", state["PIHOLE_DNS_PORT"])
                    if val is not None and val.strip():
                        state["PIHOLE_DNS_PORT"] = val.strip()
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
                elif act == "gw_reddit":
                    val = modal_input(stdscr, "Comma-separated Reddit subreddits", state["GLANCE_SUBREDDITS"])
                    if val is not None and val.strip():
                        state["GLANCE_SUBREDDITS"] = val.strip()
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
                elif act == "ld_toggle":
                    state["LAZYDOCKER_MODE"] = "skip" if state["LAZYDOCKER_MODE"] == "enable" else "enable"
                elif act == "cred_pihole":
                    val = modal_input(stdscr, "Pi-hole Web Password (empty to auto-generate)", state["PIHOLE_PASSWORD"], secret=True)
                    if val is not None:
                        state["PIHOLE_PASSWORD"] = val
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
    parser.add_argument("--self-test", action="store_true", help="Run non-TTY internal validation")
    args = parser.parse_args()

    with open(args.state_file, "r", encoding="utf-8") as f:
        state = json.load(f)

    if args.self_test:
        offline = search_locations_worldwide("Bengaluru")
        assert any("Asia/India/Karnataka/Bengaluru" in r["label"] for r in offline)
        assert format_location_path("Asia", "Japan", "Tokyo", "Tokyo") == "Asia/Japan/Tokyo/Tokyo"
        items = build_right_items("glance_widgets", state)
        assert any(k == "gw_clock" for k, _ in items)
        assert any(k == "gw_cal" for k, _ in items)
        print("tui.py self-test OK")
        return 0

    updated = curses.wrapper(run_tui, state)
    with open(args.state_file, "w", encoding="utf-8") as f:
        json.dump(updated, f, indent=2)
    return 0


if __name__ == "__main__":
    sys.exit(main())
