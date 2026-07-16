#!/bin/zsh
set -euo pipefail

PROJECT_DIR="${0:A:h:h}"
OUTPUT_DIR="${1:-${PROJECT_DIR}/dist}"
APP_DIR="${OUTPUT_DIR}/HynixTicker.app"
CACHE_DIR="${PROJECT_DIR}/.cache"

mkdir -p "${CACHE_DIR}/clang" "${CACHE_DIR}/swiftpm" "${CACHE_DIR}/config" "${CACHE_DIR}/security"

CLANG_MODULE_CACHE_PATH="${CACHE_DIR}/clang" \
SWIFTPM_MODULECACHE_OVERRIDE="${CACHE_DIR}/clang" \
swift build \
    --package-path "${PROJECT_DIR}" \
    --disable-sandbox \
    --cache-path "${CACHE_DIR}/swiftpm" \
    --config-path "${CACHE_DIR}/config" \
    --security-path "${CACHE_DIR}/security" \
    --scratch-path "${PROJECT_DIR}/.build" \
    -c release

mkdir -p "${APP_DIR}/Contents/MacOS"
cp "${PROJECT_DIR}/.build/release/HynixTicker" "${APP_DIR}/Contents/MacOS/HynixTicker"
cp "${PROJECT_DIR}/Info.plist" "${APP_DIR}/Contents/Info.plist"
chmod 755 "${APP_DIR}/Contents/MacOS/HynixTicker"
codesign --force --deep --sign - "${APP_DIR}"

echo "${APP_DIR}"
