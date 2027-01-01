#!/bin/bash
# creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - prova_messaggi_android.sh
# I messaggi scritti nell'app Android vera: un amico entra nella stanza e scrive, si apre la finestra, gli si risponde.
# Serve l'APK Debug gia' compilato. Poi: coda-simulatore esegui --progetto Talky --stima 4 -- scripts/prove/prova_messaggi_android.sh
# Variabili: OUT (cartella delle foto).
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; adb="$sdk/platform-tools/adb"; app=com.immaginet.talky.android
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
swiftc -suppress-warnings -parse-as-library -o "$out/amico" scripts/prove/amico_in_stanza.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
codice=$("$out/amico")
"$sdk/emulator/emulator" -avd talky -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1 || true; kill $(jobs -p) 2>/dev/null || true' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
"$adb" uninstall $app >/dev/null 2>&1 || true
"$adb" install -r -g Android/app/build/outputs/apk/debug/app-debug.apk | tail -1
"$adb" shell settings put global hide_error_dialogs 1
salva() { "$adb" shell "run-as $app sh -c 'mkdir -p shared_prefs; cat > shared_prefs/$1.xml'" <<< "<?xml version='1.0' encoding='utf-8' standalone='yes' ?><map>$2</map>"; }
salva talky_prefs '<boolean name="has_seen_onboarding" value="true" />'
salva talky_rooms '<boolean name="mumble_rules_accepted" value="true" />'
"$adb" shell cmd locale set-app-locales $app --user 0 --locales it
testo() { python3 -c "import re,sys; print(re.search(r'^\"$1\" = \"(.*)\";\$', open('Shared/Tour/it.lproj/Tour.strings').read(), re.M)[1])"; }
# Il centro di quello che contiene il testo; niente se non c'e'.
centro() {
  "$adb" exec-out uiautomator dump /dev/tty 2>/dev/null | python3 -c '
import html, re, sys
cerco = sys.argv[1]
for nodo in re.findall(r"<node [^>]*>", sys.stdin.read()):
    campi = dict(re.findall(r"([\w-]+)=\"([^\"]*)\"", nodo))
    if cerco in html.unescape(campi.get("text", "")):
        a, b, c, d = map(int, re.findall(r"\d+", campi["bounds"]))
        print((a + c) // 2, (b + d) // 2); break' "$1" || true
}
esito=0
vedi() { # nome, testo atteso: aspetta che ci sia, lo fotografa e tiene il punto da toccare
  for _ in $(seq 40); do
    punto=$(centro "$2")
    if [ -n "$punto" ]; then sleep 1; "$adb" exec-out screencap -p > "$out/$1.png"; echo "OK   $1"; return; fi
    sleep 2
  done
  "$adb" exec-out screencap -p > "$out/$1.png"; echo "NO   $1, atteso: $2"; exit 1
}
"$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity -a android.intent.action.VIEW -d "talky://room/$codice" >/dev/null
vedi 1-da-soli "$(testo guide_title)"
# Parla poco: con la voce lo schermo si muove sempre e uiautomator non lo legge.
RIGHE=12 "$out/amico" "$codice" 5 1 220 > "$out/amico.log" 2>&1 &
vedi 2-da-leggere "3 < 5 & ciao"
"$adb" shell input tap $punto
vedi 3-aperti "$(testo chat_write)"
"$adb" shell input tap $punto; sleep 1
# "aiuto" toccando i tasti veri della tastiera: i tasti iniettati con input text passano da un'altra strada.
# Al primo giro la tastiera ci mette qualche secondo: i tocchi dati prima vanno persi.
for _ in $(seq 20); do "$adb" shell dumpsys input_method | grep -q "mInputShown=true" && break; sleep 1; done
sleep 3
# Con la tastiera su, l'ultimo di tredici messaggi si vede ancora.
vedi 3b-ultimo-sopra-la-tastiera "3 < 5 & ciao"
for tasto in "111 1864" "815 1710" "704 1710" "486 1710" "923 1710"; do "$adb" shell input tap $tasto; sleep 0.4; done
vedi 4-scritto iuto
punto=$(centro "$(testo chat_send)")
"$adb" shell input tap $punto
for _ in $(seq 15); do grep -q "^messaggio di" "$out/amico.log" && break; sleep 1; done
"$adb" exec-out screencap -p > "$out/5-risposto.png"
arrivato=$(sed -n 's/^messaggio di [^:]*: //p' "$out/amico.log")
if [ "$(tr A-Z a-z <<< "$arrivato")" = aiuto ]; then echo "OK   la risposta e' arrivata all'amico: $arrivato"; else echo "NO   atteso aiuto, arrivato: $arrivato"; esito=1; fi
# Cade la rete mentre si scrive: la finestra e la bozza restano, anche dopo la ripresa.
"$adb" shell input tap $(centro "$(testo chat_write)"); sleep 2
for tasto in "111 1864" "815 1710" "704 1710" "486 1710" "923 1710"; do "$adb" shell input tap $tasto; sleep 0.4; done
vedi 6-bozza iuto
"$adb" shell "svc wifi disable; svc data disable"; sleep 6
vedi 7-senza-rete iuto
"$adb" shell "svc wifi enable; svc data enable"; sleep 12
vedi 8-rete-tornata iuto
for _ in $(seq 20); do
  "$adb" shell input tap $(centro "$(testo chat_send)"); sleep 2
  [ "$(grep -c "^messaggio di" "$out/amico.log")" -ge 2 ] && break
done
"$adb" exec-out screencap -p > "$out/9-inviata-dopo.png"
if [ "$(grep -c "^messaggio di" "$out/amico.log")" -ge 2 ]; then echo "OK   tornata la rete, la bozza parte"; else echo "NO   la bozza non e' partita"; esito=1; fi
exit $esito
