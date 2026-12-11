#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
APP_BUNDLE="${PROJECT_DIR}/Mac Medic.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

TMP_BASE="${TMPDIR:-/tmp}"
TMP_BASE="${TMP_BASE%/}"
BUILD_CACHE_ROOT="$(mktemp -d "${TMP_BASE}/mac-medic-build.XXXXXX")"
chmod 700 "${BUILD_CACHE_ROOT}"

cleanup() {
  if [[ -n "${BUILD_CACHE_ROOT:-}" && -d "${BUILD_CACHE_ROOT}" ]]; then
    rm -rf "${BUILD_CACHE_ROOT}"
  fi
}
trap cleanup EXIT

CLANG_CACHE_DIR="${BUILD_CACHE_ROOT}/clang-module-cache"
SWIFT_CACHE_DIR="${BUILD_CACHE_ROOT}/swift-module-cache"
SPM_CACHE_DIR="${BUILD_CACHE_ROOT}/spm-cache"
mkdir -p -m 700 "${CLANG_CACHE_DIR}" "${SWIFT_CACHE_DIR}" "${SPM_CACHE_DIR}"

export CLANG_MODULE_CACHE_PATH="${CLANG_CACHE_DIR}"
export SWIFTPM_MODULECACHE_OVERRIDE="${SWIFT_CACHE_DIR}"

echo "==> Building MacMedicApp (release, arm64)..."
cd "${PROJECT_DIR}"
swift build -c release \
  --cache-path "${SPM_CACHE_DIR}" \
  --manifest-cache local \
  -Xswiftc -module-cache-path -Xswiftc "${SWIFT_CACHE_DIR}" \
  -Xcc "-fmodules-cache-path=${CLANG_CACHE_DIR}" \
  --product MacMedicApp

BIN_PATH="${PROJECT_DIR}/.build/release/MacMedicApp"
if [[ ! -f "${BIN_PATH}" ]]; then
  echo "ERROR: Built binary not found at ${BIN_PATH}" >&2
  exit 1
fi

echo "==> Assembling Mac Medic.app bundle..."
rm -rf "${APP_BUNDLE}"
mkdir -p "${MACOS_DIR}" "${RESOURCES_DIR}"

cp "${BIN_PATH}" "${MACOS_DIR}/MacMedicApp"
chmod +x "${MACOS_DIR}/MacMedicApp"

echo "==> Generating AppIcon.icns..."
swift -module-cache-path "${SWIFT_CACHE_DIR}" "${SCRIPT_DIR}/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

cat > "${CONTENTS_DIR}/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Mac Medic</string>
    <key>CFBundleExecutable</key>
    <string>MacMedicApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.macmedic.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Mac Medic</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
EOF

echo "==> Validating Info.plist..."
/usr/bin/plutil -lint "${CONTENTS_DIR}/Info.plist"

echo "==> Ad-hoc codesigning Mac Medic.app..."
/usr/bin/codesign --force --deep --sign - "${APP_BUNDLE}"
/usr/bin/codesign --verify --deep --strict "${APP_BUNDLE}"

echo "==> Built & signed: ${APP_BUNDLE}"
