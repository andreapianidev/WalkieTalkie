#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_riascolto_android.sh
# L'ultimo messaggio ricevuto si riascolta, nell'app Android vera: arriva da amico_vicino.py, si legge il tasto, si preme.
# Serve l'APK Debug gia' compilato. Poi: coda-simulatore esegui --progetto Talky --stima 4 -- scripts/prove/prova_riascolto_android.sh
# Variabili: OUT (cartella delle foto), LUNGO=120 (un messaggio di due minuti: si riascolta e si ferma a mano).
set -euo pipefail
cd "$(dirname "$0")/../.."
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}; app=com.immaginet.talky.android
# Una porta sua: un altro emulatore gia' acceso non si tocca.
export ANDROID_SERIAL=emulator-5580; adb="$sdk/platform-tools/adb"
out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
"$sdk/emulator/emulator" -avd talky -port 5580 -no-window -no-audio -no-boot-anim -no-snapshot -read-only -memory 2048 -cores 2 > "$out/emulatore.log" 2>&1 &
trap '"$adb" emu kill >/dev/null 2>&1 || true; kill $(jobs -p) 2>/dev/null || true' EXIT
"$adb" wait-for-device
for _ in $(seq 90); do [ "$("$adb" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 2; done
"$adb" uninstall $app >/dev/null 2>&1 || true
"$adb" install -r -g Android/app/build/outputs/apk/debug/app-debug.apk | tail -1
"$adb" shell settings put global hide_error_dialogs 1
"$adb" shell "run-as $app sh -c 'mkdir -p shared_prefs; cat > shared_prefs/talky_prefs.xml'" <<< "<?xml version='1.0' encoding='utf-8' standalone='yes' ?><map><boolean name=\"has_seen_onboarding\" value=\"true\" /></map>"
"$adb" shell cmd locale set-app-locales $app --user 0 --locales fr
"$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
schermo() { "$adb" exec-out uiautomator dump /dev/tty 2>/dev/null > "$out/schermo.xml" || true; }
foto() { "$adb" exec-out screencap -p > "$out/$1.png"; }
centro() { python3 -c "import re,sys; m=re.search(re.escape(sys.argv[2])+r'\"[^>]*bounds=\"\[(\d+),(\d+)\]\[(\d+),(\d+)\]', open(sys.argv[1]).read()); a=list(map(int,m.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2)" "$out/schermo.xml" "$1"; }
uid=$("$adb" shell run-as $app id -u | tr -d '\r')
# Le novita' della versione stanno davanti la prima volta.
sleep 5; foto apertura; "$adb" shell input keyevent BACK; sleep 1
"$adb" shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null
porta=
for _ in $(seq 30); do
  porta=$("$adb" shell cat /proc/net/tcp /proc/net/tcp6 | awk -v u="$uid" '$4=="0A" && $8==u {split($2,p,":"); print p[2]; exit}')
  [ -n "$porta" ] && break; sleep 2
done
[ -n "$porta" ] || { foto senza-porta; echo "NO   il walkie non e' acceso, foto in $out"; exit 1; }
"$adb" forward tcp:41080 tcp:$((16#$porta)) >/dev/null
python3 scripts/prove/amico_vicino.py --porta 41080 --secondi $((90 + ${LUNGO:-0})) ${LUNGO:+--lungo $LUNGO} > "$out/amico.log" 2>&1 &
esito=1
# Finche' il messaggio suona dal vivo il tasto non c'e'.
[ -z "${LUNGO:-}" ] || sleep "$LUNGO"
for _ in $(seq 30); do
  schermo; grep -q 'Réécouter · Luca' "$out/schermo.xml" && { esito=0; break; }
  # I suggerimenti della prima volta coprono tutto.
  grep -q 'text="Compris"' "$out/schermo.xml" && "$adb" shell input tap $(centro Compris)
  sleep 1
done
cat "$out/amico.log"; foto pronto
[ $esito = 0 ] && echo "OK   si puo' riascoltare Luca" || { echo "NO   manca il tasto, foto in $out"; exit 1; }
read -r x y <<< "$(centro 'Réécouter · Luca')"
# Intero sopra la barra in fondo: un tasto tagliato ha un'altezza piu' piccola di quella dichiarata (40 dp).
python3 - "$out/schermo.xml" "$("$adb" shell wm density | grep -oE '[0-9]+' | tail -1)" <<'P' || esito=1
import re, sys
nodi = re.findall(r'<node[^>]*?text="([^"]*)"[^>]*?clickable="(\w+)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]', open(sys.argv[1]).read())
testo = next(n for n in nodi if n[0] == "Réécouter · Luca")
y = (int(testo[3]) + int(testo[5])) // 2
tasto = min((int(n[5]) - int(n[3]) for n in nodi if n[1] == "true" and int(n[3]) <= y <= int(n[5])), default=0)
intero = tasto * 160 / int(sys.argv[2]) >= 39
print("OK   il tasto si vede intero" if intero else f"NO   tasto tagliato: {tasto} pixel"); sys.exit(not intero)
P
"$adb" logcat -c || true
"$adb" shell input tap "$x" "$y"; foto suona
"$adb" shell dumpsys audio | grep -E "u/pid:$uid/.*state:started" | tail -1 > "$out/suona.txt" || true
[ -s "$out/suona.txt" ] && echo "OK   suona" || { echo "NO   nessun suono in corso"; esito=1; }
if [ -n "${LUNGO:-}" ]; then
  sleep 6; "$adb" shell dumpsys audio | grep -qE "u/pid:$uid/.*state:started" && echo "OK   dopo 6 s suona ancora" || { echo "NO   il messaggio lungo si e' fermato"; esito=1; }
  "$adb" shell input tap "$x" "$y"
fi
sleep 4; foto finito
"$adb" shell dumpsys audio | grep -qE "u/pid:$uid/.*state:started" && { echo "NO   non si ferma"; esito=1; } || echo "OK   finisce da solo"
"$adb" logcat -d | grep -A5 "FATAL EXCEPTION" | head -8 | grep . && esito=1
[ -n "$("$adb" shell pidof $app)" ] || { echo "NO   l'app si e' chiusa"; esito=1; }
echo "foto in $out"; exit $esito
