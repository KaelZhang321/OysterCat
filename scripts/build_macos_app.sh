#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
GAME_DIR="$ROOT_DIR/game"
BUILD_DIR="$ROOT_DIR/build"
APP_DIR="$BUILD_DIR/OysterCat.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"
GODOT_BIN="/Applications/Godot.app/Contents/MacOS/Godot"

if [[ ! -x "$GODOT_BIN" ]]; then
  echo "Error: Godot 4 binary not found at $GODOT_BIN" >&2
  exit 1
fi

echo "==> 1. Ensuring Godot project assets are pre-imported..."
"$GODOT_BIN" --headless --path "$GAME_DIR" --import >/dev/null 2>&1 || true

echo "==> 2. Preparing bundle layout at $APP_DIR..."
rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR/game"

echo "==> 3. Copying Godot 4.8 runtime, macOS window probe & game resources..."
cp "$GODOT_BIN" "$MACOS_DIR/GodotRuntime"
chmod +x "$MACOS_DIR/GodotRuntime"
if [[ -f "$ROOT_DIR/tools/window_probe.swift" ]]; then
  mkdir -p "$GAME_DIR/bin"
  swiftc -O "$ROOT_DIR/tools/window_probe.swift" -o "$MACOS_DIR/OysterWindowProbe"
  cp "$MACOS_DIR/OysterWindowProbe" "$GAME_DIR/bin/OysterWindowProbe"
  chmod +x "$MACOS_DIR/OysterWindowProbe" "$GAME_DIR/bin/OysterWindowProbe"
fi

# Copy game project excluding unit tests
rsync -a --exclude='tests' --exclude='export_presets.cfg' "$GAME_DIR/" "$RES_DIR/game/"

echo "==> 4. Compiling native Mach-O launcher (filters macOS Finder -psn_ args)..."
TMP_SRC="$(mktemp /tmp/oystercat_launcher.XXXXXX.c)"
cat > "$TMP_SRC" <<'CEOF'
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <libgen.h>
#include <mach-o/dyld.h>
#include <limits.h>

int main(int argc, char *argv[]) {
    char exe_buf[PATH_MAX];
    uint32_t size = sizeof(exe_buf);
    if (_NSGetExecutablePath(exe_buf, &size) != 0) {
        return 1;
    }
    char resolved[PATH_MAX];
    if (!realpath(exe_buf, resolved)) {
        strncpy(resolved, exe_buf, PATH_MAX - 1);
        resolved[PATH_MAX - 1] = '\0';
    }
    char macos_dir[PATH_MAX];
    strncpy(macos_dir, dirname(resolved), PATH_MAX - 1);
    macos_dir[PATH_MAX - 1] = '\0';

    char runtime_path[PATH_MAX];
    char game_path[PATH_MAX];
    snprintf(runtime_path, sizeof(runtime_path), "%s/GodotRuntime", macos_dir);
    snprintf(game_path, sizeof(game_path), "%s/../Resources/game", macos_dir);

    char **new_argv = calloc((size_t)(argc + 6), sizeof(char *));
    int idx = 0;
    new_argv[idx++] = runtime_path;
    new_argv[idx++] = "--path";
    new_argv[idx++] = game_path;
    new_argv[idx++] = "--rendering-method";
    new_argv[idx++] = "gl_compatibility";
    for (int i = 1; i < argc; i++) {
        if (strncmp(argv[i], "-psn_", 5) == 0) {
            continue;
        }
        new_argv[idx++] = argv[i];
    }
    new_argv[idx] = NULL;

    execv(runtime_path, new_argv);
    perror("execv GodotRuntime failed");
    return 1;
}
CEOF

clang -O2 -o "$MACOS_DIR/OysterCat" "$TMP_SRC"
rm -f "$TMP_SRC"
chmod +x "$MACOS_DIR/OysterCat"

echo "==> 5. Generating macOS .icns icon from icon.svg..."
TMP_ICON_DIR="$(mktemp -d /tmp/oystercat_icon.XXXXXX)"
ICONSET_DIR="$TMP_ICON_DIR/OysterCat.iconset"
mkdir -p "$ICONSET_DIR"

# Render 1024x1024 PNG using macOS WebKit/AppKit via Swift so SVG renders crisply
swift - "$GAME_DIR/icon.svg" "$TMP_ICON_DIR/icon_1024.png" <<'SWIFTEOF'
import AppKit
import Foundation

let args = CommandLine.arguments
let svgURL = URL(fileURLWithPath: args[1])
let outURL = URL(fileURLWithPath: args[2])

guard let image = NSImage(contentsOf: svgURL) else {
    fputs("Failed to load SVG\n", stderr)
    exit(1)
}
let size = NSSize(width: 1024, height: 1024)
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size.width),
    pixelsHigh: Int(size.height),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
image.draw(in: NSRect(origin: .zero, size: size))
NSGraphicsContext.restoreGraphicsState()
if let png = rep.representation(using: .png, properties: [:]) {
    try png.write(to: outURL)
}
SWIFTEOF

for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$TMP_ICON_DIR/icon_1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  dbl=$((sz * 2))
  sips -z $dbl $dbl "$TMP_ICON_DIR/icon_1024.png" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET_DIR" -o "$RES_DIR/OysterCat.icns"
rm -rf "$TMP_ICON_DIR"

echo "==> 6. Writing Info.plist..."
cat > "$CONTENTS_DIR/Info.plist" <<'PLISTEOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleExecutable</key>
    <string>OysterCat</string>
    <key>CFBundleIconFile</key>
    <string>OysterCat</string>
    <key>CFBundleIdentifier</key>
    <string>com.kael.oystercat</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>OysterCat</string>
    <key>CFBundleDisplayName</key>
    <string>桌面猫语</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.2.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key>
    <true/>
</dict>
</plist>
PLISTEOF

echo "==> 7. Applying ad-hoc macOS code signature..."
codesign --force --deep --sign - "$APP_DIR"

echo ""
echo "Built runnable macOS app successfully:"
echo "  $APP_DIR"
du -sh "$APP_DIR"
