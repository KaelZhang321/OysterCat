#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> 1. Building OysterCat 2.0 (arm64 native Swift release)..."
swift build -c release

BIN="$ROOT_DIR/.build/release/OysterCat"
APP="$ROOT_DIR/build/OysterCat.app"

echo "==> 2. Assembling macOS bundle at $APP..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp -f "$BIN" "$APP/Contents/MacOS/OysterCat"
cp -R "$ROOT_DIR/Resources/assets" "$APP/Contents/Resources/"
cp -R "$ROOT_DIR/Resources/sounds" "$APP/Contents/Resources/"

echo "==> 3. Generating AppIcon.icns..."
ICONSET="$ROOT_DIR/build/AppIcon.iconset"
rm -rf "$ICONSET"
mkdir -p "$ICONSET"
SRC_PNG="$ROOT_DIR/Resources/assets/cat0.png"
for sz in 16 32 64 128 256 512; do
  sips -z "$sz" "$sz" "$SRC_PNG" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null 2>&1
  sz2=$((sz * 2))
  sips -z "$sz2" "$sz2" "$SRC_PNG" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null 2>&1
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"

echo "==> 4. Writing Info.plist..."
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>OysterCat</string>
  <key>CFBundleDisplayName</key>
  <string>桌面猫语 OysterCat</string>
  <key>CFBundleIdentifier</key>
  <string>com.kael.oystercat</string>
  <key>CFBundleVersion</key>
  <string>2.0.0</string>
  <key>CFBundleShortVersionString</key>
  <string>2.0.0</string>
  <key>CFBundleExecutable</key>
  <string>OysterCat</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>13.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
  <key>NSSupportsAutomaticGraphicsSwitching</key>
  <true/>
</dict>
</plist>
PLIST

echo "==> 5. Ad-hoc signing OysterCat.app..."
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"

echo "Built runnable macOS app successfully:"
echo "  $APP"
du -sh "$APP"
