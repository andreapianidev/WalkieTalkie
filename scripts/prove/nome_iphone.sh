#!/bin/bash
# Due messaggi arrivati insieme sull'iPhone vero: finche' suona il primo si legge Marta, poi Luca, poi nessuno. Tre foto da guardare.
#   coda-simulatore esegui --coda iphone --progetto WalkieTalkie --stima 2 -- scripts/prove/nome_iphone.sh <cartella>     (UDID=<iphone>)
cd "$(dirname "$0")/../.." || exit 1
id=${UDID:-00008120-000C38A13612201E}; out=$1; mkdir -p "$out"
foto() { xcrun devicectl device capture screenshot --device "$id" --destination "$out/$1.png" >/dev/null 2>&1 || echo "NO   foto $1"; }
chiudi() { kill "$amico" 2>/dev/null; xcrun devicectl device info processes --device "$id" 2>/dev/null | awk '/Talky.app\/Talky/ {print $1}' |
  while read -r p; do xcrun devicectl device process terminate --device "$id" --pid "$p" >/dev/null 2>&1; done
  sleep 1; echo "Talky ancora aperta: $(xcrun devicectl device info processes --device "$id" 2>/dev/null | grep -c 'Talky.app/Talky')"; }
trap chiudi EXIT
xcrun devicectl device process launch --terminate-existing --device "$id" -- com.Andrea-Piani.WalkieTalkie -screenshotMode YES -talky_is_radio_mode NO \
  -isOnboardingComplete YES -AppleLanguages "(it)" >/dev/null || exit 1
sleep 3; python3 -u scripts/prove/amico_vicino.py --insieme --secondi 60 > "$out/amico.txt" 2>&1 & amico=$!
for _ in $(seq 100); do grep -q 'mandato: Luca' "$out/amico.txt" 2>/dev/null && break; sleep 0.3; done
grep -q 'mandato: Luca' "$out/amico.txt" || { echo "NO   non collegato"; exit 1; }
inizio=$(date +%s); sleep 3; foto 1-marta; while [ $(($(date +%s) - inizio)) -lt 13 ]; do sleep 0.2; done; foto 2-luca
while [ $(($(date +%s) - inizio)) -lt 25 ]; do sleep 0.2; done; foto 3-nessuno
