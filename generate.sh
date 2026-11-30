#!/bin/bash
# ---------------------------------------------------------------------------
# Generates CiscoRepackager.xcodeproj from project.yml and opens it in Xcode.
#
#   brew install xcodegen        (one time)
#   bash generate.sh
# ---------------------------------------------------------------------------
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
cd "$HERE"

if [ "$(id -u)" -eq 0 ]; then
    echo "Do not run this with sudo."
    exit 1
fi

if ! command -v xcodegen >/dev/null 2>&1; then
    echo "xcodegen not found."
    echo "Install it with:  brew install xcodegen"
    echo "(or: mint install yonaskolb/xcodegen)"
    exit 1
fi

if [ ! -f "Resources/Assets.xcassets/AppIcon.appiconset/icon_512x512@2x.png" ]; then
    echo "==> App icon missing, regenerating"
    python3 Tools/make_icon.py || {
        echo "Icon generation needs Pillow:  python3 -m pip install --user Pillow"
        exit 1
    }
fi

xcodegen generate

echo
echo "Generated: $HERE/CiscoRepackager.xcodeproj"
echo "Version:   2.0 (edit MARKETING_VERSION in project.yml to change it)"

if [ "${1:-}" != "--no-open" ]; then
    open CiscoRepackager.xcodeproj
fi
