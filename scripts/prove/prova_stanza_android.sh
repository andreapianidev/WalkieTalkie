#!/bin/bash
# creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - prova_stanza_android.sh
# Una stanza aperta da un invito nell'app Android vera: da soli si vedono i passi, con un amico dentro spariscono.
# Serve l'APK Debug gia' compilato. Poi: coda-simulatore esegui --progetto Talky --stima 6 -- scripts/prove/prova_stanza_android.sh
# Variabili: OUT (cartella delle foto), LINGUE (predefinite: it ar).
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; adb="$sdk/platform-tools/adb"; app=com.immaginet.talky.android
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
swiftc -suppress-warnings -parse-as-library -o "$out/amico" scripts/prove/stanza_watch.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
codice=$("$out/amico")
"$sdk/emulator/emulator" -avd talky -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1 || true; kill $(jobs -p) 2>/dev/null || true' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
# In sola lettura: la Talky che c'e' gia', firmata per lo Store, torna alla chiusura.
"$adb" uninstall $app >/dev/null 2>&1 || true
"$adb" install -r -g Android/app/build/outputs/apk/debug/app-debug.apk | tail -1
testi() { "$adb" exec-out uiautomator dump /dev/tty 2>/dev/null | grep -oE 'text="[^"]+"' | sed 's/^text="//; s/"$//'; }
foto() { "$adb" exec-out screencap -p > "$out/$1.png"; }
# Si aspetta il testo, non i secondi: col Mac carico l'emulatore va dieci volte piu' piano.
vedi() { # nome, testo atteso
  for _ in $(seq 40); do
    testi > "$out/$1.txt" || true
    if grep -qF "$2" "$out/$1.txt"; then sleep 2; foto "$1"; echo "OK   $1"; return; fi
    sleep 3
  done
  foto "$1"; echo "NO   $1, atteso: $2, letto: $(tr '\n' '|' < "$out/$1.txt" | cut -c1-300)"; esito=1
  # Perche' non c'e': crash, chiusura o app mai arrivata davanti.
  "$adb" logcat -d -v time > "$out/$1.logcat"
  grep -E "E/AndroidRuntime|am_crash|Force finishing|Killing .*talky|ANR in" "$out/$1.logcat" | tail -25 || true
}
testo() { python3 -c "import re,sys; print(re.search(r'^\"$2\" = \"(.*)\";\$', open('$1').read(), re.M)[1])"; }
apri() { "$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity -a android.intent.action.VIEW -d "talky://room/$codice" >/dev/null; }
salva() { "$adb" shell am force-stop $app; "$adb" shell "run-as $app sh -c 'mkdir -p shared_prefs; cat > shared_prefs/$1.xml'" <<< "<?xml version='1.0' encoding='utf-8' standalone='yes' ?><map>$2</map>"; }
esito=0
"$adb" shell settings put global hide_error_dialogs 1
# Chi aggiorna e arriva da un invito: subito le regole, niente davanti.
salva talky_prefs '<boolean name="has_seen_onboarding" value="true" />'
apri; vedi regole "$(testo WalkieTalkie/en.lproj/Localizable.strings mumble_rules_accept)"
# Android ricrea la schermata (tema scuro) mentre l'app si avvia: l'invito non deve perdersi.
salva talky_prefs '<boolean name="has_seen_onboarding" value="true" />'
apri & "$adb" shell cmd uimode night yes >/dev/null; sleep 1; "$adb" shell cmd uimode night no >/dev/null; wait $!
vedi ricreata "$(testo WalkieTalkie/en.lproj/Localizable.strings mumble_rules_accept)"
salva talky_rooms '<boolean name="mumble_rules_accepted" value="true" />'
for l in ${LINGUE:-it ar}; do
  "$adb" logcat -c || true
  "$adb" shell cmd locale set-app-locales $app --user 0 --locales "$l"; sleep 3; apri
  vedi "sola-$l" "$(testo "Shared/Tour/$l.lproj/Tour.strings" guide_title)"
done
"$out/amico" "$codice" 200 > "$out/amico.log" 2>&1 &
for _ in $(seq 30); do sleep 3; testi > "$out/con-amico.txt" || true; [ -s "$out/con-amico.txt" ] && ! grep -qF "$(testo "Shared/Tour/$l.lproj/Tour.strings" guide_title)" "$out/con-amico.txt" && break; done
foto con-amico; grep -qF "${codice:0:4}-${codice:4:4}" "$out/con-amico.txt" && echo "OK   con un amico i passi spariscono" || { echo "NO   con-amico"; esito=1; }
"$adb" shell am force-stop $app; "$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
"$adb" shell cmd locale set-app-locales $app --user 0 --locales it
vedi novita "$(testo Shared/Tour/it.lproj/Tour.strings guide_news | cut -c1-40)"
exit $esito
