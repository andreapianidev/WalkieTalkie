#!/bin/bash
# creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - prova_altoparlante_polso.sh
# L'altoparlante del Watch se una telefonata o le cuffie fermano il motore audio. Muta, sul Mac, senza orologio.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
cat "${1:-TalkyWatch/WristTalk.swift}" scripts/prove/altoparlante_polso.swift > "$d/polso.swift"
swiftc -suppress-warnings -parse-as-library -swift-version 5 -o "$d/prova" "$d/polso.swift" Shared/WidgetLink/{WristVoice,Faults}.swift
"$d/prova"
