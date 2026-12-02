#!/usr/bin/env bash
# Builds the app, installs it to ~/Applications (replacing a running copy) and opens it.
set -euo pipefail
cd "$(dirname "$0")/.."

scripts/build-app.sh Release
target="$HOME/Applications/PedalMacOSTTS.app"
osascript -e 'tell application id "com.pedal.macos-tts" to quit' >/dev/null 2>&1 || true
pkill -x PedalMacOSTTS >/dev/null 2>&1 || true
mkdir -p "$HOME/Applications"
rm -rf "$target"
cp -R build/PedalMacOSTTS.app "$target"
open "$target"
echo "$target"
