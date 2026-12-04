#!/usr/bin/env bash
# Packages dist/Nucleus.app for download: a drag-to-Applications DMG and a ZIP.
# Run scripts/bundle.sh first. Notarizes when NOTARY_* variables are set.
# Usage: scripts/package.sh <version>
set -euo pipefail

VERSION="${1:?usage: scripts/package.sh <version>}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="$ROOT/dist/Nucleus.app"
DMG="$ROOT/dist/Nucleus-$VERSION.dmg"
ZIP="$ROOT/dist/Nucleus-$VERSION.zip"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"

[ -d "$APP" ] || { echo "Missing $APP — run scripts/bundle.sh first." >&2; exit 1; }
rm -f "$DMG" "$ZIP"

# DMG: the app next to an Applications shortcut, so installing is one drag.
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Nucleus $VERSION" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

if [ "$SIGN_IDENTITY" != "-" ]; then
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"
fi

# Notarize (needs an Apple Developer account; see docs/RELEASING.md).
if [ -n "${NOTARY_APPLE_ID:-}" ] && [ -n "${NOTARY_TEAM_ID:-}" ] && [ -n "${NOTARY_PASSWORD:-}" ]; then
  xcrun notarytool submit "$DMG" \
    --apple-id "$NOTARY_APPLE_ID" --team-id "$NOTARY_TEAM_ID" --password "$NOTARY_PASSWORD" --wait
  xcrun stapler staple "$DMG"
  xcrun stapler staple "$APP"
fi

# ZIP of the app (ditto keeps the signature and metadata intact).
ditto -c -k --sequesterRsrc --keepParent "$APP" "$ZIP"

echo "Built $DMG"
echo "Built $ZIP"
