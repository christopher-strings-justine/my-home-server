#!/usr/bin/env bash
set -euo pipefail

normalize_path() {
  local p="$1"
  while [[ "$p" != "/" && "$p" == */ ]]; do
    p="${p%/}"
  done
  printf '%s' "$p"
}

detect_timezone() {
  if [[ -f /etc/timezone ]]; then
    tr -d '[:space:]' < /etc/timezone
    return
  fi
  if [[ -L /etc/localtime ]]; then
    local target
    target="$(readlink /etc/localtime || true)"
    if [[ "$target" == *zoneinfo/* ]]; then
      printf '%s' "${target#*zoneinfo/}"
      return
    fi
  fi
  printf 'UTC'
}

detect_host_ip() {
  local ip=""
  if command -v hostname >/dev/null 2>&1; then
    ip="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
  fi
  if [[ -z "$ip" ]] && command -v ip >/dev/null 2>&1; then
    ip="$(ip route get 1.1.1.1 2>/dev/null | awk '/src/ {for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1 || true)"
  fi
  printf '%s' "${ip:-127.0.0.1}"
}

validate_port() {
  local port="$1"
  [[ "$port" =~ ^[0-9]+$ ]] && (( port >= 1 && port <= 65535 ))
}

validate_uint() {
  local val="$1"
  [[ "$val" =~ ^[0-9]+$ ]]
}

ensure_dir() {
  local dir="$1"
  local non_interactive="${2:-0}"
  dir="$(normalize_path "$dir")"
  if [[ -d "$dir" ]]; then
    printf '%s' "$dir"
    return 0
  fi
  if [[ "$non_interactive" -eq 1 ]]; then
    mkdir -p "$dir"
    printf '%s' "$dir"
    return 0
  fi
  local ans
  read -r -p "Directory '$dir' does not exist. Create it? [Y/n]: " ans
  if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
    mkdir -p "$dir"
    printf '%s' "$dir"
    return 0
  fi
  echo "Aborted: directory '$dir' was not created." >&2
  return 1
}

prompt_with_default() {
  local prompt="$1"
  local default_val="$2"
  local var_out
  read -r -p "$prompt [$default_val]: " var_out
  if [[ -z "$var_out" ]]; then
    printf '%s' "$default_val"
  else
    printf '%s' "$var_out"
  fi
}

prompt_yes_no() {
  local prompt="$1"
  local default_ans="${2:-Y}"
  local ans
  if [[ "$default_ans" =~ ^[Yy]$ ]]; then
    read -r -p "$prompt [Y/n]: " ans
    [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]
  else
    read -r -p "$prompt [y/N]: " ans
    [[ "$ans" =~ ^[Yy]$ ]]
  fi
}

quote_env_value() {
  local val="$1"
  val="${val//\\/\\\\}"
  val="${val//\"/\\\"}"
  printf '"%s"' "$val"
}

upsert_env_var() {
  local env_file="$1"
  local key="$2"
  local val="$3"
  local quoted
  quoted="$(quote_env_value "$val")"
  touch "$env_file"
  local tmp_file
  tmp_file="$(mktemp)"
  awk -v k="$key" -v line="${key}=${quoted}" '
    BEGIN { found = 0 }
    $0 ~ ("^" k "=") {
      if (!found) { print line; found = 1 }
      next
    }
    { print }
    END { if (!found) print line }
  ' "$env_file" > "$tmp_file"
  mv "$tmp_file" "$env_file"
}
