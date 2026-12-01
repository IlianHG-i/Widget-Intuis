#!/bin/bash
# Genere la config depuis .env, le projet Xcode, puis compile.
set -euo pipefail
cd "$(dirname "$0")/.."
python3 -I scripts/gen_config.py
xcodegen generate --quiet
xcodebuild -project Intuis.xcodeproj -scheme Intuis -configuration Release \
  -derivedDataPath build -destination "platform=macOS" CURRENT_PROJECT_VERSION="$(date +%s)" build | tail -25
echo "App : build/Build/Products/Release/Intuis.app"
