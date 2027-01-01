#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_messaggi_iphone.sh
# I messaggi scritti nell'app vera sull'iPhone collegato: l'amico scrive, si legge, gli si risponde. Il telefono dev'essere sbloccato.
# SIMULATORE=1, alla compilazione e alla prova: nel simulatore muto, senza toccare il telefono.
# Prima si compila: coda-simulatore esegui --coda compilazione --progetto Talky --stima 8 -- env COMPILA=1 scripts/prove/prova_messaggi_iphone.sh
# Poi: coda-simulatore esegui --coda iphone --progetto Talky --stima 4 -- scripts/prove/prova_messaggi_iphone.sh
# Variabili: IPHONE (l'UDID, se non e' l'unico collegato), OUT (cartella di foto e registri).
set -euo pipefail
cd "$(dirname "$0")/../.."
p=build.noindex/Build/Products; dove=iphoneos; meta="generic/platform=iOS"; firma=-allowProvisioningUpdates
[ -z "${SIMULATORE:-}" ] || { dove=iphonesimulator; meta="generic/platform=iOS Simulator"; firma="ARCHS=arm64 CODE_SIGNING_ALLOWED=YES"; }
if [ "${COMPILA:-}" = 1 ]; then
  exec xcodebuild build-for-testing -project WalkieTalkie.xcodeproj -scheme TalkyStoreShots -destination "$meta" \
    -derivedDataPath build.noindex -jobs 2 $firma -quiet
fi
[ -z "${SIMULATORE:-}" ] || IPHONE=${IPHONE:-95204D11-AF46-4E88-BDDC-20F1E347A80B}
iphone=${IPHONE:-$(xcrun devicectl list devices 2>/dev/null | awk '/physical/ && /iPhone/ && /available|connected/ {for (i = 1; i <= NF; i++) if ($i == "(UDID)") print $(i-1)}' | head -1)}
[ -n "$iphone" ] || { echo "NO   nessun iPhone collegato"; exit 1; }
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
trap 'kill $(jobs -p) 2>/dev/null || true; [ -z "${SIMULATORE:-}" ] || xcrun simctl shutdown "$iphone" 2>/dev/null || true' EXIT
swiftc -suppress-warnings -parse-as-library -o "$out/amico" scripts/prove/amico_in_stanza.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
codice=$("$out/amico")
[ -z "${SIMULATORE:-}" ] || { xcrun simctl boot "$iphone"; xcrun simctl bootstatus "$iphone" >/dev/null; }
# L'amico scrive una volta sola: aspetta che Talky sia nella stanza.
INSIEME=1 RIGHE=12 "$out/amico" "$codice" 0 1 90 > "$out/amico.log" 2>&1 &
esito=0
TEST_RUNNER_STANZA="$codice" xcodebuild test-without-building -xctestrun "$(ls -t $p/TalkyStoreShots*$dove*.xctestrun | head -1)" \
  -destination "id=$iphone" -parallel-testing-enabled NO -only-testing:TalkyStoreShots/StoreShotsUITests/testMessaggi \
  -resultBundlePath "$out/test.xcresult" > "$out/test.log" 2>&1 || esito=$?
xcrun xcresulttool export attachments --path "$out/test.xcresult" --output-path "$out/foto" >/dev/null || true
grep -E "error:|passed|failed" "$out/test.log" | head -5 || true
cat "$out/amico.log"
grep -q "^messaggio di .*: ti sento bene" <(tr A-Z a-z < "$out/amico.log") || { echo "NO   la risposta non e' arrivata all'amico"; esito=1; }
[ $esito = 0 ] && echo "OK   messaggi letti e scritti dall'iPhone"
echo "foto e registri in $out"; exit $esito
