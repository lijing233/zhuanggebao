#!/bin/bash
set -euo pipefail
app="$1"
bin="$app/Contents/MacOS"
resources="$app/Contents/Resources"
legal="$resources/Licenses"
sdk="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
tools="$sdk/build-tools/36.0.0"
mkdir -p "$legal" build/vendor
(
 cd build/vendor
 for cpu in aarch64 x86_64; do
   [ -f "$cpu.tar.gz" ] || curl -fsSL "https://github.com/Genymobile/scrcpy/releases/download/v5.1/scrcpy-macos-$cpu-v5.1.tar.gz" -o "$cpu.tar.gz"
 done
 shasum -a 256 -c <<'SUMS'
7b7a3323ab4936bcfee60b4312c58406a8367339f528f5d3a0b871798a8eaa26  aarch64.tar.gz
54a6b3184c72d6fb1a0dda7cb1f38cc6c83ea76f1d8d5ff221fe1a6870a2af93  x86_64.tar.gz
SUMS
 for cpu in aarch64 x86_64; do tar xzf "$cpu.tar.gz"; done
 [ -s SDL.txt ] || curl -fsSL https://raw.githubusercontent.com/libsdl-org/SDL/release-3.4.22/LICENSE.txt -o SDL.txt
)
arm=build/vendor/scrcpy-macos-aarch64-v5.1
intel=build/vendor/scrcpy-macos-x86_64-v5.1
cmp "$arm/scrcpy-server" "$intel/scrcpy-server"
lipo -create "$arm/scrcpy" "$intel/scrcpy" -output "$bin/scrcpy"
cp "$arm"/{scrcpy-server,scrcpy.png,disconnected.png} "$resources/"
cp "$sdk/platform-tools/adb" "$tools/aapt" "$tools/lib64/libc++.dylib" "$bin/"
cp "$arm/LICENSE" "$legal/scrcpy.txt"
cp "$tools/NOTICE.txt" "$legal/Android-Build-Tools.txt"
cp "$sdk/platform-tools/NOTICE.txt" "$legal/Android-Platform-Tools.txt"
cp build/vendor/SDL.txt "$legal/"
cp /opt/homebrew/opt/ffmpeg/COPYING.LGPLv2.1 "$legal/FFmpeg-LGPL.txt"
cp /opt/homebrew/opt/libusb/COPYING "$legal/libusb.txt"
cat > "$legal/Components.txt" <<'END'
scrcpy 5.1 (Genymobile) — https://github.com/Genymobile/scrcpy/releases/tag/v5.1
The official macOS executables were joined with lipo and locally signed.
Build scripts and upstream source references https://github.com/Genymobile/scrcpy/tree/v5.1/release
SDL 3.4.22 https://github.com/libsdl-org/SDL/tree/release-3.4.22
FFmpeg (libavcodec 63.24.100, libavformat 63.16.100, libavutil 61.19.100) https://ffmpeg.org/download.html
libusb 1.0.30 https://github.com/libusb/libusb/tree/v1.0.30
Android Platform Tools (adb) and Android Build Tools (aapt and libc++) https://source.android.com/
See the attached notices. Binary tools are locally signed for macOS.
END
for name in adb aapt libc++.dylib scrcpy; do
 lipo "$bin/$name" -verify_arch arm64 x86_64
 codesign -f -s - "$bin/$name"
done
