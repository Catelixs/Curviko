#!/bin/zsh
# Makes dist.noindex/Curviko.dmg: open it and drag Curviko to Applications.
#
# Optional, with an Apple Developer account, so the app opens without a warning:
#   SIGN_IDENTITY="Developer ID Application: …" NOTARY_PROFILE="…" ./Scripts/make-dmg.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
"$ROOT/Scripts/build-app.sh"

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
ditto "$ROOT/build.noindex/Curviko.app" "$STAGE/Curviko.app"
xattr -cr "$STAGE/Curviko.app"
codesign --verify --deep --strict "$STAGE/Curviko.app"
ln -s /Applications "$STAGE/Applications"

# The name has no version number, so one download link always gives the newest.
DMG="$ROOT/dist.noindex/Curviko.dmg"
mkdir -p "$ROOT/dist.noindex"
rm -f "$DMG"
hdiutil create -volname "Curviko" -srcfolder "$STAGE" -fs HFS+ -format UDZO -quiet "$DMG"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --timestamp --sign "$SIGN_IDENTITY" "$DMG"
  if [ -n "${NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
    xcrun stapler staple "$DMG"
  fi
fi
(cd "$ROOT/dist.noindex" && shasum -a 256 Curviko.dmg > Curviko.dmg.sha256)
echo "Created $DMG"
