#!/bin/zsh
# Schermate della scheda Google Play dall'emulatore, in 18 lingue, su telefono e tablet da 7 e 10 pollici.
#
#   scripts/schermate.sh <cb|hf|radio|walkie> <phone|seven|ten> [lingue]
#
# Serve un emulatore Android 13 o successivo con la versione Debug installata e il primo avvio gia' fatto.
# La scena si apre una volta sola e si cambia lingua con l'ascolto acceso: i ricevitori sono di volontari, e
# dopo tanti collegamenti di fila non rispondono piu'. Il ricevitore dipende dal fuso orario dell'emulatore:
# per una CB viva serve un posto dove e' giorno, per esempio FUSO=America/Denver.
# Con PRO=<file> si copia prima quel talky_pro.xml, per le schermate senza pubblicita'.
set -u
A=${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb
P=com.immaginet.talky.android
QUI=${0:A:h}
scena=$1 formato=$2
lingue=(${=3:-en-US ar de-DE es-ES fr-FR id it-IT ja-JP ko-KR ms pl-PL pt-BR ru-RU th tr-TR vi zh-CN zh-TW})

case $formato in
  phone) cartella=phoneScreenshots; $A shell "wm size reset; wm density reset" ;;
  seven) cartella=sevenInchScreenshots; $A shell "wm size 1200x1920; wm density 320" ;;
  ten) cartella=tenInchScreenshots; $A shell "wm size 1600x2560; wm density 320" ;;
esac
case $scena in
  cb) n=1; link="talky://live/cb?hz=${HZ:-27205000}" ;;
  hf) n=2; link="talky://live/hf?id=${CANALE:-wwv-15}" ;;
  radio) n=3; link="talky://radio" ;;
  walkie) n=4; link="talky://walkie/channel" ;;
esac

[[ -n ${FUSO:-} ]] && $A shell cmd alarm set-timezone $FUSO
$A shell settings put global device_name Android
$A shell "settings put global sysui_demo_allowed 1; for c in exit enter 'clock -e hhmm 0941' 'battery -e level 100 -e plugged false' 'network -e wifi show -e level 4 -e fully true' 'network -e mobile hide' 'notifications -e visible false'; do am broadcast -a com.android.systemui.demo -e command \$c >/dev/null; done"
$A shell am force-stop $P
[[ -n ${PRO:-} ]] && $A shell "run-as $P sh -c 'cat > shared_prefs/talky_pro.xml'" < $PRO
$A shell am start -W -n $P/com.immaginet.talky.MainActivity -a android.intent.action.VIEW -d "'$link'" >/dev/null
print "Quando la scena e' pronta (spettro pieno, radio in onda) premi Invio."; read -r

for l in $lingue; do
  $A shell cmd locale set-app-locales $P --user 0 --locales $l
  dove=$QUI/../store/immagini/$l/$cartella; mkdir -p $dove
  for giro in 1 2 3 4 5; do
    sleep 2
    $A exec-out screencap -p > $dove/$n-$scena.png
    python3 $QUI/schermata_piena.py $dove/$n-$scena.png && break
    [[ $giro == 5 ]] && print "$l: schermata vuota, da rifare"
  done
done
