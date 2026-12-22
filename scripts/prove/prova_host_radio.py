#!/usr/bin/env python3
"""Ogni radio http, anche dopo i rimandi, deve avere il suo host fra le eccezioni
di rete dell'app: se manca, nell'app resta muta anche se il server risponde."""
import plistlib, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlparse

APP = {"WalkieTalkie/RadioManager.swift": "WalkieTalkie/Info.plist",
       "macTalky/Core/RadioManager.swift": "macTalky-Info.plist"}


def passaggi(url):
    esito = subprocess.run(["curl", "-sL", "-m", "7", "-A", "AppleCoreMedia/1.0", "-D", "-", "-o", "/dev/null", url],
                           capture_output=True).stdout.decode("latin-1")
    return [url] + [u for u in re.findall(r"(?im)^location:\s*(\S+)", esito) if "://" in u]


errori = 0
strade = {}
for sorgente, plist in APP.items():
    indirizzi = re.findall(r'RadioStation\(id: \d+,.*?streamURL: "([^"]+)', open(sorgente).read())
    nuovi = [u for u in set(indirizzi) if u not in strade]
    with ThreadPoolExecutor(40) as giro:
        strade.update(zip(nuovi, giro.map(passaggi, nuovi)))
    permessi = plistlib.load(open(plist, "rb"))["NSAppTransportSecurity"]["NSExceptionDomains"]
    def aperto(host):
        return any(host == d or (r.get("NSIncludesSubdomains") and host.endswith("." + d)) for d, r in permessi.items())
    usati = {urlparse(p).hostname for u in indirizzi for p in strade[u] if p.startswith("http://")}
    chiusi = {(u, p) for u in indirizzi for p in strade[u] if p.startswith("http://") and not aperto(urlparse(p).hostname)}
    print(plist, len(indirizzi), "radio,", len(usati), "host http,", len(chiusi), "bloccati")
    for u, p in sorted(chiusi):
        print("  NO", u, "->", p)
    print("  in elenco e non usati dalle radio:", sorted(set(permessi) - usati))
    errori += len(chiusi)
sys.exit(errori > 0)
