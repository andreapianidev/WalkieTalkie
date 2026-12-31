#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_ultima_voce.sh
# Il riascolto dell'ultimo messaggio, con silenzio al posto della voce. Pochi secondi, sul Mac.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
cp scripts/prove/ultima_voce.swift "$d/main.swift"
xcrun swiftc -suppress-warnings -o "$d/prova" Shared/WidgetLink/Faults.swift Shared/Tour/LastVoice.swift "$d/main.swift"
"$d/prova"
