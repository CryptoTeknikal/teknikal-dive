#!/bin/bash
set -euo pipefail
source="$(mktemp -d)/blackhole"
git clone -q --depth 1 --branch v0.7.3 https://github.com/ExistentialAudio/BlackHole "$source"
driver() {
  local name=$1 channels=$2 input=$3 output=$4 bundle="/tmp/$1.driver" id
  id="$(uuidgen)"
  rm -rf "$bundle"
  mkdir -p "$bundle/Contents/MacOS"
  clang -O2 -w -bundle "$source/BlackHole/BlackHole.c" -o "$bundle/Contents/MacOS/$name" \
    -framework CoreAudio -framework CoreFoundation -framework Accelerate \
    -DkDriver_Name="\"$name\"" -DkPlugIn_BundleID="\"id.cryptoteknikal.$name\"" -DkHas_Driver_Name_Format=false \
    -DkDevice_Name="\"$name\"" -DkDevice2_Name="\"$name Mirror\"" -DkDevice2_IsHidden=false -DkNumber_Of_Channels="$channels" \
    -DkDevice_HasInput="$input" -DkDevice_HasOutput="$output" -DkDevice2_HasInput="$output" -DkDevice2_HasOutput="$input" \
    -DkSampleRates=44100,48000
  sed -e "s/e395c745-4eea-4d94-bb92-46224221047c/$id/g" -e "s/\${EXECUTABLE_NAME}/$name/g" \
    -e "s/\$(PRODUCT_BUNDLE_IDENTIFIER)/id.cryptoteknikal.$name/g" -e "s/\${PRODUCT_NAME}/$name/g" \
    -e "s/\$([A-Z_]*)/1/g" "$source/BlackHole/BlackHole.plist" > "$bundle/Contents/Info.plist"
  codesign --force --sign - "$bundle"
  sudo rm -rf "/Library/Audio/Plug-Ins/HAL/$name.driver"
  sudo cp -R "$bundle" /Library/Audio/Plug-Ins/HAL/
}
driver DiveSpeaker 2 false true
driver DiveMic 1 true false
sudo chown -R root:wheel /Library/Audio/Plug-Ins/HAL
sudo killall coreaudiod
sleep 3
