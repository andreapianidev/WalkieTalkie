#!/bin/bash
# Microfono a frequenza diversa da 48 kHz: niente chiusura e voce alla velocita' giusta. Gira sul Mac.
cd "$(dirname "$0")/../.." || exit 1
dir=$(mktemp -d); trap 'rm -rf "$dir"' EXIT
cp scripts/prove/microfono.swift "$dir/main.swift"
swiftc -o "$dir/prova" "$dir/main.swift" Shared/RealRadio/MicTap.swift || exit 1
{ "$dir/prova" rotto >/dev/null 2>"$dir/err"; } 2>/dev/null
grep -oE "reason: '[^']+'" "$dir/err" | sed 's/^/col difetto di prima muore, /'
"$dir/prova"
