#!/bin/bash
# Quale radio parte la prima volta, Paese per Paese. Sul Mac, senza simulatore.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -enable-bare-slash-regex -parse-as-library -o "$d/prova" scripts/prove/prima_stazione.swift Shared/RealRadio/FirstStation.swift
"$d/prova" WalkieTalkie/RadioManager.swift macTalky/Core/RadioManager.swift
