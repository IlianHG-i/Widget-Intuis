#!/bin/bash
# Boucle rapide : compile et relance SEULEMENT l'app (apercu interactif). Ne touche pas au widget du bureau.
set -euo pipefail
cd "$(dirname "$0")/.."
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
./scripts/build.sh | grep -E "error:|BUILD" | sort -u
osascript -e 'tell application "Intuis" to quit' 2>/dev/null || true
sleep 1
"$LSR" -u build/Build/Products/Release/Intuis.app 2>/dev/null || true
rm -rf ~/Applications/Intuis.app && cp -R build/Build/Products/Release/Intuis.app ~/Applications/
open ~/Applications/Intuis.app
echo "App relancee (apercu). Widget du bureau non touche : ./scripts/install.sh quand tu veux le mettre a jour."
