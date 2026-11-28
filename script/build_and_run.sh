#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="macRecorder"
BUNDLE_ID="com.thiernodiallo.macRecorder"
MIN_SYSTEM_VERSION="13.0"
VERSION="1.0.1"
BUILD_FLAGS=()
if [[ "$MODE" == "--package" ]]; then
  BUILD_FLAGS=(-c release --arch arm64 --arch x86_64)
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

if [[ "$MODE" != "--package" ]]; then
  pkill -x "$APP_NAME" >/dev/null 2>&1 || true
fi

swift build ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
BUILD_BINARY="$(swift build ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"} --show-bin-path)/$APP_NAME"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_MACOS" "$APP_CONTENTS/Resources"
cp "$ROOT_DIR/Support/macRecorder.icns" "$APP_CONTENTS/Resources/"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"

cat >"$INFO_PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>$APP_NAME</string>
  <key>CFBundleIdentifier</key>
  <string>$BUNDLE_ID</string>
  <key>CFBundleName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>macRecorder.icns</string>
  <key>CFBundleDisplayName</key>
  <string>macRecorder</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$VERSION</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
  <key>NSCameraUsageDescription</key>
  <string>macRecorder needs camera access to show and record your wide camera view.</string>
  <key>NSCameraUseExternalDeviceType</key>
  <true/>
  <key>NSCameraUseContinuityCameraDeviceType</key>
  <true/>
  <key>NSMicrophoneUsageDescription</key>
  <string>macRecorder needs microphone access to include your selected microphone in recordings.</string>
</dict>
</plist>
PLIST

open_app() {
  /usr/bin/open -n "$APP_BUNDLE"
}

case "$MODE" in
  --package)
    "$ROOT_DIR/script/package_release.sh" "$APP_BUNDLE" "$VERSION"
    ;;
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --logs|logs)
    open_app
    /usr/bin/log stream --info --style compact --predicate "process == \"$APP_NAME\""
    ;;
  --telemetry|telemetry)
    open_app
    /usr/bin/log stream --info --style compact --predicate "subsystem == \"$BUNDLE_ID\""
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--logs|--telemetry|--verify|--package]" >&2
    exit 2
    ;;
esac
