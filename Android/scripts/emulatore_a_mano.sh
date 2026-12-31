#!/bin/zsh
# L'emulatore 5580 con la Debug di Talky, da guidare con adb, finche' non compare build/emulatore/basta o passano 12 minuti.
# Mentre gira non deve compilare nessuno: turno anche nella coda delle compilazioni.
#   coda-simulatore esegui --coda compilazione --progetto "Talky Android" --stima 10 -- \
#     coda-simulatore esegui --progetto "Talky Android" --stima 10 -- Android/scripts/emulatore_a_mano.sh
cd "${0:A:h}/.."
sdk=$HOME/Library/Android/sdk
if pgrep -f '^[^ ]*/qemu-system' > /dev/null; then print "un emulatore e' gia' acceso"; exit 75; fi
# Si prova il codice che c'e' adesso, non la build di prima.
apk=app/build/outputs/apk/debug/app-debug.apk
if [[ ! -e $apk || -n $(find app/src/main app/build.gradle.kts -newer $apk -type f | head -1) ]]; then
  JAVA_HOME=/opt/homebrew/opt/openjdk@17 ANDROID_HOME=$sdk ./gradlew --no-daemon --max-workers=2 -q :app:assembleDebug || exit 1
fi
mkdir -p build/emulatore; rm -f build/emulatore/basta build/emulatore/pronto
$sdk/emulator/emulator -avd talky -port 5580 -read-only -no-window -gpu host -no-audio -no-boot-anim -no-snapshot-save > build/emulatore/emulatore.log 2>&1 &
adb=($sdk/platform-tools/adb -s emulator-5580)
trap '$adb emu kill > /dev/null 2>&1; sleep 3; pkill -f "qemu-system.*-port 5580"; rm -f build/emulatore/pronto' EXIT
trap 'exit 130' INT TERM
for i in {1..90}; do [[ $($adb shell getprop sys.boot_completed 2>/dev/null) == 1* ]] && break; sleep 2; done
for scale in window_animation_scale transition_animation_scale animator_duration_scale; do $adb shell settings put global $scale 0; done
# L'AVD ha gia' Talky con la firma dello Store: con -read-only la si toglie solo in questa sessione.
$adb uninstall com.immaginet.talky.android > /dev/null 2>&1
$adb install -g $apk || exit 1
touch build/emulatore/pronto
for i in {1..144}; do [[ -e build/emulatore/basta ]] && break; sleep 5; done
