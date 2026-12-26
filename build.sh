#!/bin/sh
set -e
cd "$(dirname "$0")"

swift build -c release --product TeknikalDive
binary="$(swift build -c release --show-bin-path)/TeknikalDive"

app="${1:-$HOME/Applications}/Teknikal Dive.app"
pkill -x TeknikalDive 2>/dev/null && sleep 1 || true
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/TeknikalDive"
cp Resources/Info.plist "$app/Contents/Info.plist"

icons="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -z $size $size Resources/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double Resources/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"

identity="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ { print $2; exit }')"
codesign --force --sign "${identity:--}" "$app"
echo "Signed with: ${identity:-no certificate (macOS asks for the permissions again after each build)}"

open "$app"
echo "Teknikal Dive is in the menu bar."
