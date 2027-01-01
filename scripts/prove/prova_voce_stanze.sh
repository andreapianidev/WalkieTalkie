#!/bin/bash
# creato da Andrea Piani - 22/12/26 - https://www.andreapiani.com - prova_voce_stanze.sh
# Collegamento e voce nei due sensi sul server vero delle stanze, col codice dell'app.
set -euo pipefail
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/voce_stanze.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
"$d/prova"
