#!/bin/sh
set -eu

# Builds direct Vein binaries (veind, vein, vein-app), renders the custom geometric
# branching-Vein squircle macOS .icns icon, and bundles dist/Vein.app.
#
# Usage:
#   sh scripts/bundle-app.sh          # release build
#   sh scripts/bundle-app.sh --dev    # fast dev build

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

BLOOD="${BLOOD_BIN:-$HOME/.blood/bin/blood}"
if [ ! -x "$BLOOD" ]; then
    BLOOD="$(command -v blood || true)"
fi
if [ -z "$BLOOD" ] || [ ! -x "$BLOOD" ]; then
    echo "error: could not find blood compiler (set BLOOD_BIN or add ~/.blood/bin to PATH)" >&2
    exit 1
fi

BUILD_FLAGS=""
if [ "${1:-}" = "--dev" ]; then
    BUILD_FLAGS="--dev"
    echo "==> Building Vein (dev mode)..."
else
    echo "==> Building Vein (release mode)..."
fi

mkdir -p dist

echo "==> [1/4] Building direct binaries into dist/..."
"$BLOOD" build veind.main $BUILD_FLAGS -o dist/veind
"$BLOOD" build vein.cli.main $BUILD_FLAGS -o dist/vein
"$BLOOD" build vein.app.main $BUILD_FLAGS -o dist/vein-app

echo "==> [2/4] Generating geometric branching-Vein squircle icon..."
swift scripts/generate-icon.swift dist/Vein.iconset dist/vein-icon-preview.png
iconutil -c icns dist/Vein.iconset -o dist/Vein.icns
rm -rf dist/Vein.iconset

echo "==> [3/4] Assembling dist/Vein.app bundle..."
APP="dist/Vein.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cp dist/vein-app "$APP/Contents/MacOS/Vein"
cp dist/veind "$APP/Contents/MacOS/veind"
cp dist/vein "$APP/Contents/MacOS/vein-cli"
cp dist/Vein.icns "$APP/Contents/Resources/Vein.icns"
chmod +x "$APP/Contents/MacOS/Vein" "$APP/Contents/MacOS/veind" "$APP/Contents/MacOS/vein-cli"

cat > "$APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Vein</string>
    <key>CFBundleExecutable</key>
    <string>Vein</string>
    <key>CFBundleIconFile</key>
    <string>Vein</string>
    <key>CFBundleIdentifier</key>
    <string>dev.jenewland.vein</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>Vein</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.developer-tools</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
EOF

echo "==> [4/4] Done!"
echo ""
echo "Built artifacts:"
echo "  App bundle : $ROOT/dist/Vein.app"
echo "  Daemon     : $ROOT/dist/veind"
echo "  CLI + MCP  : $ROOT/dist/vein"
echo "  GUI binary : $ROOT/dist/vein-app"
echo "  App icon   : $ROOT/dist/Vein.icns"
echo ""
echo "Launch with:  open dist/Vein.app"
