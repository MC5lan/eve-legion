#!/usr/bin/env bash
set -euo pipefail

# Restricts an SSH public key to forwarding to the loopback host API only.
# Usage: sudo bash tooling/host/add-manager-key.sh 'ssh-ed25519 AAAA... comment'

KEY="${1:-}"
if [[ -z "$KEY" ]]; then
  echo "Usage: sudo $0 '<public key>'" >&2
  exit 2
fi
if [[ "${EUID}" -ne 0 ]]; then
  echo "Run as root." >&2
  exit 1
fi
case "$KEY" in
  ssh-ed25519\ *|ssh-rsa\ *|ecdsa-sha2-\ *|sk-ssh-ed25519@openssh.com\ *|sk-ecdsa-sha2-nistp256@openssh.com\ *)
    ;;
  *)
    echo "Argument does not look like an SSH public key." >&2
    exit 2
    ;;
esac
if [[ "$KEY" == *$'\n'* ]]; then
  echo "Public key must be a single line." >&2
  exit 2
fi

HOST_PORT="${EVE_HOST_PORT:-17321}"
AUTH_KEYS="/var/lib/eve-legion/.ssh/authorized_keys"
OPTIONS="restrict,port-forwarding,permitopen=\"127.0.0.1:${HOST_PORT}\""
if grep -Fqx "${OPTIONS} ${KEY}" "$AUTH_KEYS" 2>/dev/null; then
  echo "Key is already authorized."
  exit 0
fi
printf '%s %s\n' "$OPTIONS" "$KEY" >> "$AUTH_KEYS"
chown evelegion:evelegion "$AUTH_KEYS"
chmod 0600 "$AUTH_KEYS"
echo "Authorized key for host API forwarding on 127.0.0.1:${HOST_PORT}."
