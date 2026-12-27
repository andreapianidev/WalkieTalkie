#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_guida_bande_android.sh
# Nell'app Android vera: il riconoscimento della voce si apre e risponde, la guida di HF, CB e POC si sfoglia tutta,
# poi si cerca davvero chi parla. Restano le foto da guardare e il registro senza crash.
# Servono gli APK Debug e di prova. coda-simulatore esegui --progetto Talky --stima 7 -- scripts/prove/prova_guida_bande_android.sh
# Variabili: OUT (cartella delle foto), LINGUA (it), LARGO (dp dello schermo, 411), ATTESA (secondi di ricerca, 60),
# BANDE (hf cb poc): una sola per un giro da un minuto.
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; app=com.immaginet.talky.android
# Una porta sua: un altro emulatore gia' acceso non si tocca.
export ANDROID_SERIAL=emulator-5580; adb="$sdk/platform-tools/adb"
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"; lingua=${LINGUA:-it}
"$sdk/emulator/emulator" -avd talky -port 5580 -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1 || true; kill $(jobs -p) 2>/dev/null || true' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
"$adb" uninstall $app >/dev/null 2>&1 || true
"$adb" install -r -g Android/app/build/outputs/apk/debug/app-debug.apk | tail -1
"$adb" install -r -g Android/app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk | tail -1
"$adb" shell settings put global hide_error_dialogs 1
"$adb" shell cmd alarm set-timezone Atlantic/Canary
"$adb" shell wm density $((1080 * 160 / ${LARGO:-411}))
"$adb" logcat -c
# Emulatore appena acceso e Mac carico: Android chiude il processo che non parte in tempo. Un secondo giro, dichiarato.
for giro in 1 2; do
  "$adb" shell am instrument -w -e class com.immaginet.talky.live.YamnetTest $app.test/androidx.test.runner.AndroidJUnitRunner | tee "$out/yamnet.txt" | grep -E 'OK|FAIL|Error' || true
  grep -q '^OK' "$out/yamnet.txt" && break
  echo "riconoscimento della voce, giro $giro: $(grep -m1 -oE 'shortMsg=.*' "$out/yamnet.txt")"; sleep 10
done
"$adb" logcat -d | grep -o 'yamnet: .*' || true
prefs() { "$adb" shell "run-as $app sh -c 'mkdir -p shared_prefs; cat > shared_prefs/$1.xml'" <<< "<?xml version='1.0' encoding='utf-8' standalone='yes' ?><map>$2</map>"; }
prefs talky_prefs '<boolean name="has_seen_onboarding" value="true" />'
prefs talky_schermate '<boolean name="seen_mode_switch_hint" value="true" /><boolean name="seen_first_run_coach" value="true" /><boolean name="notifications_asked" value="true" />'
"$adb" shell cmd locale set-app-locales $app --user 0 --locales "$lingua"
foto() { "$adb" exec-out screencap -p > "$out/$lingua-$1.png"; }
# Tocca il testo della chiave nella lingua della prova.
testo() { python3 -c "
import sys, xml.etree.ElementTree as E
for f in ('strings_ios.xml','strings_ui.xml','strings.xml'):
    for v in (sys.argv[2], ''):
        try: root = E.parse(f'Android/app/src/main/res/values{v}/{f}').getroot()
        except OSError: continue
        for s in root:
            if s.get('name') == sys.argv[1]: print(s.text.replace(chr(92), '')); sys.exit()
sys.exit('manca ' + sys.argv[1])" "$1" "-$lingua"; }
tocca() {
  local cosa punto; cosa=$(testo "$1")
  for _ in 1 2 3 4 5 6; do
    "$adb" exec-out uiautomator dump /dev/tty 2>/dev/null > "$out/schermo.xml" || true
    punto=$(python3 -c "
import re, sys
s = open(sys.argv[1]).read().replace('&apos;', chr(39)).replace('&#39;', chr(39)); m = re.search('\"' + re.escape(sys.argv[2]) + r'\"[^>]*bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]', s)
if m: a = list(map(int, m.groups())); print((a[0]+a[2])//2, (a[1]+a[3])//2)" "$out/schermo.xml" "$cosa")
    [ -n "$punto" ] && { "$adb" shell input tap $punto; return 0; }
    sleep 1
  done
  foto "manca-$1"; echo "NO   non trovo «$cosa»"; return 1
}
"$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
sleep 6; foto novita; tocca ios_got_it; sleep 2
for b in ${BANDE:-hf cb poc}; do
  pagine=3; [ "$b" = cb ] && pagine=4
  tocca "ui_band_$b"; sleep 2
  for i in $(seq "$pagine"); do
    sleep 2; foto "$b-$i"
    [ "$i" -lt "$pagine" ] && tocca band_next
  done
  if [ "$b" = poc ]; then tocca band_poc_open; sleep 4; foto poc-elenco; "$adb" shell input keyevent BACK; sleep 1; foto poc-schermo
  else
    tocca voice_someone; sleep 5; foto "$b-cerca"
    for _ in $(seq $((${ATTESA:-60} / 5))); do
      "$adb" exec-out uiautomator dump /dev/tty 2>/dev/null > "$out/schermo.xml" || true
      grep -qF -e "$(testo voice_live_title)" -e "$(testo voice_weather_title)" -e "$(testo hunt_cb_none_title)" "$out/schermo.xml" && break; sleep 5
    done
    foto "$b-esito"
  fi
done
"$adb" logcat -d > "$out/registro.txt"
if grep -E 'FATAL EXCEPTION|UnsatisfiedLink' "$out/registro.txt"; then echo "NO   crash, registro in $out"; exit 1; fi
grep -q '^OK' "$out/yamnet.txt" || { cat "$out/yamnet.txt"; echo "NO   il riconoscimento della voce non risponde"; exit 1; }
echo "ok   foto in $out"
