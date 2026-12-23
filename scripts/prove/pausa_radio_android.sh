#!/bin/bash
# La radio messa in pausa da tendina, cuffie o auto (comando di sistema, non il tasto dell'app).
# Fino alla 1.5 (26) l'app si chiudeva ogni volta: pause() richiamava se stesso.
# Vuole un solo dispositivo adb, con l'onboarding di Talky gia' fatto. PLAY="x y" se la radio non e' mai partita. Esce con 1 se l'app muore.
adb=${ADB:-$HOME/Library/Android/sdk/platform-tools/adb}; app=com.immaginet.talky.android

# 3 e' "suona", in tutte le versioni: Android 10 scrive state=3, i piu' nuovi state=PLAYING(3).
stato() { $adb shell dumpsys media_session | tr -d '\r' | grep -A14 "package=$app" | grep -oE '\{state=[A-Z]*\(?[0-9]+' | grep -oE '[0-9]+$' | head -1; }
aspetta() { for _ in $(seq 12); do [ "$(stato)" = "$1" ] && return 0; sleep 1.5; done; return 1; }

$adb shell am start -W -n $app/com.immaginet.talky.MainActivity >/dev/null; sleep 4
prima=$($adb shell pidof $app | tr -d '\r'); $adb logcat -c
$adb shell input keyevent KEYCODE_MEDIA_PLAY
# Al primo avvio non c'e' ancora una sessione da comandare: si preme Play nell'app.
aspetta 3 || { [ -n "$PLAY" ] && $adb shell input tap $PLAY; aspetta 3; } || { echo "FALLITO la radio non parte: $(stato)"; exit 1; }
echo "OK      suona"
for giro in 1 2 3; do
    $adb shell input keyevent KEYCODE_MEDIA_PAUSE; sleep 3
    if [ "$($adb shell pidof $app | tr -d '\r')" != "$prima" ] || $adb logcat -d -s AndroidRuntime:E | grep -q StackOverflow; then
        echo "FALLITO pausa $giro: l'app si e' chiusa"; $adb logcat -d -s AndroidRuntime:E | grep -m1 Error; exit 1
    fi
    [ "$(stato)" = 3 ] && { echo "FALLITO pausa $giro: suona ancora"; exit 1; }
    $adb shell input keyevent KEYCODE_MEDIA_PLAY; aspetta 3 || { echo "FALLITO ripresa $giro: $(stato)"; exit 1; }
    echo "OK      pausa e ripresa $giro"
done
