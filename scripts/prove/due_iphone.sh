#!/bin/bash
# Due Talky vere fra loro: quella nel simulatore cerca e invita, l'iPhone vero accetta e parla per PREMI secondi (35), poi aspetta ATTESA.
# Nel simulatore il messaggio deve arrivare intero. Prima: Talky Debug per iphoneos (installata) e iphonesimulator, e tocca_iphone
# compilato con build-for-testing nelle cartelle build.noindex/tocca-iphone e build.noindex/tocca-simulatore.
#   coda-simulatore esegui --progetto WalkieTalkie --stima 5 -- scripts/prove/due_iphone.sh [tipo di simulatore]     (UDID=<iphone>)
cd "$(dirname "$0")/tocca_iphone" || exit 1
id=${UDID:-00008120-000C38A13612201E}; premi=${PREMI:-35}; radice=$(cd ../../.. && pwd)
dd=$radice/build.noindex/tocca-iphone; ds=$radice/build.noindex/tocca-simulatore; out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
sim=$(xcrun simctl create "Talky due iPhone" "${1:-iPhone 17}") || exit 1
trap 'xcrun simctl shutdown "$sim" 2>/dev/null; xcrun simctl delete "$sim"; kill $(jobs -p) 2>/dev/null' EXIT
xcrun simctl boot "$sim" && xcrun simctl bootstatus "$sim" >/dev/null
xcrun simctl install "$sim" "$radice/build.noindex/Build/Products/Debug-iphonesimulator/Talky.app"
xcrun simctl privacy "$sim" grant microphone com.Andrea-Piani.WalkieTalkie
xcrun simctl spawn "$sim" log stream --level info --predicate 'subsystem == "com.andreapiani.walkietalkie"' > "$out/simulatore.log" 2>&1 &
sleep 2
TEST_RUNNER_PREMI=$premi xcodebuild test-without-building -collect-test-diagnostics never -project ToccaIPhone.xcodeproj -scheme ToccaIPhone -destination "id=$id" -derivedDataPath "$dd" \
  -only-testing:ToccaIPhone/VoceUITests/testAccetta -resultBundlePath "$out/iphone.xcresult" > "$out/iphone.log" 2>&1 & vero=$!
TEST_RUNNER_ATTESA=${ATTESA:-$((premi + 14))} xcodebuild test-without-building -collect-test-diagnostics never -project ToccaIPhone.xcodeproj -scheme ToccaIPhone -destination "id=$sim" -derivedDataPath "$ds" \
  -only-testing:ToccaIPhone/VoceUITests/testCollega -resultBundlePath "$out/sim.xcresult" > "$out/sim.log" 2>&1; a=$?
wait $vero; b=$?
grep -hE 'SCHERMO|PREMO|LASCIO|error:|passed|failed' "$out/sim.log" "$out/iphone.log" | cut -c1-330
byte=$(grep -oE 'Messaggio audio ricevuto da .*: [0-9]+ bytes' "$out/simulatore.log" | grep -oE '[0-9]+ bytes' | sort -n | tail -1 | cut -d' ' -f1)
echo "arrivati $((${byte:-0} / 192000)) secondi, premuto $premi, foto e registri in $out"
[ $a = 0 ] && [ $b = 0 ] && [ $((${byte:-0} / 192000)) -ge $((premi - 3)) ]
