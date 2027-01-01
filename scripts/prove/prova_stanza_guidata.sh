#!/bin/bash
# creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - prova_stanza_guidata.sh
# I passi della stanza vuota e il testo dell'invito, in tutte le lingue.
#   scripts/prove/prova_stanza_guidata.sh <cartella>
set -euo pipefail
cd "$(dirname "$0")/../.."
export USCITA="$(mkdir -p "$1" && cd "$1" && pwd)"
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
app="$d/Prova.app/Contents"; mkdir -p "$app/MacOS" "$app/Resources"
xcrun swiftc -suppress-warnings -parse-as-library -default-isolation MainActor -o "$app/MacOS/Prova" scripts/prove/stanza_guidata.swift Shared/Tour/{RoomGuide,ProPerks}.swift Shared/App/HomeShop.swift \
  Shared/RealRadio/{MumbleTalk,ClosedDoors,MumbleWire,MumbleListener,LiveTypes,KiwiSDR,CitizensBand,MicTap,Panorama,LiveLinks}.swift
for l in Shared/Tour/*.lproj; do mkdir -p "$app/Resources/$(basename "$l")"; cp "$l/Tour.strings" "$app/Resources/$(basename "$l")/"; done
plutil -create xml1 "$app/Info.plist"
for v in "CFBundleIdentifier com.andreapiani.talky.prova" "CFBundleExecutable Prova" "CFBundlePackageType APPL" "CFBundleDevelopmentRegion en"; do
  plutil -insert ${v% *} -string "${v#* }" "$app/Info.plist"
done
for l in Shared/Tour/*.lproj; do l=$(basename "$l" .lproj); NOME="$l" "$app/MacOS/Prova" -AppleLanguages "($l)"; done
