#!/bin/bash
# Le schermate nuove della 4.3 nell'app vera, nel simulatore: la scheda
# d'aiuto di Esplora dopo tre inviti senza risposta e l'offerta a chi lascia
# Talky Pro (promozionale e win-back). Dati finti dai launch argument Debug
# (-screenshotPairing, -screenshotResta), poi ogni schermata si legge con
# Vision e si controlla che i testi attesi ci siano, nella lingua giusta, e
# che la schermata non sia vuota.
#
# Uso: scripts/prove/prova_schermate.sh [lingue...]     (predefinite: en it ja)
# Variabili: AVVOLGI e USCITA come in prova_lingue.sh.

set -u
cd "$(dirname "$0")/../.."
QUI="scripts/prove"
BUNDLE="com.Andrea-Piani.WalkieTalkie"
LINGUE="${*:-en it ja}"

if [ "${1:-}" = "--solo-simulatore" ]; then
    app="$2"; uscita="$3"; lettore="$4"; shift 4
    udid=$(xcrun simctl list devices -j | python3 -c "
import json, sys
for l in json.load(sys.stdin)['devices'].values():
    for d in l:
        if d['name'] == 'Talky prove' and d['isAvailable']: print(d['udid']); sys.exit()")
    [ -n "$udid" ] || { echo "manca il simulatore 'Talky prove': lanciare prima prova_lingue.sh"; exit 1; }
    # Un simulatore acceso fuori controllo ha gia' piantato il Mac (15/12/2026):
    # comunque finisca questa parte, il simulatore si spegne.
    trap 'xcrun simctl shutdown all >/dev/null 2>&1' EXIT INT TERM HUP
    xcrun simctl boot "$udid" 2>/dev/null
    timeout 300 xcrun simctl bootstatus "$udid" -b >/dev/null
    xcrun simctl uninstall "$udid" "$BUNDLE" 2>/dev/null
    timeout 180 xcrun simctl install "$udid" "$app"
    # Con l'onboarding saltato Talky chiede subito il microfono: l'avviso di
    # sistema coprirebbe le schede da provare.
    xcrun simctl privacy "$udid" grant microphone "$BUNDLE"
    scatta() {  # nome, attesa minima in secondi, poi gli argomenti di avvio
        local nome="$1" attesa="$2"; shift 2
        timeout 30 xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null
        timeout 60 xcrun simctl launch "$udid" "$BUNDLE" -screenshotMode YES -isOnboardingComplete YES \
            -talky_seen_mode_switch_hint YES "$@" >/dev/null
        sleep "$attesa"
        for _ in 1 2 3 4 5 6 7 8 9; do
            sleep 5
            timeout 30 xcrun simctl io "$udid" screenshot "$uscita/$nome.png" >/dev/null 2>&1
            [ "$("$lettore" "$uscita/$nome.png" en-US | wc -l)" -ge 8 ] && break
        done
    }
    for l in "$@"; do
        loc=$(echo "$l" | sed 's/-.*//')_$(echo "$l" | sed 's/.*-//' | tr '[:lower:]' '[:upper:]')
        scatta "esplora_$l" 12 -AppleLanguages "($l)" -AppleLocale "$loc" -screenshotTab 1 -screenshotPairing YES
        scatta "resta_$l" 0 -AppleLanguages "($l)" -AppleLocale "$loc" -screenshotResta promo
        scatta "torna_$l" 0 -AppleLanguages "($l)" -AppleLocale "$loc" -screenshotResta winback
    done
    # Da soli in Esplora per 80 s: la ricerca riparte da capo dopo circa 20 e
    # 50 s (RipartenzaRicerca), ed e' li' che la 4.3 (167) si chiudeva.
    timeout 30 xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null
    timeout 60 xcrun simctl launch "$udid" "$BUNDLE" -screenshotMode YES -isOnboardingComplete YES \
        -talky_seen_mode_switch_hint YES -screenshotTab 1 >/dev/null
    sleep 80
    if timeout 30 xcrun simctl spawn "$udid" launchctl list | grep -q "UIKitApplication:$BUNDLE"; then
        echo "ok" > "$uscita/resistenza.txt"
    else
        echo "ERRORE: dopo 80 s in Esplora Talky non e' piu' aperta" > "$uscita/resistenza.txt"
    fi
    timeout 30 xcrun simctl terminate "$udid" "$BUNDLE" 2>/dev/null
    xcrun simctl shutdown all
    exit 0
fi

DD=$(xcodebuild -project WalkieTalkie.xcodeproj -scheme WalkieTalkie -showBuildSettings -configuration Debug \
    -destination 'generic/platform=iOS Simulator' 2>/dev/null | awk '/ BUILD_DIR = /{print $3; exit}')
APP="$DD/Debug-iphonesimulator/Talky.app"
[ -d "$APP" ] || { echo "compilare prima l'app per il simulatore"; exit 1; }
USCITA="${USCITA:-$(mktemp -d)}"
mkdir -p "$USCITA"
lettore="$(mktemp -d)/leggi_schermata"
xcrun swiftc -O "$QUI/leggi_schermata.swift" -o "$lettore" || exit 1
# Ogni chiusura dell'app durante il giro e' un errore, anche se le schermate
# sono riuscite prima: il 16/12/2026 la 4.3 (167) si chiudeva dopo 20-50 s in
# Esplora e se ne e' accorto solo chi e' andato a guardare i rapporti.
segno="$(mktemp)"
# shellcheck disable=SC2086
${AVVOLGI:-} bash "$0" --solo-simulatore "$APP" "$USCITA" "$lettore" $LINGUE
chiusure=$(find "$HOME/Library/Logs/DiagnosticReports" -name 'Talky-*.ips' -newer "$segno" 2>/dev/null)
rm -f "$segno"

esito=0
python3 - "$USCITA" "$lettore" $LINGUE <<'PY' || esito=1
import os, struct, subprocess, sys
sys.path.insert(0, "scripts/prove")
from lingue_testi import leggi, somiglianza, VISION

uscita, lettore, lingue = sys.argv[1], sys.argv[2], sys.argv[3:]

def misura(png):
    # Larghezza e altezza dall'intestazione PNG, senza librerie.
    with open(png, "rb") as f:
        f.seek(16)
        return struct.unpack(">II", f.read(8))

def prima(testo):
    # Il pezzo fisso prima di un segnaposto: "%@ non ha risposto" -> "non ha risposto".
    return max(testo.replace("%1$@", "%@").replace("%2$@", "%@").replace("%d", "%@").split("%@"), key=len).strip(" .:")

attese = {
    "esplora": [("Localizable", "pairing_fail_timeout_title"), ("Localizable", "pairing_try_again"),
                ("Localizable", "invite_button_short")],
    "resta": [("Tour", "resta.body"), ("Tour", "resta.accept"), ("Tour", "resta.decline")],
    "torna": [("Tour", "resta.body.winback"), ("Tour", "resta.accept.winback"), ("Tour", "resta.decline")],
}
errori = 0
for l in lingue:
    tab = {"Localizable": leggi(f"WalkieTalkie/{l}.lproj/Localizable.strings")[0],
           "Tour": leggi(f"Shared/Tour/{l}.lproj/Tour.strings")[0]}
    for schermata, chiavi in attese.items():
        png = f"{uscita}/{schermata}_{l}.png"
        if not os.path.exists(png):
            print(f"ERRORE {schermata}_{l}: manca la schermata"); errori += 1; continue
        letto = subprocess.run([lettore, png, VISION[l], "en-US"], capture_output=True, text=True).stdout
        righe = [r for r in letto.splitlines() if r.strip()]
        punti = [(k, somiglianza(prima(tab[t][k]), letto)) for t, k in chiavi]
        ok = all(p >= 0.8 for _, p in punti) and len(righe) >= 6
        if not ok:
            errori += 1
        w, h = misura(png)
        print(f"{'ok    ' if ok else 'ERRORE'} {schermata}_{l}: {w}x{h}, {len(righe)} righe di testo, "
              + ", ".join(f"{k} {p:.2f}" for k, p in punti))
print(f"schermate in {uscita}")
sys.exit(1 if errori else 0)
PY

echo "80 s da soli in Esplora: $(cat "$USCITA/resistenza.txt" 2>/dev/null || echo 'ERRORE: prova non eseguita')"
grep -qx ok "$USCITA/resistenza.txt" 2>/dev/null || esito=1
if [ -n "$chiusure" ]; then
    echo "ERRORE: l'app si e' chiusa durante la prova:"
    echo "$chiusure"
    esito=1
fi
exit $esito
