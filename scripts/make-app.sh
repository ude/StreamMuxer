#!/bin/bash
# Builds StreamMuxer in release mode and assembles a double-clickable
# StreamMuxer.app bundle in dist/.
#
# Usage:
#   Scripts/make-app.sh                 # app that uses system/Homebrew ffmpeg
#   Scripts/make-app.sh --bundle-ffmpeg # also embeds the local ffmpeg/ffprobe binaries
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="StreamMuxer"
BUNDLE_ID="io.playtomic.streammuxer"
VERSION="1.0.0"
DIST_DIR="dist"
APP_DIR="$DIST_DIR/$APP_NAME.app"

echo "==> Building release binary…"
swift build -c release

echo "==> Assembling ${APP_DIR}…"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp ".build/release/$APP_NAME" "$APP_DIR/Contents/MacOS/$APP_NAME"

# Bundled SPM resources (Bundle.module), if present in the build output.
if [ -d ".build/release/${APP_NAME}_${APP_NAME}.bundle" ]; then
  cp -R ".build/release/${APP_NAME}_${APP_NAME}.bundle" "$APP_DIR/Contents/Resources/"
fi

cat > "$APP_DIR/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$VERSION</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.video</string>
</dict>
</plist>
PLIST

if [ "${1:-}" = "--bundle-ffmpeg" ]; then
  echo "==> Embedding ffmpeg/ffprobe…"
  FFMPEG_PATH="$(command -v ffmpeg || true)"
  FFPROBE_PATH="$(command -v ffprobe || true)"
  if [ -z "$FFMPEG_PATH" ] || [ -z "$FFPROBE_PATH" ]; then
    echo "error: ffmpeg/ffprobe not found in PATH; cannot embed." >&2
    exit 1
  fi
  # FFmpegPaths looks next to the executable inside Contents/MacOS.
  cp "$FFMPEG_PATH" "$APP_DIR/Contents/MacOS/ffmpeg"
  cp "$FFPROBE_PATH" "$APP_DIR/Contents/MacOS/ffprobe"
  chmod +x "$APP_DIR/Contents/MacOS/ffmpeg" "$APP_DIR/Contents/MacOS/ffprobe"
  echo "    NOTE: Homebrew ffmpeg links dylibs from /opt/homebrew; the embedded"
  echo "    copies only work on machines with those libraries present."
fi

# Ad-hoc signature so macOS Gatekeeper allows launching locally.
codesign --force --deep --sign - "$APP_DIR"

echo "==> Done: $APP_DIR"
echo "    Open with: open \"$APP_DIR\""
