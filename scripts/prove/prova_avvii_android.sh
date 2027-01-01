#!/bin/bash
# L'app Android vera aperta da zero N volte (20), dati cancellati ogni volta come al primo avvio: non deve chiudersi mai.
#   coda-simulatore esegui --progetto WalkieTalkie --stima 4 -- scripts/prove/prova_avvii_android.sh [apk] [volte]     (AVD=talky29 per Android 10)
set -uo pipefail
cd "$(dirname "$0")/../.."
apk=${1:-Android/app/build/outputs/apk/release/app-release.apk}; volte=${2:-20}
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; app=com.immaginet.talky.android; adb="$sdk/platform-tools/adb"
export ANDROID_SERIAL=emulator-5580
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
"$sdk/emulator/emulator" -avd "${AVD:-talky}" -port 5580 -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1; kill $(jobs -p) 2>/dev/null' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
"$adb" uninstall $app >/dev/null 2>&1; "$adb" install -r "$apk" | tail -1
"$adb" shell settings put global hide_error_dialogs 1
"$adb" shell svc power stayon true; "$adb" shell input keyevent KEYCODE_WAKEUP; "$adb" shell wm dismiss-keyguard; sleep 2
"$adb" shell dumpsys package $app | grep -m1 versionName
"$adb" logcat -b crash -c; "$adb" logcat -b main -c; "$adb" logcat -b events -c; chiuse=0 muti=0
for i in $(seq "$volte"); do
  "$adb" shell am force-stop $app; [ $((i % 2)) = 1 ] && "$adb" shell pm clear $app >/dev/null
  "$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
  # Col Mac carico il processo di prima ci mette anche 14 secondi a morire, e il nuovo parte solo dopo.
  for _ in $(seq 30); do "$adb" shell dumpsys window | grep -m1 mCurrentFocus | grep -q "$app" && break; sleep 1; done; sleep 3
  # Senza la finestra di Talky (o del consenso) davanti l'avvio non prova niente.
  "$adb" shell dumpsys window | grep -m1 mCurrentFocus | grep -q "$app" || { muti=$((muti + 1)); echo "avvio $i: $("$adb" shell dumpsys window | grep -m1 mCurrentFocus)"; }
  [ -n "$("$adb" shell pidof $app)" ] || { chiuse=$((chiuse + 1)); echo "avvio $i: chiusa"; }
  [ "$i" -le 2 ] && "$adb" exec-out screencap -p > "$out/avvio$i.png"
done
# Chi ha chiuso il processo: il sistema lo scrive qui anche quando Talky non ha colpa.
"$adb" logcat -b events -b system -d -v threadtime > "$out/eventi.log"
"$adb" logcat -b crash -d > "$out/crash.log"; errori=$(grep -c "Process: $app\|>>> $app" "$out/crash.log"); errori=$((errori + $(grep -cE "am_(crash|anr).*$app" "$out/eventi.log")))  # non quelle di uiautomator
grep -m3 -A6 "Process: $app" "$out/crash.log"
echo "$volte avvii, $chiuse chiusure, $errori errori nel registro, $muti senza finestra, foto in $out"
[ $chiuse = 0 ] && [ "$errori" = 0 ] && [ $muti = 0 ]
