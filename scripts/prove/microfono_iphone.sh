#!/bin/bash
# Quanto ci mette il microfono dell'iPhone vero ad aprirsi da quando si preme Parla: quello che si dice prima si perde.
# Prima: Talky Debug installata e "voce_da_iphone.sh compila".
#   coda-simulatore esegui --coda iphone --progetto WalkieTalkie --stima 2 -- scripts/prove/microfono_iphone.sh     (UDID=<iphone>)
cd "$(dirname "$0")/../.." || exit 1
id=${UDID:-00008120-000C38A13612201E}; out=${OUT:-$(mktemp -d)}; mkdir -p "$out"
trap 'kill -INT $console 2>/dev/null; xcrun devicectl device info processes --device "$id" 2>/dev/null | grep "Talky.app/Talky" | grep -oE "^ *[0-9]+" |
  while read -r p; do xcrun devicectl device process terminate --device "$id" --pid "$p" >/dev/null 2>&1; done' EXIT
xcrun devicectl device process launch --console --environment-variables '{"OS_ACTIVITY_DT_MODE":"YES"}' --terminate-existing --device "$id" -- \
  com.Andrea-Piani.WalkieTalkie -screenshotMode YES -talky_is_radio_mode NO -isOnboardingComplete YES -hasSeenFirstRunCoach NO \
  -talky_whats_new_seen 4.7.1 -AppleLanguages "(it)" > "$out/telefono.txt" 2>&1 & console=$!
sleep 4
TEST_RUNNER_GIA_APERTA=1 PREMI=${PREMI:-10} OUT="$out/voce" scripts/prove/voce_iphone_mac.sh | grep -E "s di voce|error|PREMO|LASCIO"
grep -iE "trasmissione audio|sistema audio|audio attivata|Messaggio audio" "$out/telefono.txt" | cut -c12-23,60-200
