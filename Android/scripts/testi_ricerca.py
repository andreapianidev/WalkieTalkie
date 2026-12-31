#!/usr/bin/env python3
"""Le tre righe della scheda Google Play che decidono la ricerca, in ogni lingua di store/testi: descrizione breve,
titolo della prima sezione e riga sulla rete senza internet. Google Play non ha un campo di parole chiave: contano i testi.

    scripts/testi_ricerca.py          traduce con Sonnet le lingue non ancora fatte e le scrive nei file
"""
import json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

TESTI = Path(__file__).resolve().parent.parent / "store/testi"
EN = {"short": "Walkie talkie without internet: push to talk on Wi-Fi. Live CB, world radio",
      "sezione": "WALKIE-TALKIE WITHOUT INTERNET, ON YOUR WI-FI",
      "rete": "• Works offline: two-way push-to-talk (PTT) without internet or mobile signal, as long as the phones share a Wi-Fi "
              "network. A phone's hotspot is enough, on a campsite, on a boat or on a building site."}
IT = {"short": "Walkie talkie senza internet: premi e parla sul Wi-Fi. CB dal vivo, radio",
      "sezione": "WALKIE TALKIE SENZA INTERNET, SUL TUO WI-FI",
      "rete": "• Funziona offline: premi e parla (PTT) in due direzioni senza internet e senza campo, basta che i telefoni siano "
              "sulla stessa rete Wi-Fi. È sufficiente l'hotspot di un telefono, in campeggio, in barca o in cantiere."}


def traduci(lingua, vecchio):
    righe = vecchio["full"].split("\n")
    chiedi = f"""Localise three lines of a Google Play listing into the language of locale {lingua}. Use the words people there really type to
search for a walkie-talkie app. "short" must be at most 76 characters, and must say walkie-talkie and without internet. Keep the
meaning exactly: it works without internet ONLY between phones on the same Wi-Fi or hotspot, and CB is only listened to. Keep the tone
and form of address of the current text. "rete" starts with "• " and keeps "PTT" and "Wi-Fi" (or the usual local word for it). No em or en dashes.
English: {json.dumps(EN)}
Current text in {lingua}: {json.dumps({"short": vecchio["short"], "sezione": righe[2], "rete": righe[4]}, ensure_ascii=False)}
Answer with one JSON object with the keys short, sezione, rete and nothing else."""
    for _ in range(3):
        r = subprocess.run(["claude", "-p", "--model", "claude-sonnet-5-6", "--output-format", "json", "--tools", "",
                            "--strict-mcp-config", "--setting-sources", ""], input=chiedi, capture_output=True, text=True, timeout=100)
        d = json.loads(r.stdout)
        m = re.search(r"\{.*\}", d.get("result", ""), re.S)
        try:
            t = json.loads(m.group(0))
            assert set(t) == set(EN) and len(t["short"]) <= 80 and t["rete"].startswith("• ") and "PTT" in t["rete"]
            assert not re.search("[\u2013\u2014\n]", "".join(t.values()))
            return t, d.get("usage", {}).get("output_tokens", 0)
        except (AttributeError, ValueError, AssertionError):
            continue
    sys.exit(f"{lingua}: tre risposte non buone")


def una(path):
    d = json.loads(path.read_text())
    righe = d["full"].split("\n")
    if "PTT" in righe[4]:
        return path.stem, d["short"], 0
    t, n = {"en-US": (EN, 0), "it-IT": (IT, 0)}.get(path.stem) or traduci(path.stem, d)
    righe[2], righe[4], d["short"] = t["sezione"], t["rete"], t["short"]
    d["full"] = "\n".join(righe)
    assert len(d["full"]) <= 4000 and len(d["short"]) <= 80, path.stem
    path.write_text(json.dumps(d, ensure_ascii=False, indent=1) + "\n")
    return path.stem, d["short"], n


with ThreadPoolExecutor(6) as pool:
    fatti = list(pool.map(una, sorted(TESTI.glob("*.json"))))
for lingua, breve, _ in fatti:
    print(lingua, len(breve), breve)
print("token in uscita", sum(n for *_, n in fatti))
