#!/bin/bash
# Builds Nocturne.saver. Usage: ./build.sh [install]
set -euo pipefail
cd "$(dirname "$0")"

NAME="Nocturne"
BUILD="build"
BUNDLE="$BUILD/$NAME.saver"

rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp Resources/Info.plist "$BUNDLE/Contents/Info.plist"

echo "→ compiling"
swiftc -O -wmo \
  -module-name "$NAME" \
  -target arm64-apple-macos14.0 \
  -emit-library -Xlinker -bundle \
  -o "$BUNDLE/Contents/MacOS/$NAME" \
  Sources/*.swift

echo "→ signing (ad-hoc)"
codesign --force --deep --sign - --timestamp=none "$BUNDLE"
codesign --verify --verbose "$BUNDLE" 2>&1 | sed 's/^/   /'

echo "→ built $BUNDLE"

if [ "${1:-}" = "install" ]; then
  DEST="$HOME/Library/Screen Savers"
  mkdir -p "$DEST"
  # The host caches the old bundle; it must not be running during the swap.
  killall legacyScreenSaver >/dev/null 2>&1 || true
  killall ScreenSaverEngine >/dev/null 2>&1 || true
  rm -rf "$DEST/$NAME.saver"
  cp -R "$BUNDLE" "$DEST/"
  echo "→ installed to $DEST/$NAME.saver"
  echo "  Open System Settings ▸ Screen Saver and pick Nocturne (under Other)."
fi
