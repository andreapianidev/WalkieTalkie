#!/bin/bash
# Il Mac riceve un messaggio lungo mandato tutto insieme, come fa un iPhone, e lo suona fino in fondo. Nessuna finestra, solo silenzio.
# Fino alla 4.7.1 si fermava a meta': 21 secondi su 30.      scripts/prove/prova_mac_lungo.sh [secondi]
cd "$(dirname "$0")/../.." || exit 1
n=${1:-30}; d=$(mktemp -d)
python3 scripts/prove/amico_vicino.py --lungo "$n" --secondi 400 > "$d/amico.txt" 2>&1 & amico=$!
trap 'kill $amico 2>/dev/null; rm -rf "$d"' EXIT
LUNGO=$n SOLO=lungo scripts/prove/prova_mac.sh "$d/foto" it 2>&1 | tee "$d/esito.txt" | grep -E '^(OK|NO)|error:'
grep -q '^OK.*suonato' "$d/esito.txt" && ! grep -q '^NO' "$d/esito.txt"
