#!/bin/bash
# creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - prova_voce_polso.sh
# La voce dell'Apple Watch in una stanza del server vero, andata e ritorno, col codice dell'app.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/voce_polso.swift Shared/WidgetLink/WristVoice.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap,RelayedMic}.swift
"$d/prova"
