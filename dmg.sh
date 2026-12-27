#!/bin/sh
set -e
cd "$(dirname "$0")"

disk="$(mktemp -d)"
./bundle.sh "$disk" --arch arm64 --arch x86_64
ln -s /Applications "$disk/Applications"
mkdir -p dist
for _ in 1 2 3; do
  hdiutil create -volname "Teknikal Dive" -srcfolder "$disk" -format UDZO -ov dist/Teknikal-Dive.dmg && break
  sleep 5
done
[ -f dist/Teknikal-Dive.dmg ]
