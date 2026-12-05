#!/bin/bash
# 把构建好的 App 复制到 /Applications
set -euo pipefail
cd "$(dirname "$0")"

APP="$(pwd)/build/ClockSaver.app"
DEST="/Applications/ClockSaver.app"

if [ ! -d "$APP" ]; then
    echo "还没构建，请先运行 ./build.sh"
    exit 1
fi

if [ -e "$DEST" ]; then
    rm -rf "$DEST"
fi

cp -R "$APP" "$DEST"
echo "已安装：$DEST"
echo "开机自启：系统设置 → 通用 → 登录项 → 添加 ClockSaver"
