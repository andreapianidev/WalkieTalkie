#!/bin/bash
# La versione definitiva del Mac (Release, quindi con Crashlytics acceso) aperta N volte (12): non deve chiudersi mai.
# Le altre prove del Mac sono Debug, dove Firebase e' spento: la 4.7.3 (308) le passava tutte e si chiudeva all'avvio.
#   scripts/prove/prova_avvii_mac.sh [app] [volte]     (predefinita: quella archiviata da archivia-store.sh). Apre Talky dietro le altre finestre.
set -uo pipefail
cd "$(dirname "$0")/../.."
app=${1:-build.noindex/store/mac/Talky.xcarchive/Products/Applications/Talky.app}; volte=${2:-12}
app=$(cd "$app" && pwd) || exit 1
/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' -c 'Print CFBundleVersion' "$app/Contents/Info.plist" | tr '\n' ' '; echo
chiuse=0
for i in $(seq "$volte"); do
  open -g -n "$app"; sleep 4
  # -i: il sistema scrive il percorso con le maiuscole vere, la shell con quelle digitate.
  pid=$(pgrep -if "$app/Contents/MacOS/Talky" | head -1)
  if [ -n "$pid" ]; then kill "$pid"; while kill -0 "$pid" 2>/dev/null; do sleep 0.2; done
  else chiuse=$((chiuse + 1)); echo "avvio $i: chiusa"; fi
done
# Una copia sola nel Launchpad: questa esce dal registro.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$app"
echo "$volte avvii, $chiuse chiusure"
[ $chiuse = 0 ]
