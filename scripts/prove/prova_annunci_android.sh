#!/bin/bash
# Dopo il consenso gli annunci si avviano, e non sul filo principale: la' un Play Services lento blocca Talky (ANR 8fa95259, 1.8.3).
# DynamiteModule scrive nel registro da che filo cerca il modulo degli annunci. Vuole la build release e un indirizzo europeo.
#   coda-simulatore esegui --progetto WalkieTalkie --stima 3 -- scripts/prove/prova_annunci_android.sh [apk]
set -uo pipefail
cd "$(dirname "$0")/../.."
apk=${1:-Android/app/build/outputs/apk/release/app-release.apk}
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
"$adb" logcat -c; "$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
modulo() { "$adb" shell uiautomator dump /sdcard/v.xml >/dev/null 2>&1; "$adb" shell cat /sdcard/v.xml | grep -qi 'WebView'; }
visto=no; for _ in $(seq 12); do sleep 2; modulo && { visto=si; break; }; done
sleep 3; "$adb" exec-out screencap -p > "$out/modulo.png"
[ $visto = si ] && "$adb" shell input tap 540 1752
sleep 15; "$adb" exec-out screencap -p > "$out/dopo.png"
pid=$("$adb" shell pidof $app | tr -d '\r'); "$adb" logcat -d -v threadtime > "$out/registro.log"
righe=$(awk -v p="$pid" '$3 == p && /DynamiteModule/ && /gms\.ads\.dynamite/' "$out/registro.log")
principale=$(awk -v p="$pid" '$4 == p' <<< "$righe" | grep -c .); altrove=$(awk -v p="$pid" 'NF && $4 != p' <<< "$righe" | grep -c .)
anr=$(grep -c "ANR in $app" "$out/registro.log")
echo "modulo $visto, ricerca del modulo annunci: $altrove righe fuori dal filo principale, $principale sul principale, $anr blocchi, in $out"
[ $visto = si ] && [ -n "$pid" ] && [ "$altrove" -gt 0 ] && [ "$principale" = 0 ] && [ "$anr" = 0 ]
