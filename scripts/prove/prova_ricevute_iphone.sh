#!/bin/bash
# creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - prova_ricevute_iphone.sh
# La Talky Debug sull'iPhone vero risponde a ogni messaggio che ha avuto intero, in un frame solo e a pezzi.
#   coda-simulatore esegui --coda iphone --progetto Talky --stima 1 -- scripts/prove/prova_ricevute_iphone.sh     (UDID=<iphone>)
cd "$(dirname "$0")/../.." || exit 1
id=${UDID:-00008120-000C38A13612201E}; out=build.noindex/ricevute; mkdir -p "$out"
chiudi() { kill "$amico" 2>/dev/null; xcrun devicectl device info processes --device "$id" 2>/dev/null | awk '/Talky.app\/Talky/ {print $1}' |
  while read -r p; do xcrun devicectl device process terminate --device "$id" --pid "$p" >/dev/null 2>&1; done
  sleep 1; echo "Talky ancora aperta: $(xcrun devicectl device info processes --device "$id" 2>/dev/null | grep -c 'Talky.app/Talky')"; }
trap chiudi EXIT
xcrun devicectl device process launch --terminate-existing --device "$id" -- com.Andrea-Piani.WalkieTalkie -screenshotMode YES \
  -talky_is_radio_mode NO -isOnboardingComplete YES -AppleLanguages "(it)" >/dev/null || exit 1
sleep 3; python3 -u scripts/prove/amico_vicino.py --secondi 45 > "$out/amico.txt" 2>&1 & amico=$!
for _ in $(seq 120); do grep -q 'ricevuta: Nessuno' "$out/amico.txt" 2>/dev/null && break; sleep 0.4; done
cat "$out/amico.txt"; esito=0
for chi in Marta Luca Nessuno; do
  n=$(grep -c "ricevuta: $chi" "$out/amico.txt")
  [ "$n" = 1 ] && echo "OK  ricevuta di $chi" || { echo "NO  ricevuta di $chi: $n volte"; esito=1; }
done
exit $esito
