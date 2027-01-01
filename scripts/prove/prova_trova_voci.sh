#!/bin/bash
# creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - prova_trova_voci.sh
# "Senti chi parla" sull'aria vera, col codice dell'app, poi Whisper dice se sono persone.
#   prova_trova_voci.sh <cartella> [zona ...]
set -euo pipefail
cd "$(dirname "$0")/../.."
out=$1; mkdir -p "$out"; rm -f "$out"/*.wav
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/trova_voci.swift \
  Shared/RealRadio/{VoiceHunt,VoiceFinder,KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
"$d/prova" "$@"
m=~/.local/share/whisper-models
[ -f "$m/ggml-large-v3-turbo.bin" ] || exit 0
for f in "$out"/*.wav; do
  ffmpeg -v error -y -i "$f" -ar 16000 "$d/v.wav"
  echo "== $(basename "$f")"
  whisper-cli -m "$m/ggml-large-v3-turbo.bin" -l auto --vad -vm "$m/ggml-silero-v5.1.2.bin" -f "$d/v.wav" -np 2>/dev/null | grep '^\[' | head -6 || true
done
