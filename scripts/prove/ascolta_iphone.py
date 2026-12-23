#!/usr/bin/env python3
"""Un Android finto collegato all'iPhone vero: ascolta e dice quanta voce arriva e quanto e' forte.

    python3 scripts/prove/ascolta_iphone.py [--secondi 40]     Talky aperta sull'iPhone, canale pubblico

Con voce_da_iphone.sh si confronta la durata arrivata con quella del dito sul tasto. Esce con 1 senza voce.
"""
import argparse
import array
import pathlib
import socket
import sys
import time

sys.path.insert(0, str(pathlib.Path(__file__).parent.parent / "audit"))
from talky1_prova import decodifica, manda, ricevi, riga, risolvi, sfoglia  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--secondi", type=int, default=40)
a = ap.parse_args()
trovati = [t for t in ((n, *risolvi(n)) for n in sfoglia(3) if "iPhone" in n) if t[3].get("proto") == "talky1"]
if not trovati:
    sys.exit("nessun iPhone con Talky aperta sul Wi-Fi")
s = socket.create_connection(trovati[0][1:3], timeout=5)
manda(s, riga("HELLO", uid="ascolto-prova", name="Ascolto", channel="public"))
print("collegato a", trovati[0][0], flush=True)
fine, messaggi = time.time() + a.secondi, 0
while time.time() < fine:
    try:
        corpo = ricevi(s, max(0.5, fine - time.time()))
    except (socket.timeout, TimeoutError):
        break
    if decodifica(corpo) is None:
        messaggi += 1
        onde = array.array("h", corpo[:len(corpo) & ~1])
        print(f"{time.strftime('%H:%M:%S')} voce {len(corpo) / 96000:.2f} s, volume massimo {max(map(abs, onde))}", flush=True)
s.close()
sys.exit(0 if messaggi else 1)
