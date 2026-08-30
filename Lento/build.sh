#!/bin/bash
# Builds Lento.app. Usage: ./build.sh [install]
set -euo pipefail
cd "$(dirname "$0")"

NAME="Lento"
APP="build/$NAME.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/Info.plist "$APP/Contents/Info.plist"

echo "→ compiling"
swiftc -O -wmo \
  -module-name "$NAME" \
  -target arm64-apple-macos14.0 \
  -framework AppKit -framework ServiceManagement -framework ImageIO -framework QuartzCore \
  -o "$APP/Contents/MacOS/$NAME" \
  Sources/*.swift

echo "→ signing (ad-hoc)"
codesign --force --deep --sign - "$APP"
codesign --verify --verbose "$APP" 2>&1 | sed 's/^/   /'
echo "→ built $APP"

if [ "${1:-}" = "install" ]; then
  pkill -x Lento 2>/dev/null || true
  rm -rf "/Applications/$NAME.app"
  cp -R "$APP" /Applications/
  echo "→ installed /Applications/$NAME.app"
fi
