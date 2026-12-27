#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
disk="$(mktemp -d)"
hdiutil attach dist/Teknikal-Dive.dmg -mountpoint "$disk" -nobrowse -readonly
app="$disk/Teknikal Dive.app"
[ "$(readlink "$disk/Applications")" = /Applications ]
[ "$(defaults read "$app/Contents/Info" CFBundleShortVersionString)" = "$(cat VERSION)" ]
lipo "$app/Contents/MacOS/TeknikalDive" -verify_arch arm64 x86_64
codesign --verify --strict --verbose=2 "$app"
requirement="$(codesign -d -r- "$app" 2>/dev/null)"
echo "$requirement"
[ -z "${DIVE_IDENTITY:-}" ] || grep -q "certificate leaf\|certificate root" <<<"$requirement"

installed="$(mktemp -d)/Teknikal Dive.app"
ditto "$app" "$installed"
hdiutil detach "$disk"
"$installed/Contents/MacOS/TeknikalDive" &
sleep 5
kill $!
echo "Disk image: passed"
