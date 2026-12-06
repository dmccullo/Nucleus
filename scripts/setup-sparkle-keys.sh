#!/usr/bin/env bash
# One-time: creates the Sparkle update-signing key pair. The private key stays in your
# login keychain (back it up: losing it means existing users can't get updates); the
# public key is written to scripts/sparkle-public-key.txt and built into the app.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift package resolve >/dev/null
TOOLS="$(dirname "$(find "$ROOT/.build/artifacts" -type f -name generate_keys -perm -u+x | head -1)")"
[ -x "$TOOLS/generate_keys" ] || { echo "Couldn't find Sparkle's generate_keys tool — run scripts/bundle.sh once first." >&2; exit 1; }

# Creates the key if there isn't one yet (macOS may ask to allow keychain access).
"$TOOLS/generate_keys" >/dev/null
"$TOOLS/generate_keys" -p | tr -d '[:space:]' > scripts/sparkle-public-key.txt
echo "Public key saved to scripts/sparkle-public-key.txt: $(cat scripts/sparkle-public-key.txt)"
echo "Commit that file. To back up the private key: $TOOLS/generate_keys -x ~/Desktop/nucleus-sparkle-private-key"
