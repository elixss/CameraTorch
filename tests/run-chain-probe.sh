#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-only
# Builds the SpringBoard flashlight chain with local calls and checks it.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
sdk="$(xcrun --sdk macosx --show-sdk-path)"
out="$(mktemp -d "${TMPDIR:-/tmp}/chain.XXXXXX")/probe"
xcrun clang -fobjc-arc -target arm64-apple-ios18.0-macabi -isysroot "$sdk" \
  -iframework "$sdk/System/iOSSupport/System/Library/Frameworks" \
  -Wno-unused-function -DFLASHLIGHT_CHAIN_MAIN tests/FlashlightChainProbe.m \
  -framework Foundation -Wl,-needed_framework,UIKit -o "$out"
"$out"
