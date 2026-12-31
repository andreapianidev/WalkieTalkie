#!/usr/bin/env python3
"""Un altro Talky sulla stessa rete: si collega, manda due messaggi e resta li'. Per provare il riascolto.

    python3 scripts/prove/amico_vicino.py [--porta N] [--secondi 40] [--lungo 120]

Il primo messaggio (2 s) e' intero come da un Mac, da "Marta"; dopo 4 secondi "Luca" ne manda uno a pezzi come
Android. Poi un tocco di 0,1 s, che non deve prendere il posto di quello di Luca. Tutto silenzio.
Di ogni messaggio chiede la ricevuta (docs/TALKY1.md) e scrive quando arriva.
Parla sul canale di chi trova. Con --porta chiama 127.0.0.1 (emulatore), senza si annuncia e chiama i Talky trovati. Esce con 1 se non si collega nessuno.
"""
import argparse, atexit, pathlib, signal, socket, subprocess, sys, threading, time, uuid

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "audit"))
from talky1_prova import TIPO, decodifica, manda, ricevi, riga, risolvi, sfoglia  # noqa: E402

UID = "amico-" + uuid.uuid4().hex[:8]
blocco, collegati, mandati = threading.Lock(), {}, {}


def messaggio(s, nome, secondi, a_pezzi, pezzo=4096):
    pcm = bytes(int(96_000 * secondi))
    campi = dict(msgId=str(uuid.uuid4()), origin=UID, originName=nome, ttl="1", reached=UID[:8], ack="1")
    mandati[campi["msgId"]] = nome
    if a_pezzi:
        campi["stream"] = "1"
    manda(s, riga("AUDIO_META", byteCount=str(0 if a_pezzi else len(pcm)), sampleRate="48000", channels="1", encoding="pcm_s16le", **campi))
    for i in range(0, len(pcm), pezzo if a_pezzi else len(pcm)):
        manda(s, pcm[i:i + (pezzo if a_pezzi else len(pcm))])
        if a_pezzi and pezzo == 4096:
            time.sleep(4096 / 96_000)
    if a_pezzi:
        manda(s, riga("AUDIO_END"))
    print(f"mandato: {nome}, {secondi} s", flush=True)


def ascolta(s):
    """Quanto audio arriva per ogni messaggio, a pezzi o in un frame solo."""
    byte, flusso = 0, False
    try:
        while True:
            dati = ricevi(s, 200)
            tipo, campi = decodifica(dati) or (None, {})
            if tipo == "AUDIO_ACK":
                print("ricevuta:", mandati.get(campi.get("msgId"), "sconosciuta"), flush=True)
                continue
            if tipo == "HEARTBEAT":
                continue
            if tipo == "AUDIO_META":
                byte, flusso = 0, campi.get("stream") == "1"
            elif tipo is None:
                byte += len(dati)
            if tipo == "AUDIO_END" or (tipo is None and not flusso):
                print(f"ricevuto: {byte / 96_000:.1f} s", flush=True)
    except OSError:
        pass


def parla(s, fine, canale="public"):
    try:
        manda(s, riga("HELLO", uid=UID, name="Marta", channel=canale))
        msg = decodifica(ricevi(s, 10))
        if not msg or msg[0] != "HELLO":
            return
        with blocco:
            # Una volta per Talky: con l'annuncio e la chiamata le connessioni sono due.
            if msg[1].get("uid") in collegati:
                return
            collegati[msg[1].get("uid")] = msg[1].get("name")
        print("collegato a", msg[1].get("name"), flush=True)
        threading.Thread(target=ascolta, args=(s,), daemon=True).start()
        time.sleep(1)
        if a.insieme:
            messaggio(s, "Marta", 10, False)
            messaggio(s, "Luca", 10, False)
            time.sleep(max(0, fine - time.time()))
            return
        messaggio(s, "Marta", 2, False)
        time.sleep(4)
        messaggio(s, "Luca", a.lungo or 2, True, 1024 * 1024 if a.lungo else 4096)
        messaggio(s, "Nessuno", 0.1, False)
        while time.time() < fine:
            manda(s, riga("HEARTBEAT"))
            time.sleep(2)
    except OSError as e:
        print("connessione chiusa:", e, flush=True)


ap = argparse.ArgumentParser()
ap.add_argument("--porta", type=int)
ap.add_argument("--lungo", type=int, help="secondi del messaggio di Luca, mandato tutto insieme come da un iPhone")
ap.add_argument("--insieme", action="store_true", help="solo due messaggi da 10 s nello stesso momento, prima Marta e poi Luca: il nome deve seguire la voce")
ap.add_argument("--secondi", type=int, default=40)
a = ap.parse_args()
fine = time.time() + a.secondi
annuncio = None


def chiama(host, porta, canale="public"):
    try:
        parla(socket.create_connection((host, porta), timeout=5), fine, canale)
    except OSError as e:
        print("non risponde:", host, porta, e, flush=True)


if a.porta:
    chiama("127.0.0.1", a.porta)
else:
    srv = socket.create_server(("", 0))
    annuncio = subprocess.Popen(["dns-sd", "-R", "Marta", TIPO, "local.", str(srv.getsockname()[1]), "proto=talky1",
                                 f"uid={UID}", "name=Marta", "channel=public"], stdout=subprocess.DEVNULL)

    # Interrotto a meta' l'annuncio restava in rete, e i telefoni chiamavano un amico che non c'e' piu'.
    atexit.register(annuncio.terminate)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))

    def accetta():
        while True:
            threading.Thread(target=parla, args=(srv.accept()[0], fine), daemon=True).start()

    threading.Thread(target=accetta, daemon=True).start()
    while time.time() < fine:
        for nome in sfoglia(3) - {"Marta"}:
            host, porta, txt = risolvi(nome)
            if txt.get("proto") == "talky1" and txt.get("uid") not in collegati:
                threading.Thread(target=chiama, args=(host, porta, txt.get("channel", "public")), daemon=True).start()
    annuncio.terminate()
sys.exit(0 if collegati else 1)
