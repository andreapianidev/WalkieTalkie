#!/bin/bash
# Il telefono ruotato mentre il modulo del consenso si carica (rete lenta): Talky non deve chiudersi, e il modulo deve arrivare lo stesso.
# Vuole la build release: in debug il consenso non si chiede. Il modulo esce solo da un indirizzo europeo.
# RITARDI="3.6 3.8 4" prova solo quei momenti della prima rotazione, in secondi dall'avvio.
#   coda-simulatore esegui --progetto WalkieTalkie --stima 6 -- scripts/prove/prova_consenso_android.sh [apk] [giri]
set -uo pipefail
cd "$(dirname "$0")/../.."
apk=${1:-Android/app/build/outputs/apk/release/app-release.apk}; giri=${2:-12}
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; app=com.immaginet.talky.android; adb="$sdk/platform-tools/adb"
export ANDROID_SERIAL=emulator-5580
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
"$sdk/emulator/emulator" -avd "${AVD:-talky}" -port 5580 -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1; kill $(jobs -p) 2>/dev/null' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
"$adb" uninstall $app >/dev/null 2>&1; "$adb" install -r "$apk" | tail -1
"$adb" shell settings put global hide_error_dialogs 1; "$adb" shell settings put system accelerometer_rotation 0
"$adb" shell svc power stayon true; "$adb" shell input keyevent KEYCODE_WAKEUP; "$adb" shell wm dismiss-keyguard; sleep 2
"$adb" shell dumpsys package $app | grep -m1 versionName
"$adb" emu network delay 400 >/dev/null
"$adb" logcat -b crash -c; moduli=0; storti=0
modulo() { "$adb" shell uiautomator dump /sdcard/v.xml >/dev/null 2>&1; "$adb" shell cat /sdcard/v.xml | grep -qi 'WebView'; }
ritardi=(${RITARDI:-$(python3 -c "print(*[round(i * 0.35, 2) for i in range(1, $giri + 1)])")}); giri=${#ritardi[@]}
for i in $(seq "$giri"); do
  "$adb" shell am force-stop $app; "$adb" shell pm clear $app >/dev/null; "$adb" shell settings put system user_rotation 0
  "$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
  # Ogni giro ruota in un momento diverso, due volte: prima, durante e dopo il caricamento.
  "$adb" logcat -b main -c; sleep "${ritardi[$((i - 1))]}"; "$adb" shell settings put system user_rotation 1
  sleep 1.2; "$adb" shell settings put system user_rotation 0
  visto=no; for _ in 1 2 3 4; do sleep 2; modulo && { visto=si; break; }; done
  # Un'uscita e un rientro fanno riprovare chi si e' perso il modulo; il secondo dice se e' bloccato o solo lento.
  for rientro in 1 2; do
    [ "$visto" = no ] || break
    "$adb" shell input keyevent KEYCODE_HOME; sleep 1; "$adb" shell am start -n $app/com.immaginet.talky.MainActivity >/dev/null 2>&1
    for _ in 1 2 3 4; do sleep 2; modulo && { visto="al rientro $rientro"; break; }; done
  done
  "$adb" logcat -b main -d > "$out/giro$i.log"
  [ "$visto" != no ] && moduli=$((moduli + 1))
  # Dopo due aperture senza risposta Google puo' dire che gli annunci si chiedono senza modulo: non e' un modulo perso.
  [ "$visto" = no ] && grep -q 'UMP_aaos":"\[' "$out/giro$i.log" && { visto="non richiesto da Google"; moduli=$((moduli + 1)); }
  echo "giro $i (${ritardi[$((i - 1))]} s): modulo $visto, $([ -n "$("$adb" shell pidof $app)" ] && echo aperta || echo CHIUSA)"
  # Fermo da tre secondi: un modulo solo, che un tocco su Consent chiude e che non torna.
  sleep 3; "$adb" exec-out screencap -p > "$out/giro$i.png"
  if [ "$visto" != no ] && [ "$visto" != "non richiesto da Google" ]; then
    finestre=$("$adb" shell dumpsys window windows | grep -c "Window #.*$app/com.immaginet.talky.MainActivity"); modulo && fermo=si || fermo=no
    "$adb" shell input tap 540 1752; sleep 3; modulo && dopo="ANCORA APERTO" || dopo=chiuso
    sleep 4; modulo && dopo="$dopo, TORNATO"
    "$adb" exec-out screencap -p > "$out/giro$i-dopo.png"
    echo "      finestre di Talky $finestre, modulo fermo $fermo, dopo il tocco $dopo"
    [ "$fermo $dopo" = "si chiuso" ] || storti=$((storti + 1))
  fi
done
"$adb" logcat -b crash -d > "$out/crash.log"; errori=$(grep -c "Process: $app\|>>> $app" "$out/crash.log")  # non quelle di uiautomator
grep -m3 -A6 "Process: $app" "$out/crash.log"
echo "$giri giri, $errori chiusure, modulo arrivato $moduli volte, $storti storti, foto in $out"
[ "$errori" = 0 ] && [ $moduli = "$giri" ] && [ $storti = 0 ]
