#!/bin/bash
# La voce registrata su iPhone e Mac: due thread insieme, messaggi lunghi interi, motore fermo. Muta, sul Mac.
set -euo pipefail
cd "$(dirname "$0")/../.."
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
swiftc -suppress-warnings -parse-as-library -swift-version 5 -sanitize=thread -o "$OUT/prova" \
  scripts/prove/voce_registrata.swift Shared/RealRadio/MicTap.swift WalkieTalkie/Ponte.swift
"$OUT/prova"
