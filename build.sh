#!/bin/bash
# 编译 ClockSaver.app（不依赖 Xcode 工程，只要 Command Line Tools）
set -euo pipefail
cd "$(dirname "$0")"

APP="build/ClockSaver.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"

mkdir -p build/ModuleCache

swiftc -O -swift-version 5 \
    -target arm64-apple-macos13.0 \
    -module-cache-path "$(pwd)/build/ModuleCache" \
    -o "$APP/Contents/MacOS/ClockSaver" \
    Sources/*.swift \
    -framework Cocoa -framework QuartzCore -framework CoreText

codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "built: $(pwd)/$APP"
