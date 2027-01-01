#!/bin/bash
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - prova_guida_bande.sh
# Le pagine della guida a HF, CB e POC e gli stati della ricerca, disegnati sul Mac.
#   scripts/prove/prova_guida_bande.sh <cartella> [lingue...]      (predefinita: it)
# Variabili: MISURA (393x780; 375x640 per SE), SCURO=1, SCENE=1 (ogni scena in sei momenti).
set -euo pipefail
cd "$(dirname "$0")/../.."
export USCITA="$(mkdir -p "$1" && cd "$1" && pwd)" MISURA="${MISURA:-393x780}"
shift
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
app="$d/Prova.app/Contents"; mkdir -p "$app/MacOS" "$app/Resources"
# La pagina iniziale e' privata nell'app: qui si sceglie quale disegnare.
sed 's/@State private var index = 0/@State var index = 0/' Shared/Tour/BandGuide.swift > "$d/BandGuide.swift"
xcrun swiftc -suppress-warnings -parse-as-library -o "$app/MacOS/Prova" "$d/BandGuide.swift" Shared/Tour/BandStage.swift \
  scripts/prove/guida_bande.swift Shared/RealRadio/{LiveTypes,CitizensBand,VoiceFinder,Panorama,KiwiSDR,LiveLinks,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
for l in Shared/Tour/*.lproj; do
  mkdir -p "$app/Resources/$(basename "$l")"; cp "$l/Tour.strings" "$app/Resources/$(basename "$l")/"
done
plutil -create xml1 "$app/Info.plist"
for v in "CFBundleIdentifier com.andreapiani.talky.prova" "CFBundleExecutable Prova" "CFBundlePackageType APPL" "CFBundleDevelopmentRegion en"; do
  plutil -insert ${v% *} -string "${v#* }" "$app/Info.plist"
done
for l in ${@:-it}; do NOME="$l" "$app/MacOS/Prova" -AppleLanguages "($l)" -AppleLocale "$l" & done; wait
