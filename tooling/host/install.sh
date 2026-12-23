#!/usr/bin/env bash
set -euo pipefail

# Installs a prebuilt EVE Legion host on a Linux server.
# Usage: sudo env EVE_CLIENT_ID=<client-id> bash tooling/host/install.sh <host-binary>

BINARY="${1:-}"
if [[ -z "$BINARY" || ! -x "$BINARY" ]]; then
  echo "Usage: sudo EVE_CLIENT_ID=<client-id> $0 <path-to-eve-legion-host>" >&2
  exit 2
fi
if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root (for example with sudo)." >&2
  exit 1
fi
if [[ -z "${EVE_CLIENT_ID:-}" ]]; then
  echo "EVE_CLIENT_ID is required; it is the EVE developer application client id." >&2
  exit 1
fi

HOST_PORT="${EVE_HOST_PORT:-17321}"
INSTALL_DIR="/opt/eve-legion"
STATE_DIR="/var/lib/eve-legion"
CONFIG_DIR="/etc/eve-legion"
ENV_FILE="$CONFIG_DIR/host.env"
SERVICE_USER="evelegion"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if ! id -u "$SERVICE_USER" >/dev/null 2>&1; then
  useradd --system --home-dir "$STATE_DIR" --shell /usr/sbin/nologin "$SERVICE_USER"
fi

install -d -m 0755 "$INSTALL_DIR"
install -m 0755 "$BINARY" "$INSTALL_DIR/eve-legion-host"
install -d -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0700 "$STATE_DIR"
install -d -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0700 "$STATE_DIR/.ssh"
if [[ ! -f "$STATE_DIR/.ssh/authorized_keys" ]]; then
  install -o "$SERVICE_USER" -g "$SERVICE_USER" -m 0600 /dev/null "$STATE_DIR/.ssh/authorized_keys"
fi
chown -R "$SERVICE_USER:$SERVICE_USER" "$STATE_DIR"
chmod 0700 "$STATE_DIR/.ssh"
chmod 0600 "$STATE_DIR/.ssh/authorized_keys"

install -d -o root -g "$SERVICE_USER" -m 0750 "$CONFIG_DIR"
if [[ ! -f "$ENV_FILE" ]]; then
  if ! command -v openssl >/dev/null 2>&1; then
    echo "openssl is required to generate the token encryption key." >&2
    exit 1
  fi
  KEY="$(openssl rand 32 | base64 | tr '+/' '-_' | tr -d '=')"
  umask 027
  cat > "$ENV_FILE" <<EOF
EVE_CLIENT_ID=${EVE_CLIENT_ID}
EVE_TOKEN_ENCRYPTION_KEY=${KEY}
EVE_HOST_DB=/var/lib/eve-legion/eve-legion.sqlite3
EVE_HOST_BIND=127.0.0.1
EVE_HOST_PORT=${HOST_PORT}
EVE_USER_AGENT=EveLegionHost/0.4.0
EVE_SYNC_INTERVAL_SECONDS=60
EOF
  chown root:"$SERVICE_USER" "$ENV_FILE"
  chmod 0640 "$ENV_FILE"
else
  echo "Keeping existing $ENV_FILE"
fi

install -m 0644 "$SCRIPT_DIR/eve-legion-host.service" /etc/systemd/system/eve-legion-host.service
systemctl daemon-reload
systemctl enable --now eve-legion-host.service

cat <<EOF

EVE Legion host installed.

  service:      systemctl status eve-legion-host
  env file:     $ENV_FILE
  host API:     127.0.0.1:${HOST_PORT} (reachable only through SSH forwarding)
  manager keys: $STATE_DIR/.ssh/authorized_keys

Authorize each manager's App-generated public key with:
  sudo bash tooling/host/add-manager-key.sh '<ssh-ed25519 ...>'

The host API and container are intentionally not exposed to the public internet.
EOF
