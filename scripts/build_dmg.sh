#!/usr/bin/env bash
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(dirname "$SCRIPT_DIR")"
cd "$ROOT_DIR"

APP_NAME="TSAdder"
APP_BUNDLE="dist/${APP_NAME}.app"
DMG_NAME="${APP_NAME}.dmg"
DMG_PATH="dist/${DMG_NAME}"
STAGING_DIR="dist/dmg_staging"

# 1. Build app if not exists or rebuild
"${SCRIPT_DIR}/build_app.sh"

echo "💿 Подготовка DMG образа для ${APP_NAME}..."
rm -rf "$STAGING_DIR" "$DMG_PATH"
mkdir -p "$STAGING_DIR"

# 2. Копирование приложения в staging
cp -R "$APP_BUNDLE" "$STAGING_DIR/"

# 3. Создание ярлыка на папку Программы (Applications)
ln -s /Applications "$STAGING_DIR/Applications"

# 4. Создание сжатого DMG (UDZO)
echo "📦 Упаковка в ${DMG_PATH}..."
hdiutil create \
    -volname "${APP_NAME}" \
    -srcfolder "$STAGING_DIR" \
    -ov \
    -format UDZO \
    "$DMG_PATH"

# 5. Очистка временной директории
rm -rf "$STAGING_DIR"

echo "✨ DMG успешно создан: ${DMG_PATH}"
ls -lh "$DMG_PATH"
