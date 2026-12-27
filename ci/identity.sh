#!/bin/bash
set -euo pipefail
[ -n "${DIVE_SIGNING_P12:-}" ] || exit 0
work="$(mktemp -d)"
keychain="$work/signing.keychain-db"
printf %s "$DIVE_SIGNING_P12" | base64 -d >"$work/signing.p12"
security create-keychain -p ci "$keychain"
security unlock-keychain -p ci "$keychain"
security set-keychain-settings "$keychain"
security import "$work/signing.p12" -k "$keychain" -P "$DIVE_SIGNING_PASSWORD" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k ci "$keychain" >/dev/null
rm "$work/signing.p12"
security list-keychains -d user -s "$keychain" $(security list-keychains -d user | tr -d '"')
security find-certificate -p "$keychain" >"$work/signing.pem"
sudo security add-trusted-cert -d -r trustRoot -p codeSign -k /Library/Keychains/System.keychain "$work/signing.pem"
echo "DIVE_IDENTITY=Teknikal Dive" >>"$GITHUB_ENV"
