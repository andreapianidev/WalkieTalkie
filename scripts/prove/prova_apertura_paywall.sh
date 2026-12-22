#!/bin/bash
# Il paywall si apre con il trigger richiesto. Sul Mac, senza simulatore.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
swiftc -parse-as-library -o "$d/prova" scripts/prove/apertura_paywall.swift WalkieTalkie/IAP/PaywallOpening.swift
"$d/prova"
