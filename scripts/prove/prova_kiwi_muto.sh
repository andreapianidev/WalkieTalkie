#!/bin/bash
# Prova sul Mac, senza simulatore: un ricevitore che accetta e poi tace.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); server=; trap 'kill $server 2>/dev/null; rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/kiwi_muto.swift \
  Shared/RealRadio/{KiwiSDR,LiveLinks,LiveTypes,CitizensBand,Panorama,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
python3 - "$d/porta" <<'PY' &
import base64, hashlib, re, socket, sys, time
s = socket.socket(); s.bind(("127.0.0.1", 0)); s.listen()
open(sys.argv[1], "w").write(str(s.getsockname()[1]))
c, _ = s.accept(); chiave = re.search(rb"Sec-WebSocket-Key: (\S+)", c.recv(4096), re.I)[1]
ok = base64.b64encode(hashlib.sha1(chiave + b"258EAFA5-E914-47DA-95CA-C5AB0DC85B11").digest())
c.send(b"HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " + ok + b"\r\n\r\n")
time.sleep(60)
PY
server=$!
until [ -s "$d/porta" ]; do sleep 0.1; done
"$d/prova" "$(cat "$d/porta")"
