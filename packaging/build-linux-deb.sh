#!/usr/bin/env bash
set -Eeuo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

BUNDLE_DIR="${1:-build/linux/x64/release/bundle}"
OUTPUT_DIR="${2:-build/debian}"
DEB_REVISION="${DEB_REVISION:-4}"
ARCH="$(dpkg --print-architecture)"

if [[ "$ARCH" != "amd64" ]]; then
  echo "FileMost Linux package currently supports amd64; got: $ARCH" >&2
  exit 1
fi

if [[ ! -x "$BUNDLE_DIR/filemost" ]]; then
  echo "Flutter Linux executable is missing or not executable: $BUNDLE_DIR/filemost" >&2
  exit 1
fi
for required in "$BUNDLE_DIR/data" "$BUNDLE_DIR/lib/libflutter_linux_gtk.so" "$BUNDLE_DIR/lib/libapp.so"; do
  if [[ ! -e "$required" ]]; then
    echo "Incomplete Flutter bundle; missing: $required" >&2
    exit 1
  fi
done

APP_VERSION="$(sed -nE 's/^version:[[:space:]]*"?([^"+[:space:]]+).*/\1/p' pubspec.yaml | head -n1)"
if [[ -z "$APP_VERSION" ]]; then
  echo "Could not read app version from pubspec.yaml" >&2
  exit 1
fi

PKG_VERSION="${APP_VERSION}-${DEB_REVISION}"
PKG_ROOT="$(mktemp -d)"
trap 'rm -rf "$PKG_ROOT"' EXIT

install -d "$PKG_ROOT/DEBIAN" \
  "$PKG_ROOT/opt/filemost" \
  "$PKG_ROOT/usr/bin" \
  "$PKG_ROOT/usr/share/applications" \
  "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps"

cp -a "$BUNDLE_DIR/." "$PKG_ROOT/opt/filemost/"

cat > "$PKG_ROOT/DEBIAN/control" <<EOF
Package: filemost
Version: $PKG_VERSION
Section: net
Priority: optional
Architecture: amd64
Depends: libc6 (>= 2.34), libgtk-3-0, libglib2.0-0, libstdc++6, libgcc-s1, libgles2, libegl1, xdg-utils
Maintainer: FileMost Project
Description: Cross-platform file transfer
 FileMost sends and receives files between Android, Linux and Windows.
EOF

cat > "$PKG_ROOT/usr/bin/filemost" <<'EOF'
#!/bin/sh
set -eu
exec /opt/filemost/filemost "$@"
EOF
chmod 0755 "$PKG_ROOT/usr/bin/filemost"

install -m 0644 packaging/filemost.desktop "$PKG_ROOT/usr/share/applications/filemost.desktop"
install -m 0644 packaging/filemost.svg "$PKG_ROOT/usr/share/icons/hicolor/scalable/apps/filemost.svg"

mkdir -p "$OUTPUT_DIR"
OUTPUT_FILE="$OUTPUT_DIR/filemost_${PKG_VERSION}_amd64.deb"
dpkg-deb --root-owner-group --build "$PKG_ROOT" "$OUTPUT_FILE"
dpkg-deb --info "$OUTPUT_FILE"
echo "Created: $OUTPUT_FILE"
