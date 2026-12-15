#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
mkdir -p build/cache
folder=$(mktemp -d "$PWD/build/.artifact.XXXXXX")
app="$folder/装个包.app"
helper="$folder/APK 双击安装.app"
compile(){
 local output="$1"
 shift
 for cpu in arm64 x86_64; do
   swiftc -O -target "$cpu-apple-macosx14.0" -module-cache-path build/cache "$@" -o "$folder/bin-$cpu"
 done
 lipo -create "$folder/bin-arm64" "$folder/bin-x86_64" -output "$output"
}
bundle(){
 mkdir -p "$1/Contents/MacOS" "$1/Contents/Resources"
 cat > "$1/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>APKQuick</string>
<key>CFBundleIdentifier</key><string>local.shareit.APKQuick$2</string>
<key>CFBundleName</key><string>$(basename "$1" .app)</string>
<key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
<key>CFBundleVersion</key><string>5</string>
<key>CFBundleShortVersionString</key><string>1.4</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSDownloadsFolderUsageDescription</key><string>列出最近下载的 APK，方便选择安装。</string>
$3
</dict></plist>
PLIST
 plutil -lint "$1/Contents/Info.plist"
}
bundle "$helper" .Open '<key>CFBundleDocumentTypes</key><array><dict>
<key>CFBundleTypeName</key><string>Android APK</string>
<key>CFBundleTypeRole</key><string>Viewer</string>
<key>LSHandlerRank</key><string>Alternate</string>
<key>LSItemContentTypes</key><array><string>com.android.package-archive</string></array>
</dict></array>
<key>UTImportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>com.android.package-archive</string>
<key>UTTypeConformsTo</key><array><string>public.data</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>apk</string></array></dict>
</dict></array>'
bundle "$app" "" '<key>CFBundleIconFile</key><string>Quick.icns</string>'
mkdir "$folder/Quick.iconset"
swift -module-cache-path build/cache Icon.swift "$folder/Quick.iconset" "$app/Contents/Resources/Quick.icns" 2
compile "$helper/Contents/MacOS/APKQuick" Opener.swift
codesign -s - -f "$helper"
ditto -c -k --keepParent "$helper" "$app/Contents/Resources/Opener.zip"
mv "$helper" "$folder/opener-build"
compile "$app/Contents/MacOS/APKQuick" Core.swift Model.swift main.swift
if [ "${1:-}" = "--standalone" ]; then
 bash bundle-tools.sh "$app"
fi
codesign -s - -f "$app"
codesign --verify --strict "$app"
echo "$app"
