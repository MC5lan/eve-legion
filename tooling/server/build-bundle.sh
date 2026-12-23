#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERSION="$(grep -E '^version:' "$ROOT/apps/mobile/pubspec.yaml" | head -n1 | awk '{print $2}' | cut -d+ -f1)"
HOST_BIN="${HOST_BIN:-$ROOT/build/eve-legion-host}"
DIST="$ROOT/dist/eve-legion-server"
OUT="$ROOT/dist/eve-legion-server-${VERSION}.tar.gz"

[[ -x "$HOST_BIN" ]] || { echo "missing host binary: $HOST_BIN" >&2; exit 1; }
[[ -f "$ROOT/tooling/server/eve-legion.conf.template" ]] || { echo "missing nginx template" >&2; exit 1; }
[[ -f "$ROOT/tooling/server/deploy.sh" ]] || { echo "missing deploy.sh" >&2; exit 1; }
[[ -f "$ROOT/tooling/host/install.sh" ]] || { echo "missing host/install.sh" >&2; exit 1; }

rm -rf "$DIST" "$OUT"
mkdir -p "$DIST/host" "$DIST/nginx"
install -m 0755 "$HOST_BIN" "$DIST/host/eve-legion-host"
install -m 0644 "$ROOT/tooling/host/eve-legion-host.service" "$DIST/host/"
install -m 0755 "$ROOT/tooling/host/install.sh" "$DIST/host/"
install -m 0755 "$ROOT/tooling/host/add-manager-key.sh" "$DIST/host/"
install -m 0755 "$ROOT/tooling/host/acme.sh" "$DIST/host/acme.sh"
install -m 0644 "$ROOT/tooling/host/ACME_LICENSE.md" "$DIST/host/ACME_LICENSE.md"
cp "$ROOT/tooling/server/eve-legion.conf.template" "$DIST/nginx/"
install -m 0755 "$ROOT/tooling/server/deploy.sh" "$DIST/deploy.sh"
install -m 0644 "$ROOT/tooling/server/README-DEPLOY.md" "$DIST/README-DEPLOY.md"
printf 'version=%s\n' "$VERSION" > "$DIST/VERSION"

chmod -R a+rX "$DIST"
tar -C "$ROOT/dist" -czf "$OUT" "eve-legion-server"
sha256sum "$OUT" > "$OUT.sha256"
ls -lh "$OUT"
cat "$OUT.sha256"
