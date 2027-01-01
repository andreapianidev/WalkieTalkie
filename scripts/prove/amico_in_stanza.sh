#!/bin/bash
# creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - amico_in_stanza.sh
# Uso: scripts/prove/amico_in_stanza.sh [codice] [secondi di attesa] [secondi di voce]
set -euo pipefail
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/amico_in_stanza.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
"$d/prova" "$@"
