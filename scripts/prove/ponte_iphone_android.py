#!/usr/bin/env python3
"""iPhone vero e Talky Android nell'emulatore che si parlano davvero, attraverso questo Mac.

L'emulatore sta dietro una rete sua e l'iPhone non lo vede. Qui il Mac annuncia l'Android sul Wi-Fi col suo
uid e il suo nome, e gira i byte cosi' come sono fra l'iPhone e la porta dell'app. Stampa quello che passa.

    adb forward tcp:41000 tcp:<porta TALKY1 dell'app>      Talky aperta su tutti e due, stesso canale
    python3 scripts/prove/ponte_iphone_android.py [--porta 41000] [--secondi 40]

Esce con 1 se manca l'HELLO di una delle due parti o se la connessione cade.
"""
import argparse
import array
import collections
import pathlib
import select
import socket
import struct
import subprocess
import sys
import threading
import time

sys.path.insert(0, str(pathlib.Path(__file__).parent.parent / "audit"))
from talky1_prova import TIPO, decodifica, manda, ricevi, riga, risolvi, sfoglia  # noqa: E402

visti = collections.defaultdict(collections.Counter)
audio = collections.Counter()
picco = collections.Counter()
hello = {}
cadute = []


def presentazione(porta):
    with socket.create_connection(("127.0.0.1", porta), timeout=5) as s:
        manda(s, riga("HELLO", uid="ponte-sonda", name="Ponte", channel="public"))
        return decodifica(ricevi(s, 10))[1]


def gira(da, a, verso, fine):
    resto = b""
    try:
        while time.time() < fine:
            if not select.select([da], [], [], 0.5)[0]:
                continue
            pezzo = da.recv(65536)
            if not pezzo:
                raise ConnectionError("chiusa")
            a.sendall(pezzo)
            resto += pezzo
            while len(resto) >= 4 and len(resto) >= 4 + (n := struct.unpack(">I", resto[:4])[0]):
                corpo, resto = resto[4:4 + n], resto[4 + n:]
                msg = decodifica(corpo)
                if msg is None:
                    audio[verso] += len(corpo)
                    # Il volume dice se passa una voce o silenzio: PCM16, quindi fino a 32767.
                    picco[verso] = max(picco[verso], max(map(abs, array.array("h", corpo[:len(corpo) & ~1])), default=0))
                    continue
                visti[verso][msg[0]] += 1
                if msg[0] == "HELLO" and verso not in hello:
                    hello[verso] = msg[1]
                    print(f"{time.strftime('%H:%M:%S')} {verso}: HELLO, canale {msg[1].get('channel')!r}", flush=True)
    except OSError as e:
        if time.time() < fine:
            cadute.append(f"{verso}: {e}")


def collega(iphone, porta, fine):
    android = socket.create_connection(("127.0.0.1", porta), timeout=5)
    for da, a, verso in ((iphone, android, "iPhone -> Android"), (android, iphone, "Android -> iPhone")):
        threading.Thread(target=gira, args=(da, a, verso, fine), daemon=True).start()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--porta", type=int, default=41000)
    ap.add_argument("--secondi", type=int, default=40)
    a = ap.parse_args()

    io = presentazione(a.porta)
    print("Android:", io.get("name"), "canale", io.get("channel"))
    srv = socket.socket()
    srv.bind(("0.0.0.0", 0))
    srv.listen(4)
    annuncio = subprocess.Popen(
        ["dns-sd", "-R", io["name"], TIPO, "local.", str(srv.getsockname()[1]), "proto=talky1",
         f"uid={io['uid']}", f"name={io['name']}", f"channel={io['channel']}"], stdout=subprocess.DEVNULL)
    fine = time.time() + a.secondi
    try:
        srv.settimeout(12)
        try:
            sock, ind = srv.accept()
            print("l'iPhone ha chiamato da solo,", ind[0])
        except socket.timeout:
            # Fra due Talky chiama uno solo: se tocca all'Android, lo fa il ponte per lui.
            trovati = [(n, *risolvi(n)) for n in sfoglia(3) if n != io["name"]]
            trovati = [t for t in trovati if t[3].get("proto") == "talky1"]
            if not trovati:
                sys.exit("nessun iPhone con Talky aperta sul Wi-Fi")
            print("chiamo io", trovati[0][0])
            sock = socket.create_connection(trovati[0][1:3], timeout=5)
        collega(sock, a.porta, fine)
        while time.time() < fine:
            time.sleep(0.5)
    finally:
        annuncio.terminate()

    for verso in ("iPhone -> Android", "Android -> iPhone"):
        print(f"{verso}: {dict(visti[verso])}, audio {audio[verso] / 96000:.1f} s, volume massimo {picco[verso]}")
    for c in cadute:
        print("CADUTA", c)
    sys.exit(1 if cadute or len(hello) < 2 else 0)


if __name__ == "__main__":
    main()
