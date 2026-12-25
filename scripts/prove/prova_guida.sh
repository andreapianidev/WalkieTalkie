#!/bin/bash
# creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - prova_guida.sh
# Passi e controlli della guida al primo collegamento, senza telefono.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/guida_prove.swift WalkieTalkie/Pairing/PairingSteps.swift
"$d/prova"
