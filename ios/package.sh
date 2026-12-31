#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
xcodebuild -project OneWave.xcodeproj -scheme OneWave -resolvePackageDependencies
xcodebuild -project OneWave.xcodeproj -scheme OneWave -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath Derived CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO ARCHS=arm64 build
destination="$(mktemp -d)"
mkdir "$destination/Payload"
ditto Derived/Build/Products/Release-iphoneos/OneWave.app "$destination/Payload/OneWave.app"
ditto -c -k --keepParent "$destination/Payload" 1-Wave-iOS.ipa
python3 verify.py 1-Wave-iOS.ipa
shasum -a 256 1-Wave-iOS.ipa > 1-Wave-iOS.ipa.sha256
