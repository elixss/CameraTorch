#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
DERIVED_DATA_PATH="${DERIVED_DATA_PATH:-build}"
IPA_PATH="${IPA_PATH:-$ROOT/CameraTorch.ipa}"
APP="$DERIVED_DATA_PATH/Build/Products/Release-iphoneos/CameraTorch.app"

python3 scripts/check-admission.py
xcodegen generate
xcodebuild -project CameraTorch.xcodeproj -scheme CameraTorch \
  -configuration Release -sdk iphoneos ARCHS=arm64e \
  -destination 'generic/platform=iOS' -derivedDataPath "$DERIVED_DATA_PATH" \
  -quiet CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf build
test -d "$APP"

# Xcode 27.0 links with an SDK 27.0 tag. The iPhone Duo needs a 27.1 tag
# for its full display; this changes only the load-command metadata.
binary="$APP/CameraTorch"
sdk="$(xcrun vtool -show-build "$binary" | awk '$1 == "sdk" && !f { print $2; f = 1 }')"
minos="$(xcrun vtool -show-build "$binary" | awk '$1 == "minos" && !f { print $2; f = 1 }')"
if [ "$(printf '%s\n27.1\n' "$sdk" | sort -V | head -1)" != "27.1" ]; then
  xcrun vtool -set-build-version ios "$minos" 27.1 -replace \
    -output "$binary" "$binary"
fi

codesign -f -s - --entitlements Sources/App/CameraTorch.entitlements "$APP"
codesign --verify --deep --strict "$APP"

stage="$(mktemp -d "${TMPDIR:-/tmp}/camera-torch.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
mkdir -p "$stage/Payload"
cp -R "$APP" "$stage/Payload/"
rm -f "$IPA_PATH"
(cd "$stage" && zip -qr "$IPA_PATH" Payload)
printf 'IPA: %s\n' "$IPA_PATH"
shasum -a 256 "$IPA_PATH"
