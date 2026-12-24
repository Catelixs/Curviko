#!/bin/zsh
# Builds a standalone build.noindex/Curviko.app with swift build (no Xcode required).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Apple Silicon and Intel in one app when the tools allow it; otherwise only for this Mac.
if swift build -c release --arch arm64 --arch x86_64; then
  BINARY="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Curviko"
else
  echo "Universal build unavailable; building for this Mac's architecture only." >&2
  swift build -c release
  BINARY="$(swift build -c release --show-bin-path)/Curviko"
fi
echo "Architectures: $(lipo -archs "$BINARY" 2>/dev/null || echo unknown)"
[ -f Resources/AppIcon.icns ] || Scripts/make-icon.sh

# Assemble outside Documents: macOS adds file attributes there that break signing.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Curviko.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/Curviko"
strip -S -x "$APP/Contents/MacOS/Curviko"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
# The name in the Services menu follows the language of macOS.
mkdir -p "$APP/Contents/Resources/nl.lproj" "$APP/Contents/Resources/en.lproj"
echo '"Curviko: Read Aloud" = "Curviko: lees voor";' > "$APP/Contents/Resources/nl.lproj/ServicesMenu.strings"
echo '"Curviko: Read Aloud" = "Curviko: Read Aloud";' > "$APP/Contents/Resources/en.lproj/ServicesMenu.strings"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Curviko</string>
  <key>CFBundleDisplayName</key><string>Curviko</string>
  <key>CFBundleIdentifier</key><string>io.github.catelixs.curviko</string>
  <key>CFBundleExecutable</key><string>Curviko</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>1.6.0</string>
  <key>CFBundleVersion</key><string>23</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSServices</key>
  <array><dict>
    <key>NSMenuItem</key><dict><key>default</key><string>Curviko: Read Aloud</string></dict>
    <key>NSMessage</key><string>readAloud</string>
    <key>NSPortName</key><string>Curviko</string>
    <key>NSSendTypes</key><array><string>NSStringPboardType</string></array>
    <key>NSRequiredContext</key><dict/>
  </dict></array>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict><key>CFBundleTypeName</key><string>Curviko Theme</string><key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Owner</string><key>LSItemContentTypes</key><array><string>io.github.catelixs.curviko.theme</string></array></dict>
    <dict><key>CFBundleTypeName</key><string>Curviko Buddy</string><key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Owner</string><key>LSItemContentTypes</key><array><string>io.github.catelixs.curviko.buddy</string></array></dict>
  </array>
  <key>UTExportedTypeDeclarations</key>
  <array>
    <dict><key>UTTypeIdentifier</key><string>io.github.catelixs.curviko.theme</string><key>UTTypeDescription</key><string>Curviko Theme</string>
      <key>UTTypeConformsTo</key><array><string>public.data</string></array>
      <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>curvikotheme</string></array></dict></dict>
    <dict><key>UTTypeIdentifier</key><string>io.github.catelixs.curviko.buddy</string><key>UTTypeDescription</key><string>Curviko Buddy</string>
      <key>UTTypeConformsTo</key><array><string>public.data</string></array>
      <key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>curvikobuddy</string></array></dict></dict>
  </array>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
xattr -cr "$APP"
# With an Apple Developer account: SIGN_IDENTITY="Developer ID Application: …"
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  # The one certificate of the family ("Catelixs Self-Signed", only in the keychain of the owner's Mac): macOS then sees
  # every new version as the same app, so it asks for permission once and remembers Open at login.
  # Without it (another Mac, or GitHub) the app is signed ad hoc and everything still works.
  OWN="$(security find-identity -p codesigning 2>/dev/null | awk '/"Catelixs Self-Signed"/ { print $2; exit }' || true)"
  codesign --force --options runtime --sign "${OWN:--}" "$APP"
fi
codesign --verify --strict "$APP"
# ".noindex" keeps this build out of Spotlight, so searching finds only the app in Applications.
OUT="$ROOT/build.noindex"; mkdir -p "$OUT"
rm -rf "$OUT/Curviko.app"
ditto "$APP" "$OUT/Curviko.app"
echo "Built $OUT/Curviko.app"
