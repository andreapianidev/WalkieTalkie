#!/bin/bash
# Un telefono che esce dal Wi-Fi senza salutare: l'iPhone vero lo deve togliere dai collegati in 90 secondi circa.
# Il Mac prende un secondo indirizzo sulla rete, si collega da quello e poi lo toglie: nessuno risponde piu', nemmeno il sistema.
# Vuole la password del Mac in MAC_SUDO_PASSWORD (~/.secrets/mac-sudo.env). Dura circa due minuti.
#   coda-simulatore esegui --coda iphone --progetto WalkieTalkie --stima 3 -- scripts/prove/silenzio.sh     (UDID=<iphone> RETE=en0)
cd "$(dirname "$0")/../.." || exit 1
id=${UDID:-00008120-000C38A13612201E}; rete=${RETE:-en0}; out=$(mktemp -d)
sudo_() { printf '%s\n' "$MAC_SUDO_PASSWORD" | sudo -S -p '' "$@"; }
mio=$(ipconfig getifaddr "$rete"); finto=
for n in $(seq 241 250); do ping -c1 -t1 "${mio%.*}.$n" >/dev/null 2>&1 || { arp -n "${mio%.*}.$n" | grep -q 'no entry\|incomplete' && { finto=${mio%.*}.$n; break; }; }; done
[ -n "$finto" ] || { echo "NO   nessun indirizzo libero"; exit 1; }
via() { sudo_ ifconfig "$rete" -alias "$finto" 2>/dev/null; }
trap 'via; kill -INT $console 2>/dev/null; xcrun devicectl device info processes --device "$id" 2>/dev/null | grep "Talky.app/Talky" | grep -oE "^ *[0-9]+" |
  while read -r p; do xcrun devicectl device process terminate --device "$id" --pid "$p" >/dev/null 2>&1; done' EXIT
sudo_ ifconfig "$rete" alias "$finto" 255.255.255.255 || exit 1
xcrun devicectl device process launch --console --environment-variables '{"OS_ACTIVITY_DT_MODE":"YES"}' --terminate-existing --device "$id" -- \
  com.Andrea-Piani.WalkieTalkie -screenshotMode YES -talky_is_radio_mode NO -isOnboardingComplete YES > "$out/telefono.txt" 2>&1 & console=$!
sleep 5
python3 - "$finto" "$out/collegato" <<'P' &
import pathlib, socket, sys, time
sys.path.insert(0, "scripts/audit")
from talky1_prova import decodifica, manda, ricevi, riga, risolvi, sfoglia
for nome in sfoglia(4):
    if not nome.startswith("Talky iPhone"): continue
    host, porta, txt = risolvi(nome)
    try: s = socket.create_connection((host, porta), timeout=5, source_address=(sys.argv[1], 0))
    except OSError as e: print("non risponde:", nome, e, flush=True); continue
    manda(s, riga("HELLO", uid="silenzio-prova", name="Prova silenzio", channel=txt.get("channel", "public")))
    if decodifica(ricevi(s, 5)): pathlib.Path(sys.argv[2]).touch(); time.sleep(200)
P
finto_pid=$!
for _ in $(seq 25); do [ -f "$out/collegato" ] && break; sleep 1; done
[ -f "$out/collegato" ] || { echo "NO   non si e' collegato"; kill $finto_pid; exit 1; }
sleep 2; via; inizio=$SECONDS; echo "collegato da $finto, sparito adesso"
esito=1
for _ in $(seq 130); do
  grep -q 'TALKY1: tolto Prova silenzio\|Cross-platform.*[Oo]peration timed out' "$out/telefono.txt" && { esito=0; break; }; sleep 1
done
kill $finto_pid 2>/dev/null
[ $esito = 0 ] && echo "OK   tolto dopo $((SECONDS - inizio)) s" || echo "NO   dopo $((SECONDS - inizio)) s e' ancora collegato"
grep -E 'Cross-platform|TALKY1' "$out/telefono.txt" | tail -4 | cut -c12-23,60-200
exit $esito
