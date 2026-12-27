#!/bin/sh
set -e
folder="$(mkdir -p "$1" && cd "$1" && pwd)"
shift
cd "$(dirname "$0")"

swift build -c release --product TeknikalDive "$@"
binary="$(swift build -c release --show-bin-path "$@")/TeknikalDive"
version="$(cat VERSION)"

app="$folder/Teknikal Dive.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/TeknikalDive"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleShortVersionString -string "$version" "$app/Contents/Info.plist"
plutil -replace CFBundleVersion -string "$version" "$app/Contents/Info.plist"

icons="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -z $size $size Resources/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double Resources/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"

identity="${DIVE_IDENTITY:-$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development|Developer ID Application/ { print $2; exit }')}"
codesign --force --sign "${identity:--}" "$app"
echo "Signed with: ${identity:-no certificate (macOS asks for the permissions again after each build)}"
