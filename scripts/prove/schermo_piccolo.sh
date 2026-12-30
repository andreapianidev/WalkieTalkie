#!/bin/bash
# Talky su un iPhone SE: con qualcuno collegato e un messaggio da riascoltare i tasti in basso devono stare tutti a schermo.
# Fa le foto, che si guardano a occhio. Il simulatore e' suo: lo crea, lo spegne e lo cancella.
#   coda-simulatore esegui --progetto WalkieTalkie --stima 3 -- scripts/prove/schermo_piccolo.sh [cartella]     (TIPO="iPhone 13 mini")
cd "$(dirname "$0")/../.." || exit 1
out=${1:-$(mktemp -d)}; mkdir -p "$out"; app=com.Andrea-Piani.WalkieTalkie
id=$(xcrun simctl create "Talky schermo piccolo" "${TIPO:-iPhone SE (3rd generation)}" 2>/dev/null) || exit 1
trap 'kill $(jobs -p) 2>/dev/null; xcrun simctl shutdown "$id" 2>/dev/null; xcrun simctl delete "$id"' EXIT
xcrun simctl bootstatus "$id" -b >/dev/null
xcrun simctl install "$id" build.noindex/Build/Products/Debug-iphonesimulator/Talky.app || exit 1
xcrun simctl privacy "$id" grant microphone $app
apri() { xcrun simctl launch --terminate-running-process "$id" $app -screenshotMode YES -talky_is_radio_mode NO -isOnboardingComplete YES -talky_whats_new_seen 4.7.1 -AppleLanguages "($1)" "${@:2}" >/dev/null; }
foto() { xcrun simctl io "$id" screenshot "$out/$1.png" >/dev/null 2>&1; }
# Il tedesco ha le parole piu' lunghe.
apri de; sleep 12; foto due_avvisi
apri de -talky_seen_mode_switch_hint YES; sleep 10; foto suggerimento
python3 scripts/prove/amico_vicino.py --secondi 32 > "$out/amico.log" & sleep 30; foto collegato
cat "$out/amico.log"; xcrun simctl spawn "$id" launchctl list | grep -q "$app" && echo "OK   aperta" || { echo "NO   si e' chiusa"; exit 1; }
echo "foto in $out"
