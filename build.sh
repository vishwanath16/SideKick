#!/bin/bash
# Builds SideKick.app.
#   ./build.sh           → build/SideKick.app
#   ./build.sh install   → also copy to /Applications and launch it
#   ./build.sh release   → universal (Apple Silicon + Intel) build, zipped for GitHub Releases
#                          VERSION=1.2.0 ./build.sh release → build/SideKick-1.2.0.zip
#
# Signing: by default the app is ad-hoc signed. macOS ties the Accessibility
# permission to the exact build, so after a *rebuild* you must grant it again
# (restarts are fine). To avoid that, set SIGN_IDENTITY to a code-signing
# certificate name, e.g.  SIGN_IDENTITY="Apple Development: you@example.com" ./build.sh install
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="SideKick"
BUNDLE_ID="app.sidekick.mouse"
MODE="${1:-}"
VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="$(date +%Y%m%d%H%M)"
APP="build/$APP_NAME.app"
IDENTITY="${SIGN_IDENTITY:--}"

ARCH_FLAGS=()
if [ "$MODE" = "release" ]; then
    ARCH_FLAGS=(--arch arm64 --arch x86_64)
fi

# Some Command Line Tools releases ship an SDK whose SwiftUI needs a compiler plugin they
# don't include, so nothing that uses @State compiles. If the default SDK can't build a
# tiny SwiftUI view, use the newest installed SDK that can. Set SDKROOT to choose one yourself.
can_build_swiftui() {
    printf 'import SwiftUI\nstruct V: View { @State var x = 0; var body: some View { Text("\\(x)") } }\n' \
        | xcrun swiftc -typecheck "$@" - >/dev/null 2>&1
}
if [ -z "${SDKROOT:-}" ] && ! can_build_swiftui; then
    for sdk in $(ls -d "$(xcode-select -p)"/SDKs/MacOSX*.*.sdk 2>/dev/null | sort -rV); do
        if can_build_swiftui -sdk "$sdk"; then
            export SDKROOT="$sdk"
            echo "▸ The default macOS SDK can't build SwiftUI here; using $(basename "$sdk")"
            break
        fi
    done
fi

echo "▸ Compiling…"
swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"}
BIN="$(swift build -c release ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} --show-bin-path)/$APP_NAME"

if [ ! -f Resources/AppIcon.icns ]; then
    echo "▸ Generating icon…"
    mkdir -p Resources build
    rm -rf build/AppIcon.iconset
    swift scripts/make_icon.swift build/AppIcon.iconset
    iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns
fi

echo "▸ Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP_NAME</string>
    <key>CFBundleDisplayName</key><string>$APP_NAME</string>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key><string>$APP_NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>SideKick</string>
</dict>
</plist>
EOF

echo "▸ Signing (identity: $IDENTITY)…"
codesign --force --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
codesign --verify --strict "$APP"

echo "✓ Built $APP"

if [ "$MODE" = "release" ]; then
    ZIP="build/$APP_NAME-$VERSION.zip"
    rm -f "$ZIP"
    ditto -c -k --keepParent "$APP" "$ZIP"
    echo "✓ Release archive: $ZIP ($(lipo -archs "$APP/Contents/MacOS/$APP_NAME"))"
fi

if [ "$MODE" = "install" ]; then
    echo "▸ Installing to /Applications…"
    pkill -x "$APP_NAME" 2>/dev/null || true
    sleep 0.5
    rm -rf "/Applications/$APP_NAME.app"
    cp -R "$APP" "/Applications/"
    if [ "$IDENTITY" = "-" ]; then
        # An ad-hoc build can't reuse the previous build's permission; clear the stale
        # entry so macOS asks cleanly instead of showing a switch that silently doesn't work.
        tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
    fi
    open "/Applications/$APP_NAME.app"
    echo "✓ Installed and launched /Applications/$APP_NAME.app"
fi
