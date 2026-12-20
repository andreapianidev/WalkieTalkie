#!/bin/bash
#creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - prova_tentativi.sh
# Prove delle regole di collegamento fra telefoni, dell'offerta a chi ha spento
# il rinnovo e dei piani del paywall a catalogo parziale, piu' la ricerca Multipeer da capo. Compila i tipi puri dell'app insieme alle prove e le esegue sul
# Mac: Multipeer e StoreKit non servono, il simulatore nemmeno.
#   scripts/prove/prova_tentativi.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
uscita=$(mktemp -d)
trap 'rm -rf "$uscita"' EXIT

# Il codice in cima al file si esegue solo da un main.swift.
cp scripts/prove/tentativi_prove.swift "$uscita/main.swift"
xcrun swiftc -O -o "$uscita/tentativi" \
  WalkieTalkie/Pairing/Tentativi.swift \
  "$uscita/main.swift"
"$uscita/tentativi"

mkdir "$uscita/resta"
cp scripts/prove/resta_prove.swift "$uscita/resta/main.swift"
xcrun swiftc -O -o "$uscita/resta/prove" \
  Shared/Tour/RestaRegole.swift \
  "$uscita/resta/main.swift"
"$uscita/resta/prove"

mkdir "$uscita/paywall"
cp scripts/prove/paywall_prove.swift "$uscita/paywall/main.swift"
xcrun swiftc -O -o "$uscita/paywall/prove" \
  WalkieTalkie/IAP/IAPProducts.swift WalkieTalkie/IAP/PianiPaywall.swift \
  "$uscita/paywall/main.swift"
"$uscita/paywall/prove"

# Ricerca da capo e invito dopo il cambio di browser, con MultipeerConnectivity
# vero sul Mac (scripts/prove/mc_riavvio.swift). Serve Rete locale attiva.
mkdir "$uscita/mc"
xcrun swiftc -suppress-warnings -o "$uscita/mc/riavvio" scripts/prove/mc_riavvio.swift
"$uscita/mc/riavvio" riavvii
"$uscita/mc/riavvio" invito
