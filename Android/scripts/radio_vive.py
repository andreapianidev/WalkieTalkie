#!/usr/bin/env python3
"""Quali stazioni del catalogo mandano audio adesso, visto da questa rete.

    scripts/radio_vive.py

Trentadue curl alla volta, un minuto circa; non tocca il catalogo. Segnala anche i redirect verso
host in chiaro, che su Android vanno permessi in network_security_config.xml.
"""
import re, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.parse import urljoin, urlsplit

ANDROID = Path(__file__).resolve().parent.parent
CATALOG = ANDROID / "app/src/main/java/com/immaginet/talky/radio/RadioCatalog.kt"
SECURITY = ANDROID / "app/src/main/res/xml/network_security_config.xml"
ROW = re.compile(r'RadioStation\((\d+), "((?:[^"\\]|\\.)*)", "([^"]*)", "[^"]*", "([^"]*)"')


def head(url):
    """(codice, tipo, primi byte, url finale, catena dei redirect)."""
    with tempfile.NamedTemporaryFile("r", errors="replace") as headers:
        curl = subprocess.Popen(["curl", "-sL", "-N", "--max-time", "10", "-A", "Talky", "-D", headers.name, url],
                                stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        body = curl.stdout.read(4096)
        curl.kill()
        curl.wait()
        text = headers.read()
    codes = re.findall(r"(?m)^(?:HTTP/[\d.]+|ICY) (\d{3})", text)
    types = re.findall(r"(?im)^content-type:\s*([^\r\n;]+)", text)
    hops = [url]
    for location in re.findall(r"(?im)^location:\s*(\S+)", text):
        hops.append(urljoin(hops[-1], location))
    return (int(codes[-1]) if codes else 0, types[-1].strip().lower() if types else "", body, hops[-1], hops)


def check(url, depth=0):
    code, kind, body, final, hops = head(url)
    if code != 200 or not body:
        return f"HTTP {code}" if code != 200 else "vuoto", hops
    if body.lstrip().startswith(b"#EXTM3U") and depth < 2:
        lines = [l.strip() for l in body.decode(errors="replace").splitlines()]
        entries = [l for l in lines if l and not l.startswith("#")]
        if not entries:
            return "playlist vuota", hops
        # Nella playlist dei segmenti l'ultima riga puo' essere tagliata dai 4 KB.
        problem, more = check(urljoin(final, entries[0]), depth + 1)
        return problem, hops + more
    if kind.startswith("text/html") or body.lstrip()[:5].lower() in (b"<!doc", b"<html"):
        return "pagina HTML", hops
    return None, hops


def main():
    stations = ROW.findall(CATALOG.read_text(encoding="utf-8"))
    with ThreadPoolExecutor(32) as pool:
        results = list(pool.map(lambda s: check(s[3]), stations))
    domains = re.findall(r'includeSubdomains="(true|false)">([^<]+)<', SECURITY.read_text(encoding="utf-8"))
    dead, blocked = [], {}
    for (ident, name, country, url), (problem, hops) in zip(stations, results):
        if problem:
            dead.append(f"  {ident:>3} {name} ({country}): {problem}  {url}")
        for hop in hops[1:]:
            host = urlsplit(hop).hostname
            allowed = any(host == d or (sub == "true" and host.endswith("." + d)) for sub, d in domains)
            if hop.startswith("http://") and not allowed:
                blocked.setdefault(host, f"{ident} {name}")
    print(f"{len(stations) - len(dead)} su {len(stations)} rispondono, {len(dead)} no")
    print("\n".join(dead))
    if blocked:
        print("redirect in chiaro non permessi:")
        print("\n".join(f"  {host}  (stazione {who})" for host, who in sorted(blocked.items())))


if __name__ == "__main__":
    main()
