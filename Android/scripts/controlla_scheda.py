#!/usr/bin/env python3
"""Controlla i testi della scheda Google Play in store/testi: lunghezze, struttura, link, caratteri vietati."""
import json, re, sys
from pathlib import Path

TEXTS = Path(__file__).resolve().parent.parent / "store/testi"
LIMITS = {"title": 30, "short": 80, "full": 4000, "notes": 500}
english = json.loads((TEXTS / "en-US.json").read_text())
wrong = 0
for path in sorted(TEXTS.glob("*.json")):
    texts = json.loads(path.read_text())
    faults = [f"{k}: {len(texts.get(k, ''))} caratteri su {n}" for k, n in LIMITS.items() if not 0 < len(texts.get(k, "")) <= n]
    full = texts.get("full", "")
    for sign in ("\n\n", "•"):
        if full.count(sign) != english["full"].count(sign):
            faults.append(f"{sign!r} {full.count(sign)} invece di {english['full'].count(sign)}")
    faults += [f"manca {needle}" for needle in re.findall(r"https://\S+|\S+@gmail\.com", english["full"]) + ["27.555", "335", "Google Play"]
               if needle not in full and needle.replace(".", ",") not in full]
    if re.search("[\u2013\u2014]", json.dumps(texts, ensure_ascii=False)):
        faults.append("lineetta lunga o media")
    if re.search(r"App Store|Apple Account|Immaginet", full):
        faults.append("nomina Apple o Immaginet")
    wrong += bool(faults)
    print(path.stem, "ok" if not faults else faults)
sys.exit(bool(wrong))
