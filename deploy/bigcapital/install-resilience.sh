#!/usr/bin/env bash
# Install Bigcapital resilience on the Ubuntu VM. Run as astrans (with sudo).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
BIGCAPITAL_DIR="${BIGCAPITAL_DIR:-/opt/bigcapital}"

if [[ ! -d "$BIGCAPITAL_DIR" ]]; then
  echo "Missing $BIGCAPITAL_DIR" >&2
  exit 1
fi

sudo mkdir -p /etc/systemd/resolved.conf.d
sudo tee /etc/systemd/resolved.conf.d/astrans-dns.conf >/dev/null <<'EOF'
[Resolve]
DNS=1.1.1.1 8.8.8.8
FallbackDNS=1.0.0.1 8.8.4.4
DNSStubListener=yes
EOF
sudo systemctl restart systemd-resolved || true

sudo cp "$ROOT/docker-compose.restart.yml" "$BIGCAPITAL_DIR/docker-compose.restart.yml"
sudo cp "$ROOT/docker-compose.webapp-nginx.yml" "$BIGCAPITAL_DIR/docker-compose.webapp-nginx.yml"
sudo mkdir -p "$BIGCAPITAL_DIR/webapp-nginx"
sudo cp "$ROOT/webapp-nginx/default.conf" "$BIGCAPITAL_DIR/webapp-nginx/default.conf"
sudo cp "$ROOT/webapp-nginx/astrans-reset.html" "$BIGCAPITAL_DIR/webapp-nginx/astrans-reset.html"
sudo cp "$ROOT/webapp-nginx/astrans-sw-bust.js" "$BIGCAPITAL_DIR/webapp-nginx/astrans-sw-bust.js"
sudo cp "$ROOT/astrans-books-watchdog.sh" /usr/local/sbin/astrans-books-watchdog.sh
sudo chmod 755 /usr/local/sbin/astrans-books-watchdog.sh

sudo cp "$ROOT/systemd/bigcapital.service" /etc/systemd/system/bigcapital.service
sudo cp "$ROOT/systemd/astrans-books-watchdog.service" /etc/systemd/system/astrans-books-watchdog.service
sudo cp "$ROOT/systemd/astrans-books-watchdog.timer" /etc/systemd/system/astrans-books-watchdog.timer
sudo cp "$ROOT/systemd/sshd-astrans.conf" /etc/ssh/sshd_config.d/astrans.conf

# cloudflared: force http2 (QUIC flaps on VirtualBox NAT) + restart forever
sudo mkdir -p /etc/systemd/system/cloudflared.service.d
sudo cp "$ROOT/systemd/cloudflared-override.conf" /etc/systemd/system/cloudflared.service.d/override.conf

sudo systemctl daemon-reload
sudo systemctl reload ssh || sudo systemctl reload sshd || true
sudo systemctl enable --now bigcapital.service
sudo systemctl enable --now cloudflared.service || true
sudo systemctl enable --now astrans-books-watchdog.timer

# Apply unless-stopped and ensure stack is up (fork images, not retired overlays)
cd "$BIGCAPITAL_DIR"
docker compose \
  --file docker-compose.prod.yml \
  --file docker-compose.minio.yml \
  --file docker-compose.fork-build.yml \
  --file docker-compose.restart.yml \
  --file docker-compose.webapp-nginx.yml \
  up -d || true

sudo systemctl start astrans-books-watchdog.service || true

echo "OK — enabled: bigcapital.service, astrans-books-watchdog.timer, cloudflared, DNS override"
systemctl is-enabled bigcapital.service astrans-books-watchdog.timer cloudflared
systemctl list-timers astrans-books-watchdog.timer --no-pager
curl -sS -o /dev/null -w "local books: %{http_code}\n" http://127.0.0.1:8088/ || true
curl -sS -o /dev/null -w "auth meta: %{http_code}\n" http://127.0.0.1:8088/api/auth/meta || true
