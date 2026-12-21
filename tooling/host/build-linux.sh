#!/usr/bin/env bash
set -euo pipefail

# Builds the standalone host without requiring the Flutter SDK.
#
# The repository is a pub workspace that also contains the Flutter app, so a
# normal workspace resolution would require Flutter. The host itself only needs
# pure Dart packages; this script copies those packages into a temporary
# workspace and resolves/compiles there.
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-$ROOT/build/eve-legion-host}"

if ! command -v dart >/dev/null 2>&1; then
  echo "dart is required on PATH (Dart SDK 3.14+)." >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"

WORK="$(mktemp -d "${TMPDIR:-/tmp}/eve-legion-host-build.XXXXXX")"
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

mkdir -p "$WORK/apps" "$WORK/packages"
cp -a "$ROOT/apps/host" "$WORK/apps/host"
cp -a "$ROOT/packages/eve_core" "$WORK/packages/eve_core"
cp -a "$ROOT/packages/eve_host" "$WORK/packages/eve_host"

# Do not reuse local package state copied from the checkout.
find "$WORK" -type d \( -name .dart_tool -o -name build \) -prune -exec rm -rf {} +
rm -f "$WORK/apps/host/pubspec.lock" \
  "$WORK/packages/eve_core/pubspec.lock" \
  "$WORK/packages/eve_host/pubspec.lock"

# Keep the tested versions of the host dependencies where they apply.
if [[ -f "$ROOT/pubspec.lock" ]]; then
  cp "$ROOT/pubspec.lock" "$WORK/pubspec.lock"
fi

cat > "$WORK/pubspec.yaml" <<'YAML'
name: eve_legion_host_build
publish_to: none

environment:
  sdk: ^3.14.0

workspace:
  - apps/host
  - packages/eve_core
  - packages/eve_host
YAML

echo "Building pure-Dart host in an isolated workspace..."
(
  cd "$WORK"
  dart pub get
  dart compile exe apps/host/bin/host.dart -o "$OUT"
)

sha256sum "$OUT"
echo "Built $OUT"
