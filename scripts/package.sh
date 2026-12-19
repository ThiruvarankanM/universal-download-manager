#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
stage="$(mktemp -d "$PWD/.build/volume.XXXXXX")"
ditto "dist/Universal Download Manager.app" "$stage/Universal Download Manager.app"
ln -s /Applications "$stage/Applications"
cp QUICKSTART.md "$stage/Read me.txt"
python3 scripts/browser.py
ditto dist/Browser "$stage/Browser"
hdiutil create -quiet -ov -format UDZO -volname "Universal Download Manager" -srcfolder "$stage" dist/UDM-macOS-arm64.dmg
hdiutil verify dist/UDM-macOS-arm64.dmg
cd dist
shasum -a 256 UDM-macOS-arm64.dmg > UDM-macOS-arm64.dmg.sha256
