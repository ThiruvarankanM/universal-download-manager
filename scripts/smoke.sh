#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ditto "dist/Universal Download Manager.app" .build/Smoke.app
plutil -replace CFBundleIdentifier -string io.github.thiruvarankanm.udm.smoke .build/Smoke.app/Contents/Info.plist
swiftc -D SMOKE -parse-as-library -swift-version 5 -target arm64-apple-macos14.0 apps/macos/*.swift tests/Smoke.swift -o .build/Smoke.app/Contents/MacOS/UniversalDownloadManager
codesign --force --sign - .build/Smoke.app
python3 tests/smoke.py
