#!/bin/bash
# La radio messa in pausa da tendina, cuffie o auto (comando di sistema, non il tasto dell'app).
# Fino alla 1.5 (26) l'app si chiudeva ogni volta: pause() richiamava se stesso.
# Vuole un solo dispositivo adb, con l'onboarding di Talky gia' fatto. Esce con 1 se l'app muore.
adb=${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}; app=com.immaginet.talky.android

stato() { $adb shell dumpsys media_session | tr -d '\r' | grep -A12 "package=$app" | grep -oE 'state=(PlaybackState \{state=)?[A-Z]+\([0-9]\)' | head -1; }
aspetta() { for _ in $(seq 12); do stato | grep -q "$1" && return 0; sleep 1.5; done; return 1; }

$adb shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null; sleep 4
prima=$($adb shell pidof $app | tr -d '\r'); $adb logcat -c
$adb shell cmd media_session dispatch play; aspetta PLAYING || { echo "FALLITO la radio non parte: $(stato)"; exit 1; }
echo "OK      suona"
for giro in 1 2 3; do
    $adb shell cmd media_session dispatch pause; sleep 3
    if [ "$($adb shell pidof $app | tr -d '\r')" != "$prima" ] || $adb logcat -d -s AndroidRuntime:E | grep -q StackOverflow; then
        echo "FALLITO pausa $giro: l'app si e' chiusa"; $adb logcat -d -s AndroidRuntime:E | grep -m1 Error; exit 1
    fi
    stato | grep -q PLAYING && { echo "FALLITO pausa $giro: suona ancora"; exit 1; }
    $adb shell cmd media_session dispatch play; aspetta PLAYING || { echo "FALLITO ripresa $giro: $(stato)"; exit 1; }
    echo "OK      pausa e ripresa $giro"
done
