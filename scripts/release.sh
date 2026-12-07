#!/usr/bin/env bash
# Builds, signs, notarizes and publishes a Nucleus release from your Mac, and adds it
# to the Sparkle appcast so installed copies update themselves.
# Usage: scripts/release.sh 0.1.0
# One-time setup: docs/RELEASING.md.
set -euo pipefail

VERSION="${1:?usage: scripts/release.sh <version, e.g. 0.1.0>}"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Version must look like 1.2.3" >&2; exit 1; }
TAG="v$VERSION"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="dmccullo/Nucleus"
NOTARY_PROFILE="${NOTARY_PROFILE:-nucleus-notary}"
SIGN_IDENTITY="${SIGN_IDENTITY:-Developer ID Application}"
cd "$ROOT"

fail() { echo "error: $*" >&2; exit 1; }

# --- Preflight -----------------------------------------------------------------------
[ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || fail "switch to the main branch first"
[ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first"
git pull --ff-only --quiet
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null && fail "$TAG already exists"
command -v gh >/dev/null || fail "install the GitHub CLI: brew install gh"
gh auth status >/dev/null 2>&1 || fail "sign in to GitHub: gh auth login"
security find-identity -v -p codesigning | grep -q "Developer ID Application" \
  || fail "no Developer ID Application certificate in your keychain (docs/RELEASING.md, step 1)"
xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1 \
  || fail "no notarization credentials saved as '$NOTARY_PROFILE' (docs/RELEASING.md, step 2)"
[ -s scripts/sparkle-public-key.txt ] || fail "no Sparkle key yet: run scripts/setup-sparkle-keys.sh (docs/RELEASING.md, step 3)"

# --- Build, sign, notarize ---------------------------------------------------------------
echo "==> Building and signing Nucleus $VERSION"
SIGN_IDENTITY="$SIGN_IDENTITY" scripts/bundle.sh "$VERSION"
echo "==> Packaging and notarizing (this takes a few minutes)"
SIGN_IDENTITY="$SIGN_IDENTITY" NOTARY_PROFILE="$NOTARY_PROFILE" scripts/package.sh "$VERSION"
DMG="dist/Nucleus-$VERSION.dmg"
ZIP="dist/Nucleus-$VERSION.zip"
spctl --assess --type open --context context:primary-signature -v "$DMG"

# --- Sign the update for Sparkle and add it to the appcast ------------------------------
SIGN_UPDATE="$(find "$ROOT/.build/artifacts" -type f -name sign_update -perm -u+x | head -1)"
[ -x "$SIGN_UPDATE" ] || fail "couldn't find Sparkle's sign_update tool"
SIGNATURE="$("$SIGN_UPDATE" "$DMG")"   # sparkle:edSignature="…" length="…"
PUBDATE="$(LC_ALL=C date -u "+%a, %d %b %Y %H:%M:%S +0000")"
ITEM_FILE="$(mktemp)"
cat > "$ITEM_FILE" <<ITEM
    <item>
      <title>Version $VERSION</title>
      <pubDate>$PUBDATE</pubDate>
      <sparkle:version>$VERSION</sparkle:version>
      <sparkle:shortVersionString>$VERSION</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
      <sparkle:releaseNotesLink>https://github.com/$REPO/releases/tag/$TAG</sparkle:releaseNotesLink>
      <enclosure url="https://github.com/$REPO/releases/download/$TAG/Nucleus-$VERSION.dmg" $SIGNATURE type="application/octet-stream"/>
    </item>
ITEM
awk -v itemfile="$ITEM_FILE" '
  { print }
  /<!-- releases -->/ { while ((getline line < itemfile) > 0) print line }
' appcast.xml > appcast.xml.new && mv appcast.xml.new appcast.xml
rm -f "$ITEM_FILE"

# --- Publish: release files first, then the appcast that points at them -------------------
echo "==> Publishing $TAG"
# What's new comes from docs/releases/<version>.md when it exists (shown in the update window).
INSTALL="**Install:** download **Nucleus-$VERSION.dmg**, open it and drag Nucleus to Applications. Signed and notarized by Apple. Needs a Mac with Apple silicon and macOS 14 or later. Installed copies update themselves."
NOTES_FILE="docs/releases/$VERSION.md"
if [ -f "$NOTES_FILE" ]; then
  NOTES="$(cat "$NOTES_FILE")"$'\n\n'"$INSTALL"
else
  NOTES="$INSTALL"
fi
gh release create "$TAG" "$DMG" "$ZIP" --repo "$REPO" --target main \
  --title "Nucleus $VERSION" --notes "$NOTES"
git add appcast.xml
git commit --quiet -m "Release $VERSION"
git push --quiet origin main
git fetch --quiet --tags

echo "==> Done: https://github.com/$REPO/releases/tag/$TAG"
