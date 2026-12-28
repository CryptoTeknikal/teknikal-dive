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
drag() { "$tools/drag_bar" $1 "$2" "$3" | tee -a "$out/drags.log"; }
tools="$(mktemp -d)"
swiftc ci/drag_bar.swift -o "$tools/drag_bar" &
dragger=$!
place() { defaults read id.cryptoteknikal.dive barPlace | tr -d ' \n'; }

server='import http.server as h, socketserver as s; s.TCPServer(("127.0.0.1", 8123), h.SimpleHTTPRequestHandler).serve_forever()'
(cd ci && python3 -c "$server" >/dev/null 2>&1 &)

defaults write -g NSAutomaticSpellingCorrectionEnabled -bool false
mkdir -p "$HOME/.config/karabiner"
cp ci/karabiner.json "$HOME/.config/karabiner/karabiner.json"

(python3 ci/brain.py >/dev/null 2>&1 &)
defaults write id.cryptoteknikal.dive brain "http://localhost:8124"

ci/drivers.sh
swiftc ci/room.swift -o "$tools/room"
DIVE_ROOM="$tools/room" swift test
defaults write id.cryptoteknikal.dive readsAloud -bool true
./build.sh
sleep 4
screencapture -x "$out/setup.png"
pkill -x TeknikalDive
sleep 1

signed="$(codesign -dvvv "$HOME/Applications/Teknikal Dive.app" 2>&1 | sed -n 's/^CDHash=//p')"
security create-keychain -p ci dive-ci.keychain
security default-keychain -s dive-ci.keychain
security unlock-keychain -p ci dive-ci.keychain
security add-generic-password -A -s id.cryptoteknikal.dive -a "brain http://localhost:8124" -w ci-token dive-ci.keychain
security set-generic-password-partition-list -S "apple-tool:,apple:,cdhash:$signed" -s id.cryptoteknikal.dive -k ci dive-ci.keychain >/dev/null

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

wait "$dragger"
drag "230 29" 0 0
press =
[ "$(size)" = 15 ]
press +
press +
[ "$(size)" = 20 ]
screencapture -x "$out/bigger.png"
press -
[ "$(size)" = 17 ]

for spot in "5 29" "35 35" "300 35" "-29 35" "20 85"; do
  [ "$(drag "$spot" -60 90)" = "-60 90" ]
done
press +
[ "$(size)" = 20 ]
press -
screencapture -x "$out/dragged.png"
osascript -e 'tell application "System Events" to keystroke "halo"'
[ "$(drag "110 35" -34 0)" = "0 0" ]
screencapture -x "$out/selected.png"
osascript -e 'tell application "System Events" to key code 51 using command down'
drag "5 29" -900 -900
screencapture -x "$out/corner.png"
drag "5 29" 300 2000
screencapture -x "$out/top.png"
kept="$(place)"
[ -n "$kept" ]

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
[ "$(place)" = "$kept" ]
[ "$(drag "5 29" 0 0)" = "0 0" ]
setting() { defaults read id.cryptoteknikal.dive "$1"; }
[ "$(setting asksFirst) $(setting readsAloud)" = "0 1" ]
drag "-117 35" 0 0
[ "$(setting asksFirst)" = 1 ]
drag "-117 35" 0 0
[ "$(setting asksFirst)" = 0 ]
drag "-73 35" 0 0
[ "$(setting readsAloud)" = 0 ]
screencapture -x "$out/switches-off.png"
drag "-73 35" 0 0
[ "$(setting readsAloud)" = 0 ]
screencapture -x "$out/no-voice-key.png"
[ "$(drag "-29 35" 0 0)" = "gone" ]
grep -q "TERKIRIM" "$out/sent.txt"

pkill -x TeknikalDive
mkdir "$out/unasked"
mv "$out"/*.txt "$out"/*.jpg "$out/unasked"
defaults write id.cryptoteknikal.dive takesAsks -bool true
open "$HOME/Applications/Teknikal Dive.app"
echo '{"id": "a1", "do": "ask", "from": "F - Assistant", "said": "isi formnya terus kirim"}' >"$out/ask.json"
for _ in $(seq 75); do
  grep -q '"state": "done"' "$out/reports.jsonl" 2>/dev/null && break
  sleep 1
done
screencapture -x "$out/assistant.png"
grep -q '"question": 1, "state": "asking"' "$out/reports.jsonl"
grep -q '"state": "done", "text": "Sudah, isinya masuk di TextEdit."' "$out/reports.jsonl"
grep -q "from F - Assistant" "$out/said.txt"
grep -q "TERKIRIM" "$out/sent.txt"

pkill -x TeknikalDive
mkdir "$out/assistant"
mv "$out"/*.txt "$out"/*.jpg "$out/assistant"
kept="$HOME/Library/Application Support/Teknikal Dive/watches.json"
open "$HOME/Applications/Teknikal Dive.app" --args --say "kalau resepnya jadi, isi formnya terus kirim"
for _ in $(seq 30); do
  [ -f "$out/done.txt" ] && break
  sleep 1
done
sleep 1
screencapture -x "$out/watching.png"
grep -q 'Watching "Resep edit klip podcast" (F - Assistant), working now' "$out/watch.txt"
[ "$(stat -f %Lp "$kept")" = 600 ]
[ ! -f "$out/sent.txt" ]
pkill -x TeknikalDive
sleep 1
rm "$out/done.txt"
open "$HOME/Applications/Teknikal Dive.app"
sleep 6
[ ! -f "$out/done.txt" ]
echo "Hook di detik 0, terus klip penuh" >"$out/topic.txt"
for _ in $(seq 75); do
  [ -f "$out/done.txt" ] && break
  sleep 1
done
screencapture -x "$out/watched.png"
grep -q "Hook di detik 0, terus klip penuh" "$out/said.txt"
grep -q "kalau resepnya jadi, isi formnya terus kirim" "$out/said.txt"
grep -q "TERKIRIM" "$out/sent.txt"
[ ! -f "$kept" ]
grep -q 'Once \\"Resep edit klip podcast\\" is done: isi formnya terus kirim' "$out/turns.jsonl"
out="$out/asked"

grep -q "halo dari Teknikal Dive" "$out/textedit.txt"
grep -q "baris dua 日本" "$out/textedit.txt"
grep -q 'Budi' "$out/form.txt"
grep -q "The user stopped this" "$out/sent.txt"
grep -q "Caps Lock + J: leaves a mark" "$out/prompt.txt"
[ -f /tmp/dive-e2e/hotkey-ran ]
grep -q "Budi, likes tea" "$out/prompt.txt"
grep -q "Budi likes jasmine, asked about teh" "$out/recall.txt"
grep -q '"outcome": "stopped", "said": "bikin catatan, terus isi formnya"' /tmp/dive-e2e/turns.jsonl
grep -q '"outcome": "done", "said": "isi formnya terus kirim"' /tmp/dive-e2e/turns.jsonl
! grep -q "from F - Assistant" /tmp/dive-e2e/turns.jsonl
! grep -q "TERKIRIM" "$out"/*.txt
echo "End to end: passed"
