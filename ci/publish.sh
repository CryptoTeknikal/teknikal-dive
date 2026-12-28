#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(cat VERSION)"
files=(dist/Teknikal-Dive.dmg dist/Teknikal-Dive-Setup.exe)
if held="$(gh release view "v$version" --json assets -q '.assets[].name')"; then
  for file in "${files[@]}"; do
    grep -qx "$(basename "$file")" <<<"$held" || gh release upload "v$version" "$file"
  done
else
  gh release create "v$version" "${files[@]}" --target "$GITHUB_SHA" \
    --title "Teknikal Dive $version" --notes-file .github/release-notes.md --generate-notes
fi
