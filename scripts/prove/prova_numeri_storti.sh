#!/bin/bash
# creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - prova_numeri_storti.sh
# Frequenze, messaggi e ricevitori con numeri impossibili non chiudono l'app. Gira sul Mac, senza simulatore.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); server=; trap 'kill $server 2>/dev/null; rm -rf "$d"' EXIT
swiftc -suppress-warnings -parse-as-library -o "$d/prova" scripts/prove/numeri_storti.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap,StreamTap,SoundBands,CompressedAudioStream}.swift
python3 - "$d/porta" <<'PY' &
import base64, hashlib, re, socket, sys
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen()
open(sys.argv[1], "w").write(str(s.getsockname()[1]))
vive = []
for frequenza in ("inf", "nan", "0", "1e300"):
    c, _ = s.accept(); vive.append(c)
    chiave = re.search(rb"Sec-WebSocket-Key: (\S+)", c.recv(4096), re.I)[1]
    ok = base64.b64encode(hashlib.sha1(chiave + b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest())
    c.send(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + ok + b"\r\n\r\n")
    corpo = f"MSG audio_rate={frequenza} sample_rate={frequenza}".encode()
    c.send(bytes([0x82, len(corpo)]) + corpo)
s.accept()
PY
server=$!
until [ -s "$d/porta" ]; do sleep 0.1; done
"$d/prova" "$(cat "$d/porta")"
