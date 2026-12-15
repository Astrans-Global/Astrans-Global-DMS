#!/usr/bin/env bash
# Keep Astrans Books (Bigcapital + Cloudflare Tunnel) healthy without SSH.
# Installed as /usr/local/sbin/astrans-books-watchdog.sh
set -euo pipefail

COMPOSE_DIR="${BIGCAPITAL_DIR:-/opt/bigcapital}"
# Must match the fork-build overlay used by bigcapital.service, or a health
# blip here silently recreates server/webapp on stock bigcapitalhq/*:latest
# images instead of our branded astrans/*:local fork builds. See
# docs/bigcapital/MIGRATE_TO_DEDICATED_PC.md for the incident writeup.
COMPOSE_FILES=(
  --file docker-compose.prod.yml
  --file docker-compose.minio.yml
  --file docker-compose.fork-build.yml
  --file docker-compose.restart.yml
  --file docker-compose.webapp-nginx.yml
)
LOG_TAG="astrans-books-watchdog"
BOOKS_URL="${BOOKS_HEALTH_URL:-http://127.0.0.1:8088/}"
API_URL="${BOOKS_API_HEALTH_URL:-http://127.0.0.1:8088/api/auth/meta}"
EDGE_URL="${BOOKS_EDGE_HEALTH_URL:-https://books.astransdms.xyz/auth/login}"

log() { logger -t "$LOG_TAG" "$*"; echo "$*"; }

http_code() {
  local url="$1"
  curl -sS -o /dev/null -w '%{http_code}' --connect-timeout 3 --max-time 8 "$url" || echo 000
}

need_sudo() {
  if [[ "${EUID}" -eq 0 ]]; then
    "$@"
  elif command -v sudo >/dev/null && sudo -n true 2>/dev/null; then
    sudo -n "$@"
  else
    "$@"
  fi
}

ensure_dns() {
  # Router DNS sometimes breaks tunnel lookups; keep Cloudflare/Google DNS configured.
  local conf=/etc/systemd/resolved.conf.d/astrans-dns.conf
  if [[ ! -f "$conf" ]]; then
    log "writing DNS override $conf"
    need_sudo mkdir -p /etc/systemd/resolved.conf.d
    need_sudo tee "$conf" >/dev/null <<'EOF'
[Resolve]
DNS=1.1.1.1 8.8.8.8
FallbackDNS=1.0.0.1 8.8.4.4
DNSStubListener=yes
EOF
    need_sudo systemctl restart systemd-resolved || true
  fi
}

tunnel_registered() {
  local since last
  since=$(systemctl show -p ActiveEnterTimestamp --value cloudflared 2>/dev/null)
  [[ -n "$since" ]] || return 1
  last=$(journalctl -u cloudflared --no-pager -o cat --since "$since" 2>/dev/null \
    | grep -E "Registered tunnel connection|Unregistered tunnel connection|Lost connection with the edge|Connection terminated|Retrying connection" \
    | tail -n 1) || true
  [[ "$last" == *"Registered tunnel connection"* && "$last" != *"Unregistered"* ]]
}

ensure_tunnel() {
  if systemctl is-active --quiet cloudflared && tunnel_registered; then
    local edge
    edge=$(http_code "$EDGE_URL")
    # 530 = Cloudflare Error 1033. Ignore 000 (guest DNS/hairpin can fail while the tunnel is fine).
    if [[ "$edge" == "530" ]]; then
      log "edge HTTP 530 (tunnel error) — restarting tunnel"
    else
      return 0
    fi
  else
    log "cloudflared not registered — restarting"
  fi
  need_sudo systemctl reset-failed cloudflared || true
  need_sudo systemctl restart cloudflared || true
  sleep 5
  if systemctl is-active --quiet cloudflared && tunnel_registered; then
    log "cloudflared recovered"
  else
    log "cloudflared still not registered"
    return 1
  fi
}

compose() {
  (cd "$COMPOSE_DIR" && docker compose "${COMPOSE_FILES[@]}" "$@")
}

ensure_books() {
  local static api
  static=$(http_code "$BOOKS_URL")
  if [[ "$static" != "200" && "$static" != "301" && "$static" != "302" && "$static" != "304" ]]; then
    log "books static health failed (HTTP $static) — start existing containers"
    # Prefer start over compose up: a full up -d during boot can lock the VM.
    docker start bigcapital-mysql bigcapital-redis bigcapital-minio bigcapital-gotenberg-1 \
      bigcapital-server bigcapital-webapp bigcapital-proxy-1 2>/dev/null || true
    sleep 4
    static=$(http_code "$BOOKS_URL")
    if [[ "$static" != "200" && "$static" != "301" && "$static" != "302" && "$static" != "304" ]]; then
      log "still down after docker start — docker compose up -d"
      compose up -d || true
      sleep 5
      static=$(http_code "$BOOKS_URL")
    fi
    log "books static after repair: HTTP $static"
  fi

  api=$(http_code "$API_URL")
  if [[ "$api" == "200" ]]; then
    return 0
  fi
  log "books API health failed (HTTP $api) — restart server"
  docker restart bigcapital-server 2>/dev/null || true
  sleep 8
  api=$(http_code "$API_URL")
  log "books API after server restart: HTTP $api"
}

main() {
  ensure_dns
  ensure_tunnel || true
  if [[ -d "$COMPOSE_DIR" ]]; then
    ensure_books || true
  else
    log "missing $COMPOSE_DIR"
  fi
}

main "$@"
