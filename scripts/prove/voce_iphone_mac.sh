#!/bin/bash
# La voce Multipeer dell'iPhone vero, senza simulatore: un secondo telefono finto sul Mac lo invita, l'iPhone accetta e
# parla per PREMI secondi (10), poi si misura quanto ci mette il messaggio dal rilascio. Niente suoni sul telefono.
# Prima: Talky Debug installata e "voce_da_iphone.sh compila".
#   coda-simulatore esegui --coda iphone --progetto WalkieTalkie --stima 3 -- scripts/prove/voce_iphone_mac.sh     (UDID=<iphone>)
cd "$(dirname "$0")/tocca_iphone" || exit 1
id=${UDID:-00008120-000C38A13612201E}; premi=${PREMI:-10}; radice=$(cd ../../.. && pwd)
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"; trap 'kill $(jobs -p) 2>/dev/null' EXIT
swiftc -suppress-warnings "$radice/scripts/audit/multipeer_prova.swift" -o "$out/telefono" || exit 1
ora() { while IFS= read -r r; do echo "$(date +%T) $r"; done; }
(TEST_RUNNER_PREMI=$premi xcodebuild test-without-building -collect-test-diagnostics never -project ToccaIPhone.xcodeproj -scheme ToccaIPhone \
  -destination "id=$id" -derivedDataPath "$radice/build.noindex/tocca-iphone" -only-testing:ToccaIPhone/VoceUITests/testAccetta \
  -resultBundlePath "$out/iphone.xcresult" 2>&1 | grep --line-buffered -E 'SCHERMO|PREMO|LASCIO|error:|passed|failed' | ora > "$out/iphone.log") &
# Si annuncia quando Talky e' gia' aperta.
until grep -q started "$out/iphone.log" 2>/dev/null || [ $SECONDS -gt 25 ]; do sleep 1; done
MUTO=1 "$out/telefono" $((premi + ${ATTESA:-100})) 2>&1 | ora | tee "$out/mac.log"; esito=${PIPESTATUS[0]}
cut -c1-200 "$out/iphone.log"
grep -q "s di voce" "$out/mac.log"
