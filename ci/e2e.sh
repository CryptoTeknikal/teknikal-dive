#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out=/tmp/dive-e2e
mkdir -p "$out"

grant() {
  sudo sqlite3 "/Library/Application Support/com.apple.TCC/TCC.db" \
    "INSERT OR REPLACE INTO access (service, client, client_type, auth_value, auth_reason, auth_version, indirect_object_identifier, flags) VALUES ('$1', 'id.cryptoteknikal.dive', 0, 2, 3, 1, 'UNUSED', 0);"
}
grant kTCCServiceAccessibility
grant kTCCServiceScreenCapture
grant kTCCServicePostEvent
grant kTCCServiceListenEvent
sudo killall tccd || true

press() { osascript -e "tell application \"System Events\" to keystroke \"$1\" using command down"; sleep 1; }
mouse() { osascript -l JavaScript -e 'ObjC.import("AppKit"); const p = $.NSEvent.mouseLocation; `${Math.round(p.x)} ${Math.round(p.y)}`'; }
size() { defaults read id.cryptoteknikal.dive textSize; }

server='import http.server as h, socketserver as s; s.TCPServer(("127.0.0.1", 8123), h.SimpleHTTPRequestHandler).serve_forever()'
(cd ci && python3 -c "$server" >/dev/null 2>&1 &)

defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
mkdir -p "$HOME/.config/karabiner"
cp ci/karabiner.json "$HOME/.config/karabiner/karabiner.json"

swift test
defaults write id.cryptoteknikal.dive readsAloud -bool true
./build.sh
sleep 4
screencapture -x "$out/setup.png"
pkill -x TeknikalDive
sleep 1

curl -fsS -o /dev/null http://localhost:8123/page.html
defaults write id.cryptoteknikal.dive claude "$PWD/ci/fake_claude.py"
before="$(mouse)"
open "$HOME/Applications/Teknikal Dive.app" --args --say "bikin catatan, terus isi formnya"

for _ in $(seq 90); do
  [ -f "$out/form.txt" ] && break
  sleep 1
done
sleep 2
screencapture -x "$out/asking.png"
[ ! -f "$out/sent.txt" ]
[ "$(mouse)" = "$before" ]
osascript -e 'tell application "System Events" to key code 53' -e 'delay 0.2' -e 'tell application "System Events" to key code 53'
for _ in $(seq 10); do
  [ -f "$out/done.txt" ] && break
  sleep 1
done
screencapture -x "$out/stopped.png"
osascript -e 'tell application "System Events" to key code 2 using {control down, option down}'
sleep 1
screencapture -x "$out/hotkey.png"

swift ci/click_bar.swift
press =
[ "$(size)" = 15 ]
press +
press +
[ "$(size)" = 20 ]
screencapture -x "$out/bigger.png"
press -
[ "$(size)" = 17 ]

pkill -x TeknikalDive
mkdir "$out/asked"
mv "$out"/*.txt "$out"/*.jpg "$out/asked"
defaults write id.cryptoteknikal.dive asksFirst -bool false
open "$HOME/Applications/Teknikal Dive.app" --args --say "isi formnya terus kirim"
for _ in $(seq 60); do
  [ -f "$out/done.txt" ] && break
  sleep 1
done
screencapture -x "$out/unasked.png"
grep -q "TERKIRIM" "$out/sent.txt"
out="$out/asked"

grep -q "halo dari Teknikal Dive" "$out/textedit.txt"
grep -q "baris dua 日本" "$out/textedit.txt"
grep -q 'Budi' "$out/form.txt"
grep -q "The user stopped this" "$out/sent.txt"
grep -q "Caps Lock + J: leaves a mark" "$out/prompt.txt"
[ -f /tmp/dive-e2e/hotkey-ran ]
! grep -q "TERKIRIM" "$out"/*.txt
echo "End to end: passed"
