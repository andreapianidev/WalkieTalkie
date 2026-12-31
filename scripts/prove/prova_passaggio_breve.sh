#!/bin/bash
# Un passaggio piu' corto del cuscino di LivePlayer si sente lo stesso. Muta, sul Mac, pochi secondi.
# prova_passaggio_breve.sh [LivePlayer.swift]
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
cat "${1:-Shared/RealRadio/LivePlayer.swift}" scripts/prove/passaggio_breve.swift > "$OUT/player.swift"
printf 'struct PCMChunk: Sendable { var samples: [Float]; var sampleRate: Double }\n' > "$OUT/chunk.swift"
swiftc -parse-as-library -swift-version 5 "$OUT/player.swift" "$OUT/chunk.swift" Shared/RealRadio/MicTap.swift Shared/WidgetLink/Faults.swift -o "$OUT/prova"
"$OUT/prova"
