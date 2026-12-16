#!/bin/bash
# Build "PWA Folder Runner.app" from the Swift package.
set -euo pipefail
cd "$(dirname "$0")"

# Stephen's Command Line Tools install emits two harmless ld search-path
# warnings on every build. Hide only those exact lines, streaming the
# rest live so the build never looks stuck. pipefail (set above) keeps
# a failed build failing.
echo "Building PWA Folder Runner…"
set +o pipefail
swift build -c release 2>&1 | grep -v "ld: warning: search path '/Library/Developer/CommandLineTools/"
BUILD_STATUS=${PIPESTATUS[0]}
set -o pipefail
if [ "$BUILD_STATUS" -ne 0 ]; then
    echo "Build failed — see errors above."
    exit "$BUILD_STATUS"
fi
BIN="$(swift build -c release --show-bin-path)/PWAFolderRunner"
APP="PWA Folder Runner.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PWAFolderRunner"

# App icon: draw the master PNG with the included Swift helper, resize it
# into an iconset with sips, and pack it with iconutil. Icon failure is
# non-fatal — the app still builds, just with the generic icon.
ICON_PLIST=""
if [ -f "Tools/MakeAppIcon.swift" ] && command -v sips >/dev/null 2>&1 && command -v iconutil >/dev/null 2>&1; then
    ICON_TMP="$(mktemp -d)"
    ICONSET="$ICON_TMP/AppIcon.iconset"
    mkdir -p "$ICONSET"
    if swift Tools/MakeAppIcon.swift "$ICONSET/icon_512x512@2x.png" >/dev/null 2>&1; then
        for spec in "16 icon_16x16.png" "32 icon_16x16@2x.png" "32 icon_32x32.png" \
                    "64 icon_32x32@2x.png" "128 icon_128x128.png" "256 icon_128x128@2x.png" \
                    "256 icon_256x256.png" "512 icon_256x256@2x.png" "512 icon_512x512.png"; do
            set -- $spec
            sips -z "$1" "$1" "$ICONSET/icon_512x512@2x.png" --out "$ICONSET/$2" >/dev/null 2>&1 || true
        done
        if iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" >/dev/null 2>&1; then
            ICON_PLIST="    <key>CFBundleIconFile</key><string>AppIcon</string>"
        fi
    fi
    rm -rf "$ICON_TMP"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>PWA Folder Runner</string>
    <key>CFBundleDisplayName</key><string>PWA Folder Runner</string>
    <key>CFBundleIdentifier</key><string>uk.stevegsy.pwafolderrunner</string>
    <key>CFBundleVersion</key><string>17</string>
    <key>CFBundleShortVersionString</key><string>2.4</string>
$ICON_PLIST
    <key>CFBundleExecutable</key><string>PWAFolderRunner</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key><true/>
    </dict>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS will run it locally.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true

echo "Built: $APP"
echo "Open it with: open \"$APP\""
