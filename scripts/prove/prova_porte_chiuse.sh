#!/bin/bash
# I due guasti di Talky Android 1.8.6 letti da Crashlytics l'1/1/2027, e lo stesso codice su iPhone e Mac:
#  - un server POC che vuole un certificato si ricorda, non si ripropone e non si racconta come guasto;
#  - gli annunci non si avviano sul filo principale, dove un Play Services lento blocca l'app (ANR).
# ANDROID=no salta le prove Gradle.
set -uo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT; esito=0
cp scripts/prove/porte_chiuse.swift "$d/main.swift"
swiftc -o "$d/prova" "$d/main.swift" Shared/RealRadio/ClosedDoors.swift && "$d/prova" || esito=1
python3 - <<'P' || esito=1
import re, sys
from pathlib import Path
A = Path("Android/app/src/main/java/com/immaginet/talky")
rooms, ads = (A / "live/rooms/Rooms.kt").read_text(), (A / "ads/AdManager.kt").read_text()
live = Path("Shared/RealRadio/LiveRadio.swift").read_text()
casi = {
    "Android: la ricerca lascia fuori i server chiusi": "manners.hiddenServers + manners.closedServers" in rooms,
    "Android: il rifiuto si ricorda": re.search(r"NEEDS_CERTIFICATE\) \{\s+manners\.rememberClosed\(", rooms),
    "Android: il rifiuto non e' un guasto": re.search(r"problem != LiveProblem\.NEEDS_CERTIFICATE\) Faults\.report\(Fault\.LIVE_FAILED", rooms),
    "iPhone e Mac: la ricerca lascia fuori i server chiusi": "hiddenServers.union(MumbleManners.closedServers)" in live,
    "iPhone e Mac: il rifiuto si ricorda e non e' un guasto":
        re.search(r"== \.needsCertificate \{[^}]*rememberClosed[^}]*\} else \{\s+Faults\.shared\.report\(\.liveFailed", live),
    "Android: annunci avviati fuori dal filo principale":
        ads.count("MobileAds.initialize(") == 1 and re.search(r"launch\(Dispatchers\.IO\) \{\s+MobileAds\.initialize\(", ads),
}
for nome, ok in casi.items(): print("OK " if ok else "NO ", nome)
sys.exit(0 if all(casi.values()) else 1)
P
if [ "${ANDROID:-si}" != no ]; then
  (cd Android && JAVA_HOME=${JAVA_HOME:-/opt/homebrew/opt/openjdk@17} ANDROID_HOME=${ANDROID_HOME:-$HOME/Library/Android/sdk} \
    ./gradlew -q testDebugUnitTest --tests '*ClosedDoorsTest' --tests '*FaultGateTest' --max-workers=2) && echo "OK  prove Android" || { echo "NO  prove Android"; esito=1; }
fi
exit $esito
