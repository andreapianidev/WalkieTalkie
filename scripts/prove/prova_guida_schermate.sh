#!/bin/bash
# creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - prova_guida_schermate.sh
# Tutti gli stati della guida al primo collegamento, disegnati sul Mac.
#   scripts/prove/prova_guida_schermate.sh <cartella> [lingue...]      (predefinita: it)
# Variabili: MISURA (393x852, iPhone 15; 375x667 per SE), SCURO=1.
set -euo pipefail
cd "$(dirname "$0")/../.."
export USCITA="$(mkdir -p "$1" && cd "$1" && pwd)" MISURA="${MISURA:-393x852}"
shift
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
app="$d/Prova.app/Contents"; mkdir -p "$app/MacOS" "$app/Resources"
corpi=$(sed -n "/^corpi='/,/'\$/p" scripts/prove/prova_onboarding.sh); eval "$corpi"
adatta() { sed -E -e "$corpi" -e 's/Color\("/tinta("/g; s/^private (struct|extension)/\1/; /^import (FirebaseAnalytics|StoreKit|AVFoundation)$/d'; }
{ echo 'import SwiftUI'; sed -n '/^struct PhonesTalking/,/^}/p' WalkieTalkie/OnboardingView.swift; } | adatta > "$d/Telefoni.swift"
adatta < WalkieTalkie/Pairing/PairingTroubleCard.swift > "$d/Card.swift"
# Gli @State privati partono dallo stato da disegnare.
adatta < WalkieTalkie/Pairing/PairingGuide.swift | sed -E 's/(var otherIsReady = )false/\1Inizio.pronto/; s/(var hasSpoken = )false/\1Inizio.parlato/
s/(var hasHeard = )false/\1Inizio.sentito/; s/(var searchingSince = Date\()\)/\1timeIntervalSinceNow: -Inizio.cercaDa)/' > "$d/Guida.swift"
xcrun swiftc -suppress-warnings -parse-as-library -default-isolation MainActor -o "$app/MacOS/Prova" "$d"/*.swift scripts/prove/guida_schermate.swift \
  WalkieTalkie/OnboardingStrings.swift WalkieTalkie/Pairing/{PairingSteps,Tentativi}.swift Shared/RealRadio/HoldToTalk.swift Shared/Tour/TuningStage.swift Shared/Tour/ProPerks.swift Shared/App/HomeShop.swift
for l in WalkieTalkie/*.lproj; do
  mkdir -p "$app/Resources/$(basename "$l")"
  cp "$l/Localizable.strings" "Shared/Tour/$(basename "$l")/Tour.strings" "$app/Resources/$(basename "$l")/" 2>/dev/null || true
done
plutil -create xml1 "$app/Info.plist"
for v in "CFBundleIdentifier com.andreapiani.talky.prova" "CFBundleExecutable Prova" "CFBundlePackageType APPL" "CFBundleDevelopmentRegion en"; do
  plutil -insert ${v% *} -string "${v#* }" "$app/Info.plist"
done
for l in ${@:-it}; do NOME="$l" "$app/MacOS/Prova" -AppleLanguages "($l)" -AppleLocale "$l" & done; wait
