#!/usr/bin/env bash
# Builds Sonar86 in release mode and wraps it into build/Sonar86.app
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release
BIN_DIR="$(swift build -c release --show-bin-path)"

APP="build/Sonar86.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Sonar86" "$APP/Contents/MacOS/Sonar86"
cp "$BIN_DIR/Sonar86Discord" "$APP/Contents/MacOS/Sonar86Discord"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp Support/logo.png "$APP/Contents/Resources/logo.png"

# Ad-hoc signature: runs on the machine that built it, no Apple account needed
codesign --force --sign - "$APP/Contents/MacOS/Sonar86Discord"
codesign --force --sign - "$APP"

echo "Built $APP"
echo "Run it with: open $APP   (or drag it into /Applications)"
