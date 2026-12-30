#!/bin/bash
# Si esce da Talky con il dito ancora sul tasto: quello che si e' detto deve arrivare all'altro telefono, qui finto sul Mac.
# Prima: Talky Debug installata e "voce_da_iphone.sh compila".
#   coda-simulatore esegui --coda iphone --progetto WalkieTalkie --stima 2 -- scripts/prove/uscita_iphone.sh     (UDID=<iphone>)
cd "$(dirname "$0")/../.." || exit 1
id=${UDID:-00008120-000C38A13612201E}; out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
trap 'kill $amico 2>/dev/null; [ -n "${console:-}" ] && kill -INT $console 2>/dev/null; xcrun devicectl device info processes --device "$id" 2>/dev/null | grep "Talky.app/Talky" | grep -oE "^ *[0-9]+" |
  while read -r p; do xcrun devicectl device process terminate --device "$id" --pid "$p" >/dev/null 2>&1; done' EXIT
# Con la console attaccata iOS non addormenta l'app e il messaggio arriva sempre: si usa solo per leggere i registri (CONSOLE=1).
argomenti=(--terminate-existing --device "$id" -- com.Andrea-Piani.WalkieTalkie -screenshotMode YES -talky_is_radio_mode NO -isOnboardingComplete YES
  -hasSeenFirstRunCoach NO -talky_whats_new_seen 4.7.1 -AppleLanguages "(it)")
if [ -n "${CONSOLE:-}" ]; then
  xcrun devicectl device process launch --console --environment-variables '{"OS_ACTIVITY_DT_MODE":"YES"}' "${argomenti[@]}" > "$out/telefono.txt" 2>&1 & console=$!
else xcrun devicectl device process launch "${argomenti[@]}" > "$out/telefono.txt" 2>&1; fi
sleep 4; python3 -u scripts/prove/amico_vicino.py --secondi 90 > "$out/amico.txt" 2>&1 & amico=$!
TEST_RUNNER_GIA_APERTA=1 TEST_RUNNER_ATTESA=${ATTESA:-12} scripts/prove/voce_da_iphone.sh annulla | grep -E "PREMO|LASCIO|altra app|failed" | cut -c1-120
sleep 3; grep -E "ricevuto|chiusa" "$out/amico.txt"
grep -iE "trasmissione audio|Messaggio audio|Cross-platform|riprend|background" "$out/telefono.txt" | cut -c12-23,60-200 | tail -14
grep -q ricevuto "$out/amico.txt" && echo "OK   il messaggio e' arrivato" || { echo "NO   il messaggio si e' perso"; exit 1; }
