#!/bin/bash
set -euo pipefail

# Usage:
#   ./Scripts/package_app.sh            # release build → MyUsage.app
#   ./Scripts/package_app.sh --debug    # debug build  → MyUsage-debug.app
#
# Debug mode keeps DEBUG-gated code (Settings → Debug → Mock multi-account)
# alive and writes to a separate bundle so the release artifact isn't
# overwritten. `swift run` on its own doesn't work for this app — menu-
# bar apps need a real .app bundle with Info.plist for NSStatusItem +
# LSUIElement to initialise.

BUILD_CONFIG="release"
BUNDLE_SUFFIX=""
for arg in "$@"; do
    case "$arg" in
        --debug)
            BUILD_CONFIG="debug"
            BUNDLE_SUFFIX="-debug"
            ;;
    esac
done

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
APP_NAME="MyUsage"
BUNDLE_ID="com.zchan0.MyUsage"
BUILD_DIR="${PROJECT_DIR}/.build/${BUILD_CONFIG}"
APP_BUNDLE="${PROJECT_DIR}/${APP_NAME}${BUNDLE_SUFFIX}.app"
SOURCE_PLIST="${PROJECT_DIR}/MyUsage/Resources/Info.plist"

if [ -f "$SOURCE_PLIST" ]; then
    DEFAULT_VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$SOURCE_PLIST")"
    DEFAULT_BUILD="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$SOURCE_PLIST")"
else
    DEFAULT_VERSION="0.1.0"
    DEFAULT_BUILD="1"
fi

VERSION="${MYUSAGE_VERSION:-$DEFAULT_VERSION}"
BUILD_NUMBER="${MYUSAGE_BUILD:-$DEFAULT_BUILD}"

cd "$PROJECT_DIR"

echo "==> Building ${BUILD_CONFIG}…"
swift build -c "${BUILD_CONFIG}"

echo "==> Assembling ${APP_NAME}${BUNDLE_SUFFIX}.app…"
rm -rf "$APP_BUNDLE"
mkdir -p "${APP_BUNDLE}/Contents/MacOS"
mkdir -p "${APP_BUNDLE}/Contents/Resources"

cp "${BUILD_DIR}/${APP_NAME}" "${APP_BUNDLE}/Contents/MacOS/${APP_NAME}"

# Copy SPM resource bundle (contains Icons/, AppIcon.appiconset)
RESOURCE_BUNDLE="${BUILD_DIR}/${APP_NAME}_${APP_NAME}.bundle"
if [ -d "$RESOURCE_BUNDLE" ]; then
    cp -R "$RESOURCE_BUNDLE" "${APP_BUNDLE}/Contents/Resources/"
fi

# Compile native macOS 26 Light/Dark AppIcon.icon into Assets.car and copy full fallback AppIcon.icns
if [ -d "${PROJECT_DIR}/MyUsage/Resources/AppIcon.icon" ]; then
    ACTOOL_TMP="$(mktemp -d)"
    xcrun actool "${PROJECT_DIR}/MyUsage/Resources/AppIcon.icon" \
        --compile "${ACTOOL_TMP}" \
        --app-icon AppIcon \
        --platform macosx \
        --minimum-deployment-target 26.0 \
        --output-partial-info-plist "${ACTOOL_TMP}/partial.plist" >/dev/null
    if [ -f "${ACTOOL_TMP}/Assets.car" ]; then
        cp "${ACTOOL_TMP}/Assets.car" "${APP_BUNDLE}/Contents/Resources/Assets.car"
    fi
    rm -rf "${ACTOOL_TMP}"
fi
if [ -f "${PROJECT_DIR}/MyUsage/Resources/AppIcon.icns" ]; then
    cp "${PROJECT_DIR}/MyUsage/Resources/AppIcon.icns" "${APP_BUNDLE}/Contents/Resources/AppIcon.icns"
fi

# Copy Info.plist if it exists, otherwise generate one
if [ -f "${PROJECT_DIR}/MyUsage/Resources/Info.plist" ]; then
    cp "${PROJECT_DIR}/MyUsage/Resources/Info.plist" "${APP_BUNDLE}/Contents/Info.plist"
else
    cat > "${APP_BUNDLE}/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>
    <string>${BUNDLE_ID}</string>
    <key>CFBundleName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>
    <string>${APP_NAME}</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
PLIST
fi

# Ensure CFBundleExecutable is set (the copied plist may not have it)
if ! /usr/libexec/PlistBuddy -c "Print :CFBundleExecutable" "${APP_BUNDLE}/Contents/Info.plist" &>/dev/null; then
    /usr/libexec/PlistBuddy -c "Add :CFBundleExecutable string ${APP_NAME}" "${APP_BUNDLE}/Contents/Info.plist"
fi
if ! /usr/libexec/PlistBuddy -c "Print :CFBundlePackageType" "${APP_BUNDLE}/Contents/Info.plist" &>/dev/null; then
    /usr/libexec/PlistBuddy -c "Add :CFBundlePackageType string APPL" "${APP_BUNDLE}/Contents/Info.plist"
fi

# Patch version from env (overrides the copied Info.plist value)
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString ${VERSION}" "${APP_BUNDLE}/Contents/Info.plist" \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string ${VERSION}" "${APP_BUNDLE}/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion ${BUILD_NUMBER}" "${APP_BUNDLE}/Contents/Info.plist" \
    || /usr/libexec/PlistBuddy -c "Add :CFBundleVersion string ${BUILD_NUMBER}" "${APP_BUNDLE}/Contents/Info.plist"

# Ad-hoc code sign
SIGNING="${MYUSAGE_SIGNING:-adhoc}"
if [ "$SIGNING" = "adhoc" ]; then
    echo "==> Ad-hoc signing…"
    codesign --force --deep --sign - "$APP_BUNDLE"
else
    echo "==> Signing with identity: $SIGNING"
    codesign --force --deep --sign "$SIGNING" "$APP_BUNDLE"
fi

echo "==> Done: ${APP_BUNDLE}"
echo "    Version: ${VERSION} (${BUILD_NUMBER})"
echo "    Run: open ${APP_BUNDLE}"
