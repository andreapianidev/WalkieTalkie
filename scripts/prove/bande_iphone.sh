#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - bande_iphone.sh
# La guida e la ricerca di una voce sull'iPhone vero, nella Talky Debug gia' installata: apre, fotografa, chiude.
# Niente XCUITest: quello chiede il codice dell'iPhone a ogni giro.
#   coda-simulatore esegui --coda iphone --progetto Talky --stima 3 -- scripts/prove/bande_iphone.sh <cartella> [cb hf poc]
# Variabili: UDID, LINGUA (it), ATTESA (secondi di ricerca, 60), SOLO=ricerca salta la guida.
set -uo pipefail
id=${UDID:-00008120-000C38A13612201E}; app=com.Andrea-Piani.WalkieTalkie; out=$1; mkdir -p "$out"; shift
lingua=${LINGUA:-it}
apri() {
  xcrun devicectl device process launch --device "$id" --terminate-existing -- $app -screenshotMode YES -talky_is_radio_mode NO \
    -AppleLanguages "($lingua)" "$@" >/dev/null 2>"$out/errore.txt" || { cat "$out/errore.txt"; exit 1; }
}
foto() { xcrun devicectl device capture screenshot --device "$id" --destination "$out/$lingua-$1.png" >/dev/null 2>&1 || echo "NO   foto $1"; }
chiudi() {
  local pid; pid=$(xcrun devicectl device info processes --device "$id" 2>/dev/null | awk '/Talky.app\/Talky/ {print $1}')
  [ -n "$pid" ] && xcrun devicectl device process terminate --device "$id" --pid "$pid" >/dev/null 2>&1
  sleep 1
  echo "Talky ancora aperta: $(xcrun devicectl device info processes --device "$id" 2>/dev/null | grep -c 'Talky.app/Talky')"
}
trap chiudi EXIT
for banda in "${@:-cb}"; do
  pagine=3; [ "$banda" = cb ] && pagine=4; [ "${SOLO:-}" = ricerca ] && pagine=0
  for ((i = 1; i <= pagine; i++)); do apri -provaBanda "$banda" -provaPagina "$i"; sleep 5; foto "$banda-guida-$i"; done
  apri -provaBanda "$banda"; sleep 6; foto "$banda-cerca"
  [ "$banda" = poc ] && continue
  for ((s = 15; s <= ${ATTESA:-60}; s += 15)); do sleep 14; foto "$banda-dopo-$s"; done
done
