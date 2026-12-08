#!/bin/bash
# 打包 Windows 免安装版（在 macOS 上交叉打包，无需 Windows 机器）
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${ELECTRON_VERSION:-v45.6.1}"
CACHE=".cache"
BUILD="build"
APP_SRC="app"
PKG_NAME="ClockDesktop"
ELECTRON_ZIP="electron-${VERSION}-win32-x64.zip"
URL="https://github.com/electron/electron/releases/download/${VERSION}/${ELECTRON_ZIP}"

mkdir -p "$CACHE" "$BUILD"

if [ ! -f "$CACHE/$ELECTRON_ZIP" ]; then
    echo "==> 下载 Electron ${VERSION} (win32-x64)…"
    curl -L --fail --retry 3 -o "$CACHE/$ELECTRON_ZIP.part" "$URL"
    mv "$CACHE/$ELECTRON_ZIP.part" "$CACHE/$ELECTRON_ZIP"
fi

echo "==> 组装 $PKG_NAME"
rm -rf "$BUILD/$PKG_NAME"
mkdir -p "$BUILD/$PKG_NAME"
unzip -q "$CACHE/$ELECTRON_ZIP" -d "$BUILD/$PKG_NAME"

if [ -d "$BUILD/$PKG_NAME/electron-${VERSION}-win32-x64" ]; then
    mv "$BUILD/$PKG_NAME/electron-${VERSION}-win32-x64"/* "$BUILD/$PKG_NAME/"
    rmdir "$BUILD/$PKG_NAME/electron-${VERSION}-win32-x64"
fi

rm -f "$BUILD/$PKG_NAME/resources/default_app.asar"
rm -rf "$BUILD/$PKG_NAME/resources/app"
cp -R "$APP_SRC" "$BUILD/$PKG_NAME/resources/app"
mv "$BUILD/$PKG_NAME/electron.exe" "$BUILD/$PKG_NAME/ClockDesktop.exe"
cp "README-Windows.txt" "$BUILD/$PKG_NAME/README.txt"

echo "==> 打包 zip"
rm -f "$BUILD/ClockDesktop-Windows-x64.zip"
(cd "$BUILD" && zip -q -r "ClockDesktop-Windows-x64.zip" "$PKG_NAME")

echo "完成：$(pwd)/$BUILD/ClockDesktop-Windows-x64.zip"
du -sh "$BUILD/ClockDesktop-Windows-x64.zip"
