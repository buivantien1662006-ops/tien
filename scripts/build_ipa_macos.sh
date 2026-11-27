#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${ROOT_DIR}/build_ios"
IPA_STAGE="${BUILD_DIR}/ipa_stage"
TIPA_STAGE="${BUILD_DIR}/tipa_stage"
APP_IPA="${IPA_STAGE}/Payload/HTML2Video.app"
APP_TIPA="${TIPA_STAGE}/Payload/HTML2Video.app"
DIST_DIR="${ROOT_DIR}/dist"

rm -rf "${BUILD_DIR}" "${DIST_DIR}"
mkdir -p "${APP_IPA}" "${APP_TIPA}" "${DIST_DIR}"

SDK_PATH="$(xcrun --sdk iphoneos --show-sdk-path)"
CXX_IOS="xcrun --sdk iphoneos clang++"
ARCH_FLAGS="-arch arm64 -isysroot ${SDK_PATH} -miphoneos-version-min=14.0 -O3"

echo "[1/4] Generating iOS AppIcons..."
swift "${ROOT_DIR}/scripts/gen_icon.swift" "${APP_IPA}"

echo "[2/4] Compiling HTML2Video native arm64 binary..."
${CXX_IOS} ${ARCH_FLAGS} -std=gnu++20 -fobjc-arc \
    -I"${ROOT_DIR}/src" \
    "${ROOT_DIR}/src/core/ZipUnpacker.cpp" \
    "${ROOT_DIR}/src/ios/HtmlVideoExporter.mm" \
    "${ROOT_DIR}/src/ios/HTML2VideoApp.mm" \
    -framework UIKit \
    -framework Foundation \
    -framework WebKit \
    -framework AVFoundation \
    -framework AVKit \
    -framework CoreMedia \
    -framework CoreVideo \
    -framework CoreGraphics \
    -framework QuartzCore \
    -framework Photos \
    -framework UniformTypeIdentifiers \
    -o "${APP_IPA}/HTML2Video"

cp "${ROOT_DIR}/ios_resources/Info.plist" "${APP_IPA}/Info.plist"
cp -R "${APP_IPA}/." "${APP_TIPA}/"

echo "[3/4] Signing standard sideload IPA (ESign / Feather / Sideloadly / AltStore / Scarlet)..."
codesign --force --sign - "${APP_IPA}/HTML2Video"
(
    cd "${IPA_STAGE}"
    zip -qry "${DIST_DIR}/HTML2Video.ipa" Payload
)

echo "[4/4] Signing TrollStore TIPA..."
if command -v ldid >/dev/null 2>&1; then
    ldid -S"${ROOT_DIR}/ios_resources/entitlements.plist" "${APP_TIPA}/HTML2Video"
else
    codesign --force --sign - --entitlements "${ROOT_DIR}/ios_resources/entitlements.plist" "${APP_TIPA}/HTML2Video"
fi
(
    cd "${TIPA_STAGE}"
    zip -qry "${DIST_DIR}/HTML2Video.tipa" Payload
)

echo "Build complete:"
ls -lh "${DIST_DIR}"
