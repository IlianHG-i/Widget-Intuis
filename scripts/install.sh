#!/bin/bash
# Compile, installe dans ~/Applications et verifie que macOS a bien pris le widget a jour.
# A utiliser pour TOUTE mise a jour. Rien n'est tue pendant l'installation : seulement apres un echec constate.
set -euo pipefail
cd "$(dirname "$0")/.."

KIND="IntuisMediumWidget"   # ne pas changer : changer le kind ou les tailles orpheline les widgets poses
APP=~/Applications/Intuis.app
LSR=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

./scripts/build.sh
osascript -e 'tell application "Intuis" to quit' 2>/dev/null || true
sleep 1
# La copie dans build/ est enregistree par xcodebuild et prend le pas sur ~/Applications : on la desenregistre.
"$LSR" -u build/Build/Products/Release/Intuis.app 2>/dev/null || true
rm -rf "$APP" && cp -R build/Build/Products/Release/Intuis.app "$APP"
"$LSR" -f "$APP"
pluginkit -a "$APP/Contents/PlugIns/IntuisWidget.appex"
# IMPORTANT : ne rien tuer ici. macOS lit la liste des widgets en lancant l'extension ; la tuer l'empeche de finir.
open "$APP"

# Le widget WidgetKit est-il pose sur le bureau ? Sinon il n'y a rien a recharger : on l'indique et on s'arrete la.
PLACED=$(python3 -I - <<'PY'
import plistlib, os
P = os.path.expanduser("~/Library/Containers/com.apple.notificationcenterui/Data/Library/Preferences/com.apple.notificationcenterui.plist")
try:
    w = plistlib.load(open(P, "rb"))["widgets"]["instances"]
    print("yes" if any(b"IntuisMediumWidget" in plistlib.loads(b)["widget"] for b in w) else "no")
except Exception:
    print("unknown")
PY
)
if [ "$PLACED" = "no" ]; then
  echo "App et widget installes. Aucun widget Intuis n'est pose sur le bureau : ajoute-le (clic droit sur le fond > Modifier les widgets > Intuis)."
  exit 0
fi

# Verification : on attend un rechargement REUSSI du widget (lu dans les logs de macOS).
# Si ca ne passe pas (ancien processus / service bloque), on relance le processus du widget, puis chronod en dernier recours.
START=$(date "+%Y-%m-%d %H:%M:%S")
reload_ok() {
  /usr/bin/log show --start "$START" --style compact \
    --predicate 'process == "chronod" AND eventMessage CONTAINS "IntuisMediumWidget" AND eventMessage CONTAINS "reload: succeeded"' 2>/dev/null | grep -q succeeded
}
wait_ok() { for i in $(seq 1 "$1"); do reload_ok && return 0; sleep 2; done; return 1; }

if wait_ok 10; then echo "Widget a jour : rechargement reussi."; exit 0; fi
echo "Pas de rechargement reussi : relance du processus du widget..."
killall IntuisWidget 2>/dev/null || true
START=$(date "+%Y-%m-%d %H:%M:%S"); open "$APP"
if wait_ok 10; then echo "Widget a jour (apres relance du processus)."; exit 0; fi
echo "Toujours bloque : relance du service des widgets (chronod)..."
killall chronod 2>/dev/null || true
START=$(date "+%Y-%m-%d %H:%M:%S")
if wait_ok 15; then echo "Widget a jour (apres relance de chronod)."; exit 0; fi
echo "ATTENTION : le widget ne s'est pas recharge. Clique sur le bouton de rechargement du widget, ou re-ajoute-le depuis la galerie."
exit 1
