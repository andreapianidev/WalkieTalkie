#!/bin/bash
# Tiene premuto Parla sull'iPhone vero, due volte per 5 secondi, nella Talky gia' installata.
# Il ponte (ponte_iphone_android.py) si accende subito dopo: senza nessuno collegato il tasto non trasmette.
#   scripts/prove/voce_da_iphone.sh compila | prova | annulla | riascolta | radio | cb | pro     (UDID=<iphone> TEST_RUNNER_ATTESA=<secondi prima di premere> TEST_RUNNER_PREMI=<secondi di pressione>)
cd "$(dirname "$0")/tocca_iphone" || exit 1
id=${UDID:-00008120-000C38A13612201E}; dd=../../../build.noindex/tocca-iphone
export TEST_RUNNER_TASTI=$(cat ../../../WalkieTalkie/*.lproj/Localizable.strings | sed -nE 's/^"hold" *= *"(.*)";.*/\1/p' | sort -u | paste -sd'|' -)
x() { xcodebuild "$@" -project ToccaIPhone.xcodeproj -scheme ToccaIPhone -destination "id=$id" -derivedDataPath "$dd" -jobs 2 -allowProvisioningUpdates; }
case $1 in
    compila) xcodegen -q && x build-for-testing 2>&1 | grep -E 'error|TEST BUILD|warning: ' ; exit "${PIPESTATUS[0]}" ;;
    riascolta) python3 ../amico_vicino.py --secondi 55 & trap 'kill %1 2>/dev/null' EXIT
        out="$dd/riascolta-$(date +%H%M%S)"
        x test-without-building -only-testing:ToccaIPhone/VoceUITests/testRiascolta -resultBundlePath "$out.xcresult" 2>&1 | grep -E 'SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock'; esito=${PIPESTATUS[0]}
        xcrun xcresulttool export attachments --path "$out.xcresult" --output-path "$out" >/dev/null; echo "foto in $(cd "$out" && pwd)"; exit "$esito" ;;
    radio) out="$dd/radio-$(date +%H%M%S)"
        x test-without-building -only-testing:ToccaIPhone/VoceUITests/testRadioDiCasa -resultBundlePath "$out.xcresult" 2>&1 | grep -E 'SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock'; esito=${PIPESTATUS[0]}
        xcrun xcresulttool export attachments --path "$out.xcresult" --output-path "$out" >/dev/null; echo "foto in $(cd "$out" && pwd)"; exit "$esito" ;;
    cb) out="$dd/cb-$(date +%H%M%S)"
        x test-without-building -only-testing:ToccaIPhone/VoceUITests/testVoceCB -resultBundlePath "$out.xcresult" 2>&1 | grep -E 'SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock'; esito=${PIPESTATUS[0]}
        xcrun xcresulttool export attachments --path "$out.xcresult" --output-path "$out" >/dev/null; echo "foto in $(cd "$out" && pwd)"; exit "$esito" ;;
    pro) out="$dd/pro-$(date +%H%M%S)"
        x test-without-building -only-testing:ToccaIPhone/VoceUITests/testPaginaPro -resultBundlePath "$out.xcresult" 2>&1 | grep -E 'SCHERMO|error|failed|passed|skipped|TEST EXECUTE|passcode|nlock'; esito=${PIPESTATUS[0]}
        xcrun xcresulttool export attachments --path "$out.xcresult" --output-path "$out" >/dev/null; echo "foto in $(cd "$out" && pwd)"; exit "$esito" ;;
    prova) x test-without-building -only-testing:ToccaIPhone/VoceUITests/testParla -resultBundlePath "$dd/voce-$(date +%H%M%S).xcresult" 2>&1 | grep -E 'PREMO|LASCIO|SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock' ; exit "${PIPESTATUS[0]}" ;;
    annulla) x test-without-building -only-testing:ToccaIPhone/VoceUITests/testAnnullato -resultBundlePath "$dd/annulla-$(date +%H%M%S).xcresult" 2>&1 | grep --line-buffered -E 'PREMO|LASCIO|SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock' |
            while IFS= read -r riga; do echo "$(date +%T) $riga"
                [[ $riga == PREMO* ]] && { (sleep 6; xcrun devicectl device process launch --device "$id" com.apple.Preferences >/dev/null; echo "$(date +%T) aperta un'altra app") & }
            done; exit "${PIPESTATUS[0]}" ;;
    *) echo "compila | prova | annulla | riascolta | radio | cb | pro"; exit 2 ;;
esac
