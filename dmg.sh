#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app="${1:-}"
if [ -z "$app" ]; then
  app=$(bash build.sh --standalone | tail -1)
fi
dir=$(mktemp -d "$PWD/build/.image.XXXXXX")
stage="$dir/root"
mkdir -p "$stage" dist
ditto "$app" "$stage/装个包.app"
ln -s /Applications "$stage/Applications"
cp 使用说明.txt "$stage/"
codesign --verify --deep --strict "$stage/装个包.app"
env -i PATH=/usr/bin:/bin HOME=/var/empty "$stage/装个包.app/Contents/MacOS/APKQuick" --check-tools
file=装个包-1.4-universal.dmg
hdiutil create -volname "装个包 1.4" -srcfolder "$stage" -fs HFS+ -format UDZO "$dir/$file"
hdiutil verify "$dir/$file"
cp "$dir/$file" dist/
cd dist
shasum -a 256 "$file" > "$file.sha256"
