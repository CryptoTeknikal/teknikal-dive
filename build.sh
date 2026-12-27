#!/bin/sh
set -e
cd "$(dirname "$0")"
folder="${1:-$HOME/Applications}"

swift build -c release --product TeknikalDive
pkill -x TeknikalDive 2>/dev/null && sleep 1 || true
./bundle.sh "$folder"
open "$folder/Teknikal Dive.app"
echo "Teknikal Dive is in the menu bar."
