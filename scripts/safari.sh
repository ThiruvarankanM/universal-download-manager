#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
extension="dist/Universal Download Manager.app/Contents/PlugIns/UDMSafari.appex"
contents="$extension/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp browser/Safari/Info.plist "$contents/"
cp browser/chromium/* "$contents/Resources/"
python3 - "$contents/Resources/manifest.json" <<'PY'
import json, sys, pathlib
file=pathlib.Path(sys.argv[1])
data=json.loads(file.read_text())
del data["key"]
data["background"]={"scripts":["worker.js"],"persistent":False}
file.write_text(json.dumps(data,indent=2))
PY
swiftc -parse-as-library -application-extension -O -target arm64-apple-macos14.0 browser/Safari/Handler.swift apps/macos/BrowserRequest.swift -Xlinker -e -Xlinker _NSExtensionMain -o "$contents/MacOS/UDMSafari"
codesign --force --sign - --entitlements browser/Safari/Extension.entitlements "$extension"
codesign --verify --strict "$extension"
