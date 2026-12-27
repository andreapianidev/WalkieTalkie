#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_messaggi_iphone.sh
# I messaggi scritti nell'app iPhone vera, nel simulatore muto: l'amico scrive, si legge, gli si risponde.
# Prima si compila: coda-simulatore esegui --coda compilazione --progetto Talky --stima 8 -- env COMPILA=1 scripts/prove/prova_messaggi_iphone.sh
# Poi: coda-simulatore esegui --progetto Talky --stima 4 -- scripts/prove/prova_messaggi_iphone.sh
# Variabili: IPHONE (il simulatore), OUT (cartella di foto e registri).
set -euo pipefail
cd "$(dirname "$0")/../.."
iphone=${IPHONE:-95204D11-AF46-4E88-BDDC-20F1E347A80B}; p=build.noindex/Build/Products
if [ "${COMPILA:-}" = 1 ]; then
  exec xcodebuild build-for-testing -project WalkieTalkie.xcodeproj -scheme TalkyStoreShots -destination "generic/platform=iOS Simulator" \
    -derivedDataPath build.noindex -jobs 2 ARCHS=arm64 CODE_SIGNING_ALLOWED=YES -quiet
fi
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
trap 'kill $(jobs -p) 2>/dev/null || true; xcrun simctl shutdown "$iphone" 2>/dev/null || true' EXIT
swiftc -suppress-warnings -parse-as-library -o "$out/amico" scripts/prove/amico_in_stanza.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,MicTap}.swift
codice=$("$out/amico")
xcrun simctl boot "$iphone"; xcrun simctl bootstatus "$iphone" >/dev/null
# L'amico scrive una volta sola: aspetta che Talky sia nella stanza.
INSIEME=1 RIGHE=12 "$out/amico" "$codice" 0 1 90 > "$out/amico.log" 2>&1 &
esito=0
TEST_RUNNER_STANZA="$codice" xcodebuild test-without-building -xctestrun "$(ls -t $p/TalkyStoreShots*.xctestrun | head -1)" \
  -destination "id=$iphone" -parallel-testing-enabled NO -only-testing:TalkyStoreShots/StoreShotsUITests/testMessaggi \
  -resultBundlePath "$out/test.xcresult" > "$out/test.log" 2>&1 || esito=$?
xcrun xcresulttool export attachments --path "$out/test.xcresult" --output-path "$out/foto" >/dev/null || true
grep -E "error:|passed|failed" "$out/test.log" | head -5 || true
cat "$out/amico.log"
grep -q "^messaggio di .*: ti sento bene" <(tr A-Z a-z < "$out/amico.log") || { echo "NO   la risposta non e' arrivata all'amico"; esito=1; }
[ $esito = 0 ] && echo "OK   messaggi letti e scritti dall'iPhone"
echo "foto e registri in $out"; exit $esito
