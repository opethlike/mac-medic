#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
PROJECT_DIR="${SCRIPT_DIR:h}"
APP_BUNDLE="${PROJECT_DIR}/Mac Medic.app"
CONTENTS_DIR="${APP_BUNDLE}/Contents"
MACOS_DIR="${CONTENTS_DIR}/MacOS"
RESOURCES_DIR="${CONTENTS_DIR}/Resources"

export CLANG_MODULE_CACHE_PATH="/tmp/clang-module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="/tmp/swift-module-cache"
export TMPDIR="/tmp"

echo "==> Building MacMedicApp (release, arm64)..."
cd "${PROJECT_DIR}"
swift build -c release \
  --disable-sandbox \
  --cache-path /tmp/spm-cache \
  --manifest-cache local \
  -Xswiftc -module-cache-path -Xswiftc /tmp/swift-module-cache \
  -Xcc -fmodules-cache-path=/tmp/clang-module-cache \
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
swift -module-cache-path /tmp/swift-module-cache "${SCRIPT_DIR}/generate_icon.swift" "${RESOURCES_DIR}/AppIcon.icns"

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
