#!/usr/bin/env bash
# Builds PedalMacOSTTS with xcodebuild (needed so MLX's Metal shaders are compiled) and assembles build/PedalMacOSTTS.app.
# Usage: scripts/build-app.sh [Release|Debug]
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-Release}"
derived=".build/xcode"
app="build/PedalMacOSTTS.app"

xcodebuild -scheme PedalMacOSTTS -configuration "$configuration" -destination 'platform=macOS,arch=arm64' \
    -derivedDataPath "$derived" -skipMacroValidation -skipPackagePluginValidation build -quiet

products="$derived/Build/Products/$configuration"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp "$products/PedalMacOSTTS" "$app/Contents/MacOS/PedalMacOSTTS"
# SwiftPM resource bundles (MLX Metal library, model resources) go next to the binary's resources.
for bundle in "$products"/*.bundle; do
    cp -R "$bundle" "$app/Contents/Resources/"
done
codesign --force --deep --sign - "$app" >/dev/null
echo "$app"
