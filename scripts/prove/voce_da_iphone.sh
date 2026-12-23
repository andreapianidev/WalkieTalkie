#!/bin/bash
# Tiene premuto Parla sull'iPhone vero, due volte per 5 secondi, nella Talky gia' installata.
# Il ponte (ponte_iphone_android.py) si accende subito dopo: senza nessuno collegato il tasto non trasmette.
#   scripts/prove/voce_da_iphone.sh compila | prova     (UDID=<iphone> TEST_RUNNER_ATTESA=<secondi prima di premere>)
cd "$(dirname "$0")/tocca_iphone" || exit 1
id=${UDID:-00008120-000C38A13612201E}; dd=../../../build.noindex/tocca-iphone
export TEST_RUNNER_TASTI=$(cat ../../../WalkieTalkie/*.lproj/Localizable.strings | sed -nE 's/^"hold" *= *"(.*)";.*/\1/p' | sort -u | paste -sd'|' -)
x() { xcodebuild "$@" -project ToccaIPhone.xcodeproj -scheme ToccaIPhone -destination "id=$id" -derivedDataPath "$dd" -jobs 2 -allowProvisioningUpdates; }
case $1 in
    compila) xcodegen -q && x build-for-testing 2>&1 | grep -E 'error|TEST BUILD|warning: ' ; exit "${PIPESTATUS[0]}" ;;
    prova) x test-without-building -resultBundlePath "$dd/voce-$(date +%H%M%S).xcresult" 2>&1 | grep -E 'PREMO|LASCIO|SCHERMO|error|failed|passed|TEST EXECUTE|passcode|nlock' ; exit "${PIPESTATUS[0]}" ;;
    *) echo "compila | prova"; exit 2 ;;
esac
