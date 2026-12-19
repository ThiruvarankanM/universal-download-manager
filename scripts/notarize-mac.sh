#!/bin/bash
# For release maintainers with an Apple Developer ID Application certificate.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${UDM_IDENTITY:?Set UDM_IDENTITY to the Developer ID Application identity}"
: "${UDM_NOTARY_PROFILE:?Set UDM_NOTARY_PROFILE to a notarytool keychain profile}"
[[ "$UDM_IDENTITY" == "Developer ID Application: "* ]] || exit 2
security find-identity -v -p codesigning | grep -Fq "\"$UDM_IDENTITY\"" || {
  echo "No matching Developer ID Application identity" >&2
  exit 2
}
xcrun --find notarytool >/dev/null
xcrun --find stapler >/dev/null
bash scripts/build-mac.sh
app="dist/Universal Download Manager.app"
image=dist/UDM-macOS-arm64.dmg
sign() {
  codesign --force --sign "$UDM_IDENTITY" --timestamp --options runtime "$@"
}
sign "$app/Contents/MacOS/udm"
sign "$app/Contents/MacOS/udm-browser"
sign --entitlements browser/Safari/Extension.entitlements "$app/Contents/PlugIns/UDMSafari.appex"
sign "$app"
codesign --verify --deep --strict "$app"
bash scripts/package.sh
sign "$image"
xcrun notarytool submit "$image" --keychain-profile "$UDM_NOTARY_PROFILE" --wait --output-format json >.build/notarization.json
python3 -c 'import json;assert json.load(open(".build/notarization.json"))["status"]=="Accepted"'
xcrun stapler staple "$image"
xcrun stapler validate "$image"
spctl --assess --type open --context context:primary-signature --verbose "$image"
hdiutil verify "$image"
(cd dist && shasum -a 256 UDM-macOS-arm64.dmg > UDM-macOS-arm64.dmg.sha256)
echo "Generate fresh update metadata and checksums for the stapled image."
