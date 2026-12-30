#!/bin/bash
# creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - prova_streamtap.sh
# Spegnere lo spettro di una radio HLS non chiude l'app: su iPhone 4.3.4 "Task created in a session that has been
# invalidated" (Crashlytics 5f9e86a0). Gira sul Mac, con una playlist finta in locale.
# Uso: scripts/prove/prova_streamtap.sh [StreamTap.swift]
set -euo pipefail
cd "$(dirname "$0")/../.."
tap=${1:-Shared/RealRadio/StreamTap.swift}
uscita=$(mktemp -d)
server=
trap '[ -z "$server" ] || kill $server 2>/dev/null; rm -rf "$uscita"' EXIT
mkdir "$uscita/www"
printf '#EXTM3U\n#EXT-X-TARGETDURATION:2\n#EXTINF:2,\na.aac\n#EXTINF:2,\nb.aac\n' > "$uscita/www/radio.m3u8"
head -c 20000 /dev/zero > "$uscita/www/a.aac"
cp "$uscita/www/a.aac" "$uscita/www/b.aac"
cp scripts/prove/streamtap_prove.swift "$uscita/main.swift"
cp "$tap" "$uscita/StreamTap.swift"
xcrun swiftc -suppress-warnings -o "$uscita/prova" "$uscita/StreamTap.swift" \
  Shared/RealRadio/{SoundBands,CompressedAudioStream}.swift "$uscita/main.swift"
porta=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
python3 -m http.server "$porta" --bind 127.0.0.1 --directory "$uscita/www" >/dev/null 2>&1 & server=$!
for _ in $(seq 50); do curl -so /dev/null "http://127.0.0.1:$porta/radio.m3u8" && break; sleep 0.1; done
"$uscita/prova" "http://127.0.0.1:$porta/radio.m3u8"
