#!/bin/bash
# Le pagine dell'onboarding e il paywall dell'iPhone, disegnati sul Mac nelle
# lingue date, con l'altezza di ognuna rispetto allo spazio che ha. Senza
# simulatore e senza finestre visibili.
#   scripts/prove/prova_onboarding.sh <cartella> [lingue...]      (predefinite: en it de ru ja ar)
# Variabili: MISURA (393x852, iPhone 15; 375x667 per SE), SCURO=1.
set -euo pipefail
cd "$(dirname "$0")/../.."
export USCITA="$(mkdir -p "$1" && cd "$1" && pwd)" MISURA="${MISURA:-393x852}"
shift
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
app="$d/Prova.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
# Gli stili di testo del Mac sono piu' piccoli: si mettono i corpi dell'iPhone,
# altrimenti l'altezza misurata sarebbe falsa.
corpi='s/\.font\(\.largeTitle/.font(.system(size: 34)/; s/\.font\(\.title3/.font(.system(size: 20)/; s/\.font\(\.title2/.font(.system(size: 22)/; s/\.font\(\.title/.font(.system(size: 28)/
s/\.font\(\.body/.font(.system(size: 17)/; s/\.font\(\.headline/.font(.system(size: 17, weight: .semibold)/; s/\.font\(\.subheadline/.font(.system(size: 15)/
s/\.font\(\.footnote/.font(.system(size: 13)/; s/\.font\(\.caption/.font(.system(size: 12)/'
adatta() { sed -E -e "$corpi" -e 's/Color\("/tinta("/g; s/^private (struct|extension)/\1/; /^import (FirebaseAnalytics|StoreKit|AVFoundation)$/d'; }
{ echo 'import SwiftUI'; echo 'import Combine'
  sed -n '/^\/\/ MARK: - Il ponte/,/^\/\/ MARK: - Permesso del microfono/p' WalkieTalkie/OnboardingView.swift
  sed -n '/^enum OnboardingStartPath/,/^}/p' WalkieTalkie/OnboardingView.swift; } | adatta > "$d/Pagine.swift"
adatta < WalkieTalkie/IAP/PaywallView.swift > "$d/Paywall.swift"
xcrun swiftc -suppress-warnings -parse-as-library -default-isolation MainActor -o "$app/MacOS/Prova" "$d/Pagine.swift" "$d/Paywall.swift" \
  scripts/prove/onboarding_schermate.swift WalkieTalkie/OnboardingStrings.swift \
  Shared/App/{IAPProducts,HomeShop}.swift WalkieTalkie/IAP/PianiPaywall.swift Shared/Tour/{PaywallFocus,TuningStage,BridgeStage,FamilyStage,ProPerks,Spaziatura,LegalPage}.swift \
  Shared/RealRadio/{VoicePage,PanoramaView,Panorama,LiveTypes,KiwiSDR,LiveLinks,CitizensBand,MumbleWire,MumbleListener,MumbleTalk,ClosedDoors,MicTap}.swift
for l in WalkieTalkie/*.lproj; do
  mkdir -p "$app/Resources/$(basename "$l")"
  cp "$l/Localizable.strings" "Shared/Tour/$(basename "$l")/Tour.strings" "$app/Resources/$(basename "$l")/" 2>/dev/null || true
done
plutil -create xml1 "$app/Info.plist"
for v in "CFBundleIdentifier com.andreapiani.talky.prova" "CFBundleExecutable Prova" "CFBundlePackageType APPL" "CFBundleDevelopmentRegion en"; do
  plutil -insert ${v% *} -string "${v#* }" "$app/Info.plist"
done
for lingua in "${@:-en it de ru ja ar}"; do for l in $lingua; do
  for fase in ferma cerca voce meteo rotto; do
    FASE="$fase" NOME="$l" "$app/MacOS/Prova" -AppleLanguages "($l)" -AppleLocale "$l"
  done
done; done
