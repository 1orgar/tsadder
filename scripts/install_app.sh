#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$ROOT_DIR"

"${SCRIPT_DIR}/build_app.sh"

echo "🚀 Установка в /Applications..."
DEST_APP="/Applications/TSAdder.app"
rm -rf "$DEST_APP"
cp -R "dist/TSAdder.app" "/Applications/"

echo "🔄 Регистрация в LaunchServices..."
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST_APP"

echo "🎉 Готово! TSAdder.app установлен в /Applications"
