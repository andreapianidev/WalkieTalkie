#!/bin/bash
# Talky parte da solo nella lingua del telefono e del Mac, in ognuna delle 18
# lingue. Si rilancia prima di ogni invio allo Store; esce con 1 se qualcosa
# non va.
#
#   1. tabelle di testi complete e coerenti (iPhone, Mac, Watch, widget);
#   2. sul Mac, ogni lingua di sistema sceglie la sua tabella e non l'inglese;
#   3. l'app vera nel simulatore, avviata in ogni lingua con -AppleLanguages:
#      schermata salvata e titolo della prima pagina letto con Vision.
#
# Uso:
#   scripts/prove/prova_lingue.sh                 tutto (compila l'app se manca)
#   scripts/prove/prova_lingue.sh --senza-simulatore
# Variabili:
#   AVVOLGI   comando da mettere davanti al passo del simulatore (per esempio
#             lo script dei turni quando piu' sessioni usano lo stesso Mac)
#   USCITA    cartella delle schermate (predefinita: una cartella temporanea)

set -u
cd "$(dirname "$0")/../.."
QUI="scripts/prove"
BUNDLE="com.Andrea-Piani.WalkieTalkie"
NOME_SIM="Talky prove"
LINGUE="en it de es fr ja ko ms pt-BR th tr vi zh-Hans zh-Hant id pl ru ar"
esito=0

locale_di() {
    case "$1" in
        en) echo en_US ;; ja) echo ja_JP ;; ko) echo ko_KR ;; ms) echo ms_MY ;;
        pt-BR) echo pt_BR ;; vi) echo vi_VN ;; zh-Hans) echo zh_CN ;; zh-Hant) echo zh_TW ;;
        id) echo id_ID ;; ar) echo ar_SA ;; *) echo "${1}_$(echo "$1" | tr '[:lower:]' '[:upper:]')" ;;
    esac
}

if [ "${1:-}" = "--solo-simulatore" ]; then
    # Questo pezzo gira dentro AVVOLGI: accende il simulatore, fa le schermate
    # e lo spegne, senza nient'altro in mezzo.
    app="$2"; uscita="$3"; lettore="$4"
    udid=$(xcrun simctl list devices -j | python3 -c "
import json, sys
for l in json.load(sys.stdin)['devices'].values():
    for d in l:
        if d['name'] == '$NOME_SIM' and d['isAvailable']: print(d['udid']); sys.exit()")
    if [ -z "$udid" ]; then
        # Il runtime piu' nuovo non sempre ha l'iPhone normale (27.1 beta ha
        # solo il pieghevole): si prova dal piu' recente all'indietro.
        for runtime in $(xcrun simctl list runtimes -j | python3 -c "
import json, sys
r = [x['identifier'] for x in json.load(sys.stdin)['runtimes'] if x['platform'] == 'iOS' and x['isAvailable']]
print(' '.join(reversed(r)))"); do
            udid=$(xcrun simctl create "$NOME_SIM" com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro-Max "$runtime" 2>/dev/null) && break
        done
    fi
    [ -n "$udid" ] || { echo "nessun simulatore iPhone disponibile"; exit 1; }
    # Un simulatore acceso fuori controllo ha gia' piantato il Mac (15/12/2026):
    # comunque finisca questa parte, il simulatore si spegne.
    trap 'xcrun simctl shutdown all >/dev/null 2>&1' EXIT INT TERM HUP
    xcrun simctl boot "$udid" 2>/dev/null
    timeout 300 xcrun simctl bootstatus "$udid" -b >/dev/null
    xcrun simctl uninstall "$udid" "$BUNDLE" 2>/dev/null
    timeout 180 xcrun simctl install "$udid" "$app"
    for l in $LINGUE; do
        timeout 30 xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null
        # -screenshotMode: niente avviso Free/Pro della Debug, niente ATT e
        # pubblicita'. L'onboarding resta da fare, quindi la prima schermata
        # e' la sua prima pagina.
        timeout 60 xcrun simctl launch "$udid" "$BUNDLE" -screenshotMode YES \
            -AppleLanguages "($l)" -AppleLocale "$(locale_di "$l")" >/dev/null
        # Con il Mac carico il primo disegno puo' arrivare tardi: si fotografa
        # finche' sullo schermo c'e' testo, fino a 45 secondi.
        for _ in 1 2 3 4 5 6 7 8 9; do
            sleep 5
            timeout 30 xcrun simctl io "$udid" screenshot "$uscita/$l.png" >/dev/null 2>&1
            [ "$("$lettore" "$uscita/$l.png" en-US | wc -l)" -ge 4 ] && break
        done
    done
    timeout 30 xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null
    xcrun simctl shutdown all
    exit 0
fi

echo "== 1. tabelle di testi"
python3 "$QUI/lingue_testi.py" || esito=1

echo "== 2. lingua scelta dal Mac"
supportate=$(python3 -c "
import re
s = open('macTalky/UI/MacStrings.swift', encoding='utf-8').read()
print(','.join(re.findall(r'\"([\w-]+)\"', re.search(r'static let supported = \[(.*?)\]', s).group(1))))")
coppie=""
for d in macTalky/*.lproj; do
    l=$(basename "$d" .lproj)
    atteso="$l"; [ "$l" = "pt-BR" ] && atteso="pt"
    coppie="$coppie $l=$atteso"
done
# Varianti regionali che un Mac vero ha: devono cadere sulla lingua giusta.
coppie="$coppie pt-PT=pt zh-HK=zh-Hant zh-TW=zh-Hant es-MX=es fr-CA=fr en-GB=en de-AT=de"
# shellcheck disable=SC2086
xcrun swift "$QUI/lingue_mac.swift" "$supportate" $coppie || esito=1

if [ "${1:-}" = "--senza-simulatore" ]; then
    exit $esito
fi

# Il simulatore non si accende sul Mac di Andrea: la terza parte va chiesta.
if [ -z "${CON_SIMULATORE:-}" ]; then
    echo "== 3. saltata: CON_SIMULATORE=1 per l'app vera, solo su Xcode Cloud o col permesso di Andrea"
    exit ${esito:-0}
fi
echo "== 3. app vera nel simulatore, una lingua alla volta"
DD=$(xcodebuild -project WalkieTalkie.xcodeproj -scheme WalkieTalkie -showBuildSettings -configuration Debug \
    -destination 'generic/platform=iOS Simulator' 2>/dev/null | awk '/ BUILD_DIR = /{print $3; exit}')
APP="$DD/Debug-iphonesimulator/Talky.app"
if [ ! -d "$APP" ]; then
    xcodebuild -project WalkieTalkie.xcodeproj -scheme WalkieTalkie -configuration Debug \
        -destination 'generic/platform=iOS Simulator' -jobs 2 build >/dev/null || { echo "compilazione fallita"; exit 1; }
fi
USCITA="${USCITA:-$(mktemp -d)}"
mkdir -p "$USCITA"
lettore="$(mktemp -d)/leggi_schermata"
xcrun swiftc -O "$QUI/leggi_schermata.swift" -o "$lettore" || exit 1
# shellcheck disable=SC2086
${AVVOLGI:-} bash "$0" --solo-simulatore "$APP" "$USCITA" "$lettore"
python3 "$QUI/lingue_testi.py" --schermate "$USCITA" "$lettore" || esito=1
[ "$(ls "$USCITA"/*.png 2>/dev/null | wc -l)" -eq "$(echo $LINGUE | wc -w)" ] || { echo "ERRORE mancano schermate"; esito=1; }
echo "schermate in $USCITA"
exit $esito
