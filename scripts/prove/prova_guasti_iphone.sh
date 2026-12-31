#!/bin/bash
# Una radio rotta e una muta sull'iPhone vero, nella Talky Debug gia' installata: il registro deve dire il guasto.
#   coda-simulatore esegui --coda iphone --progetto Talky --stima 2 -- scripts/prove/prova_guasti_iphone.sh
cd "$(dirname "$0")" || exit 1
id=${UDID:-00008120-000C38A13612201E}; app=com.Andrea-Piani.WalkieTalkie; ip=$(ipconfig getifaddr en0); out=../../build.noindex/guasti; mkdir -p "$out"; esito=0
# Accetta e non risponde mai: in https, perche' Talky rifiuta gli indirizzi non cifrati.
python3 -c 'import socket, time
s = socket.create_server(("", 8899)); aperte = []
while True: aperte.append(s.accept())' & server=$!
chiudi() {
  kill $server 2>/dev/null
  local pid; pid=$(xcrun devicectl device info processes --device "$id" 2>/dev/null | awk '/Talky.app\/Talky/ {print $1}')
  [ -n "$pid" ] && xcrun devicectl device process terminate --device "$id" --pid "$pid" >/dev/null 2>&1
  sleep 1; echo "Talky ancora aperta: $(xcrun devicectl device info processes --device "$id" 2>/dev/null | grep -c 'Talky.app/Talky')"
}
trap chiudi EXIT
prova() {
  xcrun devicectl device process launch --console --terminate-existing --device "$id" -e '{"OS_ACTIVITY_DT_MODE":"enable"}' -- $app \
    -screenshotMode YES -talky_is_radio_mode YES -provaGuasto "$2" >"$out/$1.txt" 2>&1 & local console=$!
  for ((s = 0; s < $4; s++)); do grep -q "$3: Prova" "$out/$1.txt" && break; sleep 1; done
  kill $console 2>/dev/null
  if grep -q "$3: Prova" "$out/$1.txt"; then echo "OK  /$1 dopo ${s}s: $(grep -m1 -o "$3.*" "$out/$1.txt")"
  else echo "NO  /$1: atteso $3"; grep -iE 'fault|error|prova' "$out/$1.txt" | tail -5; esito=1; fi
  # Fino alla 4.7.2 iOS rifiutava la sessione audio della radio a ogni ascolto.
  grep -q 'Radio audio session attivata' "$out/$1.txt" && echo "OK  audio della radio accettato da iOS" || { echo "NO  audio della radio rifiutato"; esito=1; }
}
prova rotta https://www.andreapiani.com/radio-che-non-esiste.mp3 fault_radio_failed 20
prova muta "https://$ip:8899/muta" fault_radio_silent 60
exit $esito
