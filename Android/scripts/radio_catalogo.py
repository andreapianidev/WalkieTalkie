#!/usr/bin/env python3
"""Il catalogo della radio si scrive una volta sola, in RadioManager.swift.

    scripts/radio_catalogo.py            elenca le differenze con Android (esce 1 se ce ne sono)
    scripts/radio_catalogo.py --scrivi   rigenera RadioCatalog.kt e network_security_config.xml
"""
import re, sys
from pathlib import Path
from urllib.parse import urlsplit

ANDROID = Path(__file__).resolve().parent.parent
SWIFT = ANDROID.parent / "Shared/RealRadio/RadioManager.swift"
KOTLIN = ANDROID / "app/src/main/java/com/immaginet/talky/radio/RadioCatalog.kt"
SECURITY = ANDROID / "app/src/main/res/xml/network_security_config.xml"

# Diverse stazioni rimandano in chiaro a un nodo numerato che cambia da una volta
# all'altra: senza il permesso sul dominio Android ferma la riproduzione
# (li elenca scripts/radio_vive.py).
REDIRECT_DOMAINS = [
    "streamtheworld.com", "srg-ssr.ch", "rndfnk.com", "radiojar.com", "ice.infomaniak.ch",
    "vrtcdn.be", "streamabc.net", "rockantenne.de", "surfernetwork.com", "dancewave.online",
    "cdn.eurozet.pl", "bcast.infomaniak.ch", "datacenter.by", "revma.com",
]

ROW = re.compile(
    r'RadioStation\(id: (\d+), name: "((?:[^"\\]|\\.)*)", country: "([^"]*)", frequency: "([^"]*)", '
    r'(?:streamURL|streamUrl): "([^"]*)", genre: "([^"]*)"(?:, isPro: (true|false))?\)')
KT_ROW = re.compile(
    r'RadioStation\((\d+), "((?:[^"\\]|\\.)*)", "([^"]*)", "([^"]*)", "([^"]*)", "([^"]*)"(?:, (true|false))?\)')


def rows(path, pattern):
    """id -> (nome, paese, frequenza, url, genere, pro). La regola di iOS: isPro esplicito, se no id > 30."""
    text = path.read_text(encoding="utf-8")
    text = re.sub(r"(?m)^\s*//.*$", "", text)
    found = {}
    for m in pattern.finditer(text):
        ident = int(m[1])
        if ident in found:
            continue  # la stazione di riserva di resumeStation ripete l'id 1
        pro = m[7] == "true" if m[7] else ident > 30
        found[ident] = (m[2], m[3], m[4], m[5], m[6], pro)
    return found


def write(catalog):
    lines = []
    for ident, (name, country, dial, url, genre, pro) in catalog.items():
        flag = "" if pro == (ident > 30) else f", {str(pro).lower()}"
        lines.append(f'    RadioStation({ident}, "{name}", "{country}", "{dial}", "{url}", "{genre}"{flag})')
    # In blocchi: un solo listOf di 535 righe supera il limite di 64 KB di un metodo JVM.
    chunks = [lines[i:i + 100] for i in range(0, len(lines), 100)]
    out = ["package com.immaginet.talky.radio", "",
           "// Generato da scripts/radio_catalogo.py a partire da RadioManager.swift: non si modifica a mano.",
           "val radioCatalog: List<RadioStation> by lazy { " + " + ".join(f"block{i}()" for i in range(len(chunks))) + " }"]
    for i, chunk in enumerate(chunks):
        out += ["", f"private fun block{i}() = listOf(", ",\n".join(chunk), ")"]
    KOTLIN.write_text("\n".join(out) + "\n", encoding="utf-8")

    hosts = {urlsplit(r[3]).hostname for r in catalog.values() if r[3].startswith("http://")}
    domains = "\n".join(f'        <domain includeSubdomains="false">{h}</domain>'
                        for h in sorted(hosts))
    domains += "".join(f'\n        <domain includeSubdomains="true">{d}</domain>' for d in sorted(REDIRECT_DOMAINS))
    SECURITY.write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<!-- Generato da scripts/radio_catalogo.py: in chiaro solo gli host delle stazioni che non hanno TLS. -->
<network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config cleartextTrafficPermitted="true">
{domains}
    </domain-config>
</network-security-config>
''', encoding="utf-8")


def main():
    ios = rows(SWIFT, ROW)
    current = KOTLIN if KOTLIN.exists() else KOTLIN.with_name("RadioManager.kt")
    android = rows(current, KT_ROW)
    diff = 0
    for ident in sorted(ios.keys() | android.keys()):
        a, b = ios.get(ident), android.get(ident)
        if a == b:
            continue
        diff += 1
        if a is None:
            print(f"{ident}: solo Android  {b[0]}")
        elif b is None:
            print(f"{ident}: solo iOS      {a[0]}")
        else:
            for field, x, y in zip(("nome", "paese", "frequenza", "url", "genere", "pro"), a, b):
                if x != y:
                    print(f"{ident} {a[0]}: {field} iOS={x} Android={y}")
    print(f"iOS {len(ios)} stazioni ({sum(not r[5] for r in ios.values())} gratis), "
          f"Android {len(android)}, differenze {diff}")
    if "--scrivi" in sys.argv:
        write(ios)
        print("scritti", KOTLIN.name, "e", SECURITY.name)
    elif diff:
        sys.exit(1)


if __name__ == "__main__":
    main()
