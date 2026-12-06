#!/usr/bin/env bash
# Builds an Apple silicon (arm64) release binary and wraps it in Nucleus.app
# (ad-hoc signed) under ./dist. Intel Macs are not supported.
# Usage: scripts/bundle.sh [version]
set -euo pipefail

VERSION="${1:-0.1.0}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/Nucleus.app"

cd "$ROOT"
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Nucleus"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/Nucleus"

# Sparkle (automatic updates) ships as a framework inside the app.
SPARKLE_FW="$(dirname "$BIN")/Sparkle.framework"
if [ ! -d "$SPARKLE_FW" ]; then
  SPARKLE_FW="$(find "$ROOT/.build/artifacts" -type d -name Sparkle.framework -path '*macos*' | head -1)"
fi
if [ -n "$SPARKLE_FW" ] && [ -d "$SPARKLE_FW" ]; then
  ditto "$SPARKLE_FW" "$APP/Contents/Frameworks/Sparkle.framework"
  install_name_tool -add_rpath "@executable_path/../Frameworks" "$APP/Contents/MacOS/Nucleus" 2>/dev/null || true
else
  echo "warning: Sparkle.framework not found; the app will not launch without it" >&2
fi

# Update feed + the public half of the update-signing key (scripts/setup-sparkle-keys.sh).
SPARKLE_KEY=""
if [ -f "$ROOT/scripts/sparkle-public-key.txt" ]; then
  SPARKLE_KEY="$(tr -d '[:space:]' < "$ROOT/scripts/sparkle-public-key.txt")"
fi
SPARKLE_PLIST=""
if [ -n "$SPARKLE_KEY" ]; then
  SPARKLE_PLIST="  <key>SUFeedURL</key><string>https://raw.githubusercontent.com/dmccullo/Nucleus/main/appcast.xml</string>
  <key>SUPublicEDKey</key><string>${SPARKLE_KEY}</string>
  <key>SUEnableAutomaticChecks</key><true/>"
fi

# The user guide, opened by Help → Nucleus Help.
cp "$ROOT/docs/HELP.md" "$APP/Contents/Resources/HELP.md"

# App icon: build AppIcon.icns from the 1024px master (Resources/AppIcon/icon.svg).
ICON_SRC="$ROOT/Resources/AppIcon/icon_1024.png"
if [ -f "$ICON_SRC" ]; then
  ICONSET="$(mktemp -d)/AppIcon.iconset"
  mkdir -p "$ICONSET"
  for s in 16 32 128 256 512; do
    sips -z "$s" "$s" "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z "$((s * 2))" "$((s * 2))" "$ICON_SRC" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Nucleus</string>
  <key>CFBundleDisplayName</key><string>Nucleus</string>
  <key>CFBundleIdentifier</key><string>org.nucleus-editor.Nucleus</string>
  <key>CFBundleExecutable</key><string>Nucleus</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.developer-tools</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSSupportsAutomaticTermination</key><false/>
${SPARKLE_PLIST}
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Text</string>
      <key>CFBundleTypeRole</key><string>Editor</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.text</string>
        <string>public.source-code</string>
        <string>public.data</string>
        <string>public.folder</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST

# Signing. By default an ad-hoc signature, which is enough to run your own build.
# Release builds set SIGN_IDENTITY to a "Developer ID Application: …" certificate
# so the app can be notarized (see docs/RELEASING.md).
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
if [ "$SIGN_IDENTITY" = "-" ]; then
  codesign --force --deep --sign - "$APP"
else
  # Inside-out, as Sparkle documents for Developer ID: its helpers, then the
  # framework, then the app.
  FW="$APP/Contents/Frameworks/Sparkle.framework"
  if [ -d "$FW" ]; then
    sign() { codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$@"; }
    [ -d "$FW/Versions/B/XPCServices/Installer.xpc" ] && sign "$FW/Versions/B/XPCServices/Installer.xpc"
    [ -d "$FW/Versions/B/XPCServices/Downloader.xpc" ] && sign --preserve-metadata=entitlements "$FW/Versions/B/XPCServices/Downloader.xpc"
    [ -e "$FW/Versions/B/Autoupdate" ] && sign "$FW/Versions/B/Autoupdate"
    [ -d "$FW/Versions/B/Updater.app" ] && sign "$FW/Versions/B/Updater.app"
    sign "$FW"
  fi
  codesign --force --options runtime --timestamp \
    --entitlements "$ROOT/scripts/Nucleus.entitlements" \
    --sign "$SIGN_IDENTITY" "$APP"
fi
codesign --verify --strict "$APP"
# Nudge Finder and the Dock to pick up a changed icon.
touch "$APP"

echo "Built $APP"
