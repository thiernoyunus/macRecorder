#!/usr/bin/env bash
set -euo pipefail

APP_BUNDLE="$1"
VERSION="$2"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ARCHIVE="$(dirname "$APP_BUNDLE")/macRecorder-${VERSION}-macOS.zip"
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
STAGED_ARCHIVE="$WORK_DIR/$(basename "$ARCHIVE")"

plutil -lint "$APP_BUNDLE/Contents/Info.plist"
for architecture in arm64 x86_64; do
  lipo -verify_arch "$architecture" "$APP_BUNDLE/Contents/MacOS/macRecorder"
done

codesign --force --options runtime --timestamp \
  --entitlements "$ROOT_DIR/Support/Release.entitlements" \
  --sign "${CODESIGN_IDENTITY:?Set CODESIGN_IDENTITY to your Developer ID Application certificate}" "$APP_BUNDLE"
codesign --verify --strict --verbose=2 "$APP_BUNDLE"

ditto -c -k --keepParent "$APP_BUNDLE" "$STAGED_ARCHIVE"
if [[ -n "${NOTARY_PROFILE:-}" ]]; then
  xcrun notarytool submit "$STAGED_ARCHIVE" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$APP_BUNDLE"
  xcrun stapler validate "$APP_BUNDLE"
  spctl --assess --type execute --verbose "$APP_BUNDLE"
  rm "$STAGED_ARCHIVE"
  ditto -c -k --keepParent "$APP_BUNDLE" "$STAGED_ARCHIVE"
fi

mv "$STAGED_ARCHIVE" "$ARCHIVE"
echo "Release archive: $ARCHIVE"
