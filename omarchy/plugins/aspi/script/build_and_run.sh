#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
APP_NAME="Aspi"
LEGACY_APP_NAMES=("ASPI" "BackgroundComputerUse")
BUNDLE_ID="com.bryllim.aspi"
MIN_SYSTEM_VERSION="14.0"
DEV_KEYCHAIN="${ASPI_DEV_KEYCHAIN:-${BACKGROUND_COMPUTER_USE_DEV_KEYCHAIN:-$HOME/Library/Keychains/aspi-dev.keychain-db}}"
USE_DEV_KEYCHAIN=0

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
RESOURCE_DIR="$ROOT_DIR/Sources/BackgroundComputerUse/Resources"
INSTALL_DIR="${BACKGROUND_COMPUTER_USE_INSTALL_DIR:-$HOME/Applications}"
INSTALLED_APP_BUNDLE="$INSTALL_DIR/$APP_NAME.app"
APP_CONTENTS="$APP_BUNDLE/Contents"
APP_MACOS="$APP_CONTENTS/MacOS"
APP_RESOURCES="$APP_CONTENTS/Resources"
APP_BINARY="$APP_MACOS/$APP_NAME"
INFO_PLIST="$APP_CONTENTS/Info.plist"

if [ -z "${BACKGROUND_COMPUTER_USE_SIGNING_IDENTITY:-}" ] && [ ! -f "$DEV_KEYCHAIN" ]; then
  "$ROOT_DIR/script/bootstrap_signing_identity.sh"
fi

if [ -n "${BACKGROUND_COMPUTER_USE_SIGNING_IDENTITY:-}" ]; then
  SIGNING_IDENTITY="$BACKGROUND_COMPUTER_USE_SIGNING_IDENTITY"
else
  SIGNING_IDENTITY=""

  if [ -d "$APP_BUNDLE" ]; then
    PREFERRED_CERT_SHA1=$(codesign -d -r- "$APP_BUNDLE" 2>&1 | sed -n 's/.*certificate root = H"\([[:xdigit:]]*\)".*/\1/p' | head -1)
    if [ -n "$PREFERRED_CERT_SHA1" ] && [ -f "$DEV_KEYCHAIN" ]; then
      MATCHING_IDENTITY=$(security find-identity -v -p codesigning "$DEV_KEYCHAIN" 2>/dev/null | awk -v target="$PREFERRED_CERT_SHA1" '$2 == target { print $2; exit }')
      if [ -n "$MATCHING_IDENTITY" ]; then
        SIGNING_IDENTITY="$MATCHING_IDENTITY"
        USE_DEV_KEYCHAIN=1
      fi
    fi
  fi

  if [ -z "$SIGNING_IDENTITY" ] && [ -f "$DEV_KEYCHAIN" ]; then
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning "$DEV_KEYCHAIN" 2>/dev/null | awk 'NR==1 {print $2}')
    if [ -n "$SIGNING_IDENTITY" ]; then
      USE_DEV_KEYCHAIN=1
    fi
  fi

  if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY=$(security find-identity -v -p codesigning 2>/dev/null | awk 'NR==1 {print $2}')
  fi

  if [ -z "$SIGNING_IDENTITY" ]; then
    SIGNING_IDENTITY="-"
  fi
fi

cd "$ROOT_DIR"

pkill -x "$APP_NAME" >/dev/null 2>&1 || true
for LEGACY_APP_NAME in "${LEGACY_APP_NAMES[@]}"; do
  pkill -x "$LEGACY_APP_NAME" >/dev/null 2>&1 || true
done

swift build --product "$APP_NAME"
BUILD_BINARY="$(swift build --show-bin-path)/$APP_NAME"

mkdir -p "$APP_BUNDLE"
rm -rf "$APP_CONTENTS"
mkdir -p "$APP_MACOS" "$APP_RESOURCES"
cp "$BUILD_BINARY" "$APP_BINARY"
chmod +x "$APP_BINARY"
cp -R "$RESOURCE_DIR/." "$APP_RESOURCES/"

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
  <key>CFBundleDisplayName</key>
  <string>$APP_NAME</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundleIconName</key>
  <string>AppIcon</string>
  <key>NSHumanReadableCopyright</key>
  <string>Made by Bryl Lim</string>
  <key>NSMicrophoneUsageDescription</key>
  <string>Aspi uses the microphone to transcribe spoken desktop-agent instructions while the Agent microphone toggle is enabled.</string>
  <key>NSSpeechRecognitionUsageDescription</key>
  <string>Aspi uses speech recognition to turn spoken desktop-agent instructions into local commands.</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>$MIN_SYSTEM_VERSION</string>
  <key>NSPrincipalClass</key>
  <string>NSApplication</string>
</dict>
</plist>
PLIST

if [ "$USE_DEV_KEYCHAIN" -eq 1 ]; then
  security unlock-keychain -p "${BACKGROUND_COMPUTER_USE_DEV_KEYCHAIN_PASSWORD:-}" "$DEV_KEYCHAIN"
fi

if [ "$USE_DEV_KEYCHAIN" -eq 1 ]; then
  /usr/bin/codesign \
    --force \
    --sign "$SIGNING_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    --timestamp=none \
    --keychain "$DEV_KEYCHAIN" \
    "$APP_BUNDLE"
else
  /usr/bin/codesign \
    --force \
    --sign "$SIGNING_IDENTITY" \
    --identifier "$BUNDLE_ID" \
    --timestamp=none \
    "$APP_BUNDLE"
fi

open_app() {
  mkdir -p "$INSTALL_DIR"
  rm -rf "$INSTALLED_APP_BUNDLE"
  for LEGACY_APP_NAME in "${LEGACY_APP_NAMES[@]}"; do
    rm -rf "$INSTALL_DIR/$LEGACY_APP_NAME.app"
  done
  cp -R "$APP_BUNDLE" "$INSTALLED_APP_BUNDLE"
  /usr/bin/open "$INSTALLED_APP_BUNDLE"
}

case "$MODE" in
  run)
    open_app
    ;;
  --debug|debug)
    lldb -- "$APP_BINARY"
    ;;
  --verify|verify)
    open_app
    sleep 1
    pgrep -x "$APP_NAME" >/dev/null
    ;;
  *)
    echo "usage: $0 [run|--debug|--verify]" >&2
    exit 2
    ;;
esac
