"""Posizione di Talky nella ricerca App Store per una lista di parole.

Usa l'API pubblica itunes.apple.com/search (nessun dato dell'account), una
richiesta ogni 3 secondi. Le posizioni sono indicative: l'API non e' la
ricerca dell'app App Store, ma l'ordine si muove con quella.

Uso: python3 scripts/audit/posizioni.py us "walkie talkie" "two way radio" ...
Scrive posizioni-<paese>-<data>.json nella cartella corrente.
"""
import datetime
import json
import sys
import time
import urllib.parse
import urllib.request

APP = 6748584483

paese, parole = sys.argv[1], sys.argv[2:]
uscita = {}
for i, parola in enumerate(parole):
    if i:
        time.sleep(3)
    q = urllib.parse.urlencode({"term": parola, "country": paese, "entity": "software", "limit": 200})
    req = urllib.request.Request("https://itunes.apple.com/search?" + q, headers={"User-Agent": "aso-check/1.0"})
    try:
        risultati = json.load(urllib.request.urlopen(req, timeout=30)).get("results", [])
    except Exception as e:  # una parola persa non ferma il giro
        print(parola, "errore", e)
        continue
    pos = next((k + 1 for k, r in enumerate(risultati) if r.get("trackId") == APP), None)
    uscita[parola] = {"pos": pos, "n": len(risultati),
                      "top": [(r["trackName"][:40], r.get("userRatingCount", 0)) for r in risultati[:5]]}
    print(f"{parola!r:34} {pos}", flush=True)
data = datetime.date.today().isoformat()
json.dump(uscita, open(f"posizioni-{paese}-{data}.json", "w"), indent=1, ensure_ascii=False)
