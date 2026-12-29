#!/bin/bash
# creato da Andrea Piani - 29/12/26 - https://www.andreapiani.com - prova_finestra_android.sh
# La finestra di MainActivity nasce prima del modulo di consenso, che la legge da un altro thread: al contrario, ogni tanto,
# l'app si chiudeva all'apertura con "Window couldn't find content container view" (Crashlytics 7097cbe0, 1.8 e 1.8.1).
# Legge la classe compilata, senza emulatore. Uso: scripts/prove/prova_finestra_android.sh [MainActivity.class]
set -euo pipefail
cd "$(dirname "$0")/../.."
export JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk@17} ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk}
classe=${1:-}
if [ -z "$classe" ]; then
  (cd Android && ./gradlew -q :app:compileDebugKotlin --max-workers=2)
  classe=$(find Android/app/build -path '*debug*' -path '*com/immaginet/talky/MainActivity.class' -print0 | xargs -0 ls -t | head -1)
fi
"$JAVA_HOME/bin/javap" -p -c "$classe" | python3 -c '
import re, sys
corpo = re.search(r"void onCreate\(android\.os\.Bundle\);\n(.*?)\n\n", sys.stdin.read(), re.S).group(1)
finestra, consenso = corpo.find("EdgeToEdge.enable"), corpo.find("AdManager.gatherConsentAndInitialize")
if min(finestra, consenso) < 0: sys.exit("NO   onCreate non chiama piu la finestra o il consenso: la prova va rivista")
if finestra > consenso: sys.exit("NO   il consenso parte prima della finestra")
print("OK   la finestra nasce prima del consenso")'
