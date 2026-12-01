#!/bin/bash
# Compile, installe dans ~/Applications et verifie que macOS a bien pris le widget a jour.
# A utiliser pour TOUTE mise a jour. Ne jamais faire "killall chronod" juste apres l'install.
set -euo pipefail
cd "$(dirname "$0")/.."

KIND="IntuisMediumWidget"   # ne pas changer : changer le kind ou les tailles orpheline les widgets poses
APP=~/Applications/Intuis.app
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

./scripts/build.sh
osascript -e 'tell application "Intuis" to quit' 2>/dev/null || true
sleep 1
rm -rf "$APP" && cp -R build/Build/Products/Release/Intuis.app "$APP"
"$LSR" -u build/Build/Products/Release/Intuis.app 2>/dev/null || true   # evite un 2e enregistrement (version differente)
"$LSR" -f "$APP"
pluginkit -a "$APP/Contents/PlugIns/IntuisWidget.appex"
# Le processus du widget encore vivant est de l'ancienne version : macOS refuserait d'enregistrer son rendu
# ("Bundle version did not match"). On le tue (PAS chronod) pour que la nouvelle version soit lancee.
killall IntuisWidget 2>/dev/null || true
open "$APP"   # l'app recharge les timelines au lancement

# Attend que chronod (service des widgets) ait relu les descripteurs de CETTE version
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleVersion" "$APP/Contents/PlugIns/IntuisWidget.appex/Contents/Info.plist")
TMP=$(mktemp -d); G=~/Library/Group\ Containers/group.com.apple.chronod/chronod
for i in $(seq 1 30); do
  cp "$G"/chrono.sql* "$TMP"/ 2>/dev/null || true
  OK=$(python3 -I - "$TMP/chrono.sql" "$VERSION" "$KIND" <<'PY'
import sqlite3, sys, plistlib
db, version, kind = sys.argv[1:4]
c = sqlite3.connect(db)
v = c.execute("select version from ExtensionMetadata where bundleIdentifier like '%ilianhg%'").fetchone()
d = c.execute("select data from Descriptors where bundleIdentifier like '%ilianhg%'").fetchone()
kinds = [o for o in plistlib.loads(d[0])["$objects"] if isinstance(o, str)] if d else []
print("ok" if v and version in v[0] and kind in kinds else "no")
PY
  ) || OK=no
  [ "$OK" = "ok" ] && { echo "Widget a jour (version $VERSION). Les widgets deja poses se rafraichissent tout seuls."; rm -rf "$TMP"; exit 0; }
  sleep 2
done
rm -rf "$TMP"
echo "ATTENTION : macOS n'a pas encore relu le widget (version $VERSION)."
echo "Ferme/rouvre la galerie des widgets, ou deconnecte/reconnecte ta session."
exit 1
