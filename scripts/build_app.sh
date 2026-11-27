#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$ROOT_DIR"

if [ -z "${DEVELOPER_DIR:-}" ] && [ -d "/Applications/Xcode.app/Contents/Developer" ]; then
    export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

APP_NAME="TSAdder"
APP_BUNDLE="dist/${APP_NAME}.app"
ICON_PNG="Resources/AppIcon.png"
ICON_ICNS="Resources/AppIcon.icns"

echo "🔨 Сборка TSAdder для macOS (Release)..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"

mkdir -p Resources

# Generate AppIcon.icns if not present but PNG is available
if [ ! -f "$ICON_ICNS" ] && [ -f "$ICON_PNG" ]; then
    echo "🎨 Генерация AppIcon.icns из ${ICON_PNG}..."
    ICONSET_DIR="Resources/AppIcon.iconset"
    rm -rf "$ICONSET_DIR"
    mkdir -p "$ICONSET_DIR"

    sips -z 16 16     "$ICON_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null 2>&1
    sips -z 32 32     "$ICON_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null 2>&1
    sips -z 32 32     "$ICON_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null 2>&1
    sips -z 64 64     "$ICON_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null 2>&1
    sips -z 128 128   "$ICON_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null 2>&1
    sips -z 256 256   "$ICON_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null 2>&1
    sips -z 256 256   "$ICON_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null 2>&1
    sips -z 512 512   "$ICON_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null 2>&1
    sips -z 512 512   "$ICON_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null 2>&1
    sips -z 1024 1024 "$ICON_PNG" --out "$ICONSET_DIR/icon_512x512@2x.png" >/dev/null 2>&1

    iconutil -c icns "$ICONSET_DIR" -o "$ICON_ICNS"
    rm -rf "$ICONSET_DIR"
fi

echo "📦 Создание бандла ${APP_BUNDLE}..."
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

# Копирование бинарника
cp "${BIN_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Копирование Info.plist
cp "Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"

# Копирование PkgInfo
echo -n "APPL????" > "${APP_BUNDLE}/Contents/PkgInfo"

# Копирование иконки
if [ -f "$ICON_ICNS" ]; then
    cp "$ICON_ICNS" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi

# Подпись ad-hoc
echo "🔏 Подпись приложения ad-hoc codesign..."
codesign --force --deep --sign - "${APP_BUNDLE}"

echo "✅ Финальная сборка успешно создана: ${APP_BUNDLE}"
