#!/bin/bash
# ---------------------------------------------------------------------------
# Fallback build: compiles CiscoRepackager.app with swiftc, no Xcode project.
# Prefer generate.sh + Xcode. Use this on machines with only the Command Line
# Tools installed.
#
#   bash build.sh
# ---------------------------------------------------------------------------
set -euo pipefail

APP="CiscoRepackager"
VERSION="2.0"
HERE="$(cd "$(dirname "$0")" && pwd)"
BUILD="$HERE/build"
BUNDLE="$BUILD/$APP.app"
DEPLOY_TARGET="13.0"

if [ "$(id -u)" -eq 0 ]; then
    echo "Do not run this script with sudo. Building requires no privileges."
    exit 1
fi

command -v swiftc >/dev/null 2>&1 || {
    echo "swiftc not found. Install the Command Line Tools:  xcode-select --install"
    exit 1
}

# --- locate sources (Sources/ subfolder, or flat next to the script) --------
if compgen -G "$HERE/Sources/*.swift" > /dev/null; then
    SRC_DIR="$HERE/Sources"
elif compgen -G "$HERE/*.swift" > /dev/null; then
    SRC_DIR="$HERE"
else
    echo "No .swift files found in $HERE or $HERE/Sources."
    exit 1
fi
SOURCES=( "$SRC_DIR"/*.swift )

rm -rf "$BUILD"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"

# --- Info.plist -------------------------------------------------------------
cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP</string>
    <key>CFBundleDisplayName</key><string>$APP</string>
    <key>CFBundleExecutable</key><string>$APP</string>
    <key>CFBundleIdentifier</key><string>com.ciscorepackager.app</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSMinimumSystemVersion</key><string>$DEPLOY_TARGET</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSSupportsAutomaticTermination</key><false/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST

# --- icon -------------------------------------------------------------------
if [ -d "$HERE/Resources/AppIcon.iconset" ]; then
    iconutil -c icns "$HERE/Resources/AppIcon.iconset" \
        -o "$BUNDLE/Contents/Resources/AppIcon.icns" 2>/dev/null \
        && echo "==> Icon embedded" \
        || echo "==> Icon skipped (iconutil failed)"
else
    echo "==> No Resources/AppIcon.iconset — run: python3 Tools/make_icon.py"
fi

# --- compile ----------------------------------------------------------------
BINARIES=()
for ARCH in arm64 x86_64; do
    echo "==> Compiling for $ARCH"
    if swiftc -parse-as-library -O -swift-version 5 \
        -target "${ARCH}-apple-macos${DEPLOY_TARGET}" \
        -o "$BUILD/$APP-$ARCH" "${SOURCES[@]}"; then
        BINARIES+=( "$BUILD/$APP-$ARCH" )
    else
        echo "    (skipping $ARCH — SDK slice unavailable)"
    fi
done

if [ ${#BINARIES[@]} -eq 0 ]; then
    echo "Compilation failed for every architecture. See the errors above."
    exit 1
fi

lipo -create -output "$BUNDLE/Contents/MacOS/$APP" "${BINARIES[@]}"
rm -f "${BINARIES[@]}"
codesign --force --sign - --timestamp=none "$BUNDLE"

echo
echo "Built: $BUNDLE  (version $VERSION)"
echo "Run:   open \"$BUNDLE\""
