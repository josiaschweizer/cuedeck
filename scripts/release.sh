#!/bin/zsh
# Builds Cuedeck, signs it, writes a Sparkle appcast and publishes both as a GitHub release.
# Usage: scripts/release.sh 1.1 [--dry-run]
set -euo pipefail

VERSION="${1:-}"
DRY_RUN=false
[[ "${2:-}" == "--dry-run" || "${1:-}" == "--dry-run" ]] && DRY_RUN=true
[[ "$VERSION" == "--dry-run" ]] && VERSION="0.0.0-dry"
if [[ -z "$VERSION" ]]; then
  echo "Usage: scripts/release.sh <version> [--dry-run]" >&2
  exit 1
fi

RELEASES_REPO="josiaschweizer/cuedeck"
SPARKLE_VERSION="2.11.1"
NOTARY_PROFILE="cuedeck-notary"
TEAM_ID="839PD39AWY"
# Monotonic without depending on git; Sparkle compares CFBundleVersion.
BUILD_NUMBER="$(date -u +%Y%m%d%H%M)"

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/release/$VERSION"
TOOLS="$ROOT/build/sparkle-tools/$SPARKLE_VERSION"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

run() {
  echo "+ $*"
  if ! $DRY_RUN; then "$@"; fi
}

# Developer ID and notarization are used automatically once both exist on this Mac.
USE_DEVELOPER_ID=false
if security find-identity -v -p codesigning | grep -q "Developer ID Application" \
  && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
  USE_DEVELOPER_ID=true
fi
echo "Version $VERSION (build $BUILD_NUMBER), Developer ID + notarization: $USE_DEVELOPER_ID, dry run: $DRY_RUN"

if [[ ! -x "$TOOLS/bin/generate_appcast" ]]; then
  run mkdir -p "$TOOLS"
  run curl -fsSL -o "$TOOLS/sparkle.tar.xz" \
    "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
  run tar -xf "$TOOLS/sparkle.tar.xz" -C "$TOOLS"
fi

run rm -rf "$OUT"
run mkdir -p "$OUT"
run xcodebuild -project "$ROOT/cuedeck.xcodeproj" -scheme cuedeck -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$OUT/cuedeck.xcarchive" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD_NUMBER" archive

APP="$OUT/export/cuedeck.app"
if $USE_DEVELOPER_ID; then
  cat > "$OUT/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
</dict></plist>
PLIST
  run xcodebuild -exportArchive -archivePath "$OUT/cuedeck.xcarchive" -exportPath "$OUT/export" \
    -exportOptionsPlist "$OUT/ExportOptions.plist"
  run ditto -c -k --keepParent "$APP" "$OUT/notarize.zip"
  run xcrun notarytool submit "$OUT/notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
  run xcrun stapler staple "$APP"
else
  # Without Developer ID the app keeps its development signature. First launch on another Mac needs
  # System Settings > Privacy & Security > "Open Anyway"; Sparkle updates work afterwards.
  run mkdir -p "$OUT/export"
  run ditto "$OUT/cuedeck.xcarchive/Products/Applications/cuedeck.app" "$APP"
fi

ZIP="$OUT/Cuedeck-$VERSION.zip"
run mkdir -p "$OUT/appcast"
run ditto -c -k --keepParent "$APP" "$ZIP"
run cp "$ZIP" "$OUT/appcast/"
# Signs the archive with the private EdDSA key, pasted at the prompt (or from SPARKLE_PRIVATE_KEY) and passed on
# stdin, so it never lands in a file, the shell history or this script's output.
echo "+ generate_appcast --ed-key-file - --download-url-prefix https://github.com/$RELEASES_REPO/releases/download/v$VERSION/"
if ! $DRY_RUN; then
  SPARKLE_KEY="${SPARKLE_PRIVATE_KEY:-}"
  if [[ -z "$SPARKLE_KEY" ]]; then
    read -rs "SPARKLE_KEY?Sparkle private key (input hidden): "
    echo
  fi
  if [[ -z "$SPARKLE_KEY" ]]; then
    echo "No key entered, aborting." >&2
    exit 1
  fi
  print -r -- "$SPARKLE_KEY" | "$TOOLS/bin/generate_appcast" --ed-key-file - \
    --download-url-prefix "https://github.com/$RELEASES_REPO/releases/download/v$VERSION/" "$OUT/appcast"
  unset SPARKLE_KEY
fi

# Disk image for first installs: the app next to an Applications link, to drag across. Sparkle keeps using the zip.
DMG="$OUT/Cuedeck-$VERSION.dmg"
DMG_STAGE="$OUT/dmg"
run mkdir -p "$DMG_STAGE"
run ditto "$APP" "$DMG_STAGE/Cuedeck.app"
run ln -s /Applications "$DMG_STAGE/Applications"
run hdiutil create -volname Cuedeck -srcfolder "$DMG_STAGE" -fs HFS+ -format UDZO -ov "$DMG"
if $USE_DEVELOPER_ID; then
  run codesign --sign "Developer ID Application" --timestamp "$DMG"
  run xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  run xcrun stapler staple "$DMG"
fi

run gh release create "v$VERSION" --repo "$RELEASES_REPO" --title "Cuedeck $VERSION" \
  --notes "Cuedeck $VERSION" "$OUT/appcast/Cuedeck-$VERSION.zip" "$OUT/appcast/appcast.xml" "$DMG"
echo "Done: v$VERSION"
