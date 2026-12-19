#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.cargo/bin:$PATH"
export MACOSX_DEPLOYMENT_TARGET=14.0
app="dist/Universal Download Manager.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/UDM.iconset
cargo build --release --locked
cp target/release/udm "$app/Contents/MacOS/udm"
cp apps/macos/Info.plist "$app/Contents/Info.plist"
swift scripts/icon.swift
iconutil -c icns .build/UDM.iconset -o "$app/Contents/Resources/UDM.icns"
swiftc -O -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 apps/macos/*.swift -o "$app/Contents/MacOS/UniversalDownloadManager"
swiftc -parse-as-library -O -target arm64-apple-macos14.0 apps/macos/BrowserRequest.swift browser/Host.swift -o "$app/Contents/MacOS/udm-browser"
codesign --force --sign - "$app/Contents/MacOS/udm-browser"
codesign --force --sign - "$app/Contents/MacOS/udm"
bash scripts/safari.sh
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
