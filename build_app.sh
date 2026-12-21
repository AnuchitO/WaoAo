#!/bin/bash
# Builds WaoAo.app into ./build and signs it ad-hoc.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="build/WaoAo.app"
BIN="$(swift build -c release --show-bin-path)/WaoAo"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/WaoAo"
cp Resources/Info.plist "$APP/Contents/Info.plist"
mkdir -p "$APP/Contents/Resources"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Sign so that macOS keeps your permissions across rebuilds.
# 1) A real signing identity (Apple Development, free with an Apple ID in Xcode) is best.
# 2) Otherwise sign ad hoc but pin the identity to the bundle id instead of the file hash.
BUNDLE_ID="com.anuchito.WaoAo"
IDENTITY="${SIGN_ID:-$(security find-identity -v -p codesigning 2>/dev/null | sed -n 's/.*"\(Apple Development[^"]*\)".*/\1/p' | head -n 1)}"
if [ -n "$IDENTITY" ]; then
  echo "Signing with: $IDENTITY"
  codesign --force --sign "$IDENTITY" "$APP"
else
  echo "No signing identity found; signing ad hoc with a fixed identity requirement."
  codesign --force --sign - -r="designated => identifier \"$BUNDLE_ID\"" "$APP"
fi
codesign -dr - "$APP" 2>&1 | tail -n 1

echo
echo "Built: $PWD/$APP"
echo "Run it:   open \"$PWD/$APP\""
echo "Install:  cp -R \"$APP\" /Applications/   (then open it from /Applications)"
