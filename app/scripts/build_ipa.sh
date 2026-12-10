#!/usr/bin/env bash
# Builds an unsigned LearnHarness IPA. SideStore signs it on the phone.
# Usage: scripts/build_ipa.sh <version> <build-number>
# Needs macOS with Xcode and XcodeGen. Writes build/LearnHarness-<version>.ipa.
set -euo pipefail

VERSION=$1
BUILD=$2
cd "$(dirname "$0")/.."

xcodegen generate
mkdir -p build
xcodebuild \
  -project LearnHarness.xcodeproj \
  -scheme LearnHarness \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath build/derived \
  MARKETING_VERSION="$VERSION" \
  CURRENT_PROJECT_VERSION="$BUILD" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  build 2>&1 | tee build/xcodebuild.log
test "${PIPESTATUS[0]}" -eq 0

# A WebKit delegate method whose signature drifts from the SDK only gives a
# "nearly matches" warning, and iOS then never calls it. Fail instead.
if grep -n "nearly matches" build/xcodebuild.log; then
  echo "A delegate method doesn't match the SDK. See the lines above." >&2
  exit 1
fi

APP=build/derived/Build/Products/Release-iphoneos/LearnHarness.app
rm -rf build/Payload "build/LearnHarness-$VERSION.ipa"
mkdir -p build/Payload
cp -R "$APP" build/Payload/
(cd build && zip -qry "LearnHarness-$VERSION.ipa" Payload)
echo "Built build/LearnHarness-$VERSION.ipa ($(du -h "build/LearnHarness-$VERSION.ipa" | cut -f1))"
