#!/bin/bash
# creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - prova_stanza_watch.sh
# Una conversazione vera dal polso: Watch e iPhone simulati, il server delle
# stanze e un amico sul Mac. Il test preme il tasto PTT del Watch tre volte; la voce e' un tono, niente microfono.
# Prima si compila (vedi COMPILA sotto), poi: coda-simulatore esegui --progetto Talky --stima 6 -- scripts/prove/prova_stanza_watch.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
# Fra i due simulatori WatchConnectivity non si collega in modo affidabile: i messaggi passano da SimulatedLink.
# Per nome: il codice cambia ogni volta che il simulatore viene ricreato.
sim() { xcrun simctl list devices available | sed -nE "s/^ +$1 \\(([0-9A-F-]{36})\\).*/\\1/p" | head -1; }
iphone=${IPHONE:-$(sim "Talky prove")}; watch=${WATCH:-$(sim "Talky Watch prove")}
[ -n "$iphone" ] && [ -n "$watch" ] || { echo "mancano i simulatori 'Talky prove' e 'Talky Watch prove'"; exit 1; }
p=build.noindex/Build/Products; app=com.Andrea-Piani.WalkieTalkie; out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
if [ "${COMPILA:-}" = 1 ]; then
  x() { xcodebuild build-for-testing -project WalkieTalkie.xcodeproj -scheme "$1" -destination "generic/platform=$2" \
    -derivedDataPath build.noindex -jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=YES -quiet; }
  x WalkieTalkie "iOS Simulator"; x TalkyWatchShots "watchOS Simulator"; exit
fi
finito() { kill $(jobs -p) 2>/dev/null || true; xcrun simctl shutdown "$watch" 2>/dev/null || true; xcrun simctl shutdown "$iphone" 2>/dev/null || true; }
trap finito EXIT
swiftc -parse-as-library -o "$out/amico" scripts/prove/stanza_watch.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
codice=$("$out/amico"); echo "stanza di prova pronta"
# Uno alla volta, e si misura solo a Mac calmo: accesi insieme portano un Air M2 a un carico di 400.
calmo() { for _ in $(seq 60); do [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -lt "${CARICO:-40}" ] && return; sleep 5; done; echo "Mac ancora carico: $(sysctl -n vm.loadavg)"; }
for d in "$iphone" "$watch"; do xcrun simctl boot "$d"; xcrun simctl bootstatus "$d" >/dev/null; calmo; done
xcrun simctl install "$iphone" $p/Debug-iphonesimulator/Talky.app
# Talky sul Watch si installa a mano: nel simulatore l'iPhone a volte non finisce mai di farlo.
xcrun simctl install "$watch" $p/Debug-watchsimulator/TalkyWatch.app
xcrun simctl privacy "$iphone" grant microphone $app
xcrun simctl privacy "$watch" grant microphone $app.watchkitapp || echo "permesso microfono del Watch non dato"
for d in "$iphone:iphone" "$watch:watch"; do
  xcrun simctl spawn "${d%%:*}" log stream --level debug --style compact \
    --predicate 'subsystem BEGINSWITH "com.Andrea-Piani.WalkieTalkie"' > "$out/${d##*:}.log" 2>&1 &
done
apri() { xcrun simctl launch --terminate-running-process "$iphone" $app -screenshotMode YES -isOnboardingComplete YES \
  -hasSeenFirstRunCoach YES -mumble_rules_accepted ${1:-YES} -wristPipe 1 -screenshotOpen "talky://room/$codice" >/dev/null; }
# Chi aggiorna e arriva da un invito: le regole, senza le novita' davanti.
apri NO; sleep 30; calmo; xcrun simctl io "$iphone" screenshot "$out/regole-iphone.png" >/dev/null 2>&1
apri
# Prima da soli nella stanza: l'iPhone deve mostrare i passi, il Watch il codice.
xcrun simctl launch "$watch" $app.watchkitapp -wristPipe 1 >/dev/null || true
sleep 12; calmo
xcrun simctl io "$iphone" screenshot "$out/sola-iphone.png" >/dev/null 2>&1
xcrun simctl io "$watch" screenshot "$out/sola-watch.png" >/dev/null 2>&1
"$out/amico" "$codice" 900 > "$out/amico.log" 2>&1 &
calmo
run=$(ls -t $p/TalkyWatchShots*.xctestrun | head -1)
esito=0
TEST_RUNNER_STANZA="${codice:0:4}-${codice:4:4}" xcodebuild test-without-building -xctestrun "$run" -destination "id=$watch" \
  -parallel-testing-enabled NO -only-testing:TalkyWatchShots/WatchShotsUITests/testStanza \
  -resultBundlePath "$out/test.xcresult" > "$out/test.log" 2>&1 || esito=$?
xcrun simctl io "$iphone" screenshot "$out/iphone.png" >/dev/null 2>&1 || true
xcrun simctl launch "$watch" $app.watchkitapp -wristMic 1 >/dev/null || true; sleep 6
grep -E "dal Watch|NON" "$out/amico.log" || true
grep -hE "prova\]" "$out/watch.log" | cut -c1-220 || true
echo "test del tasto: $([ $esito = 0 ] && echo passato || echo FALLITO), registri in $out"
exit $esito
