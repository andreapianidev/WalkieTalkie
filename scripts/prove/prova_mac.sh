#!/bin/bash
# Onboarding, pagina Pro e walkie del Mac disegnati fuori schermo nelle lingue
# date, piu' la radio vera a volume zero: prima stazione, "un'altra", prova delle
# stazioni Pro fino alla fine dei minuti. Nessuna finestra visibile.
#   scripts/prove/prova_mac.sh <cartella> [lingue...]      (predefinite: it)
# SOLO=stanza disegna solo una stanza privata appena aperta, SOLO=messaggi quelli scritti fra due persone,
# SOLO=lungo riceve e manda due minuti di voce (con amico_vicino.py --lungo 120 acceso),
# SOLO=negozio guarda che sullo Store cinese non ci siano stanze ne' POC e che altrove non cambi niente,
# SOLO=cb cerca una voce sulla CB dai ricevitori veri,
# SOLO=ripresa toglie la rete per 15 secondi e guarda che si rientri nella stanza da soli.
set -euo pipefail
cd "$(dirname "$0")/../.."
export USCITA="$(mkdir -p "$1" && cd "$1" && pwd)"
shift
d=$(mktemp -d); trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$d"' EXIT
app="$d/ProvaMac.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" "$d/src"
# Lo scaffale dei widget dell'app vera non si tocca; i prodotti sono finti e Firebase, spento in DEBUG, non serve.
for f in $(find macTalky Shared/App Shared/Walkie Shared/RealRadio Shared/Place Shared/Tour Shared/WidgetLink -name '*.swift'); do
  sed -E -e 's/^@main$//' -e '/^import Firebase/d' -e 's/@State private var page = 0$/@State var page = 0/' -e 's/"group\.com\.Andrea-Piani\.WalkieTalkie"/"prova.talky.mac"/' "$f" > "$d/src/$(basename "$f")"
done
sed -E -i '' -e 's/: Product\?/: FakeProduct?/; s/_ product: Product/_ product: FakeProduct/; s/var iap: IAPManager/var iap: FakeIAP/' "$d/src/PaywallView.swift"
if [ "${SOLO:-}" = ripresa ]; then
  export SPENTO="$d/spento"
  read -r host porta < <(sed -nE 's/.*static let server = MumbleServer.*host: "([^"]+)", port: ([0-9]+).*/\1 \2/p' Shared/RealRadio/MumbleTalk.swift)
  python3 scripts/prove/rete_che_cade.py 64799 "$host" "$porta" "$SPENTO" &
  sed -E -i '' "/static let server = MumbleServer/s/host: \"[^\"]+\", port: [0-9]+/host: \"127.0.0.1\", port: 64799/" "$d/src/MumbleTalk.swift"
fi
xcrun swiftc -suppress-warnings -parse-as-library -swift-version 5 -default-isolation MainActor -D DEBUG \
  -enable-bare-slash-regex -enable-upcoming-feature NonisolatedNonsendingByDefault -enable-upcoming-feature InferIsolatedConformances \
  -target arm64-apple-macos26.0 -module-name macTalky -o "$app/MacOS/Prova" "$d"/src/*.swift scripts/prove/mac_schermate.swift
for l in Shared/Tour/*.lproj; do
  mkdir -p "$app/Resources/$(basename "$l")"
  cp "$l/Tour.strings" "$app/Resources/$(basename "$l")/"
done
cp Shared/Place/TimeZoneSpots.txt "$app/Resources/"
plutil -create xml1 "$app/Info.plist"
for v in "CFBundleIdentifier com.andreapiani.talky.provamac" "CFBundleExecutable Prova" "CFBundlePackageType APPL" "CFBundleDevelopmentRegion en"; do
  plutil -insert ${v% *} -string "${v#* }" "$app/Info.plist"
done
plutil -insert NSAppTransportSecurity -json '{"NSAllowsArbitraryLoads":true}' "$app/Info.plist"
for l in "${@:-it}"; do
  defaults delete com.andreapiani.talky.provamac 2>/dev/null || true
  NOME="$l" "$app/MacOS/Prova" -AppleLanguages "($l)" 2>/dev/null
done
defaults delete com.andreapiani.talky.provamac 2>/dev/null || true
