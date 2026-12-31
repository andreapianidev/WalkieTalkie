#!/bin/bash
# Le ricevute dei messaggi e la parte di TALKY1 comune a iPhone e Mac.
cd "$(dirname "$0")/../.." || exit 1
dir=$(mktemp -d)
cp scripts/prove/ricevute_prove.swift "$dir/main.swift"
swiftc -o "$dir/prova" "$dir/main.swift" Shared/Walkie/*.swift WalkieTalkie/IntestazioneMultipeer.swift \
  Shared/WidgetLink/Faults.swift Shared/RealRadio/MicTap.swift || exit 1
"$dir/prova"
