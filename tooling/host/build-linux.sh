#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-$ROOT/build/eve-legion-host}"

cd "$ROOT"
mkdir -p "$(dirname "$OUT")"
dart pub get
dart compile exe apps/host/bin/host.dart -o "$OUT"
sha256sum "$OUT"
echo "Built $OUT"
