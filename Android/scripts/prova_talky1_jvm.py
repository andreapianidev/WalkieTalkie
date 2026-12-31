#!/usr/bin/env python3
"""Telefoni finti che parlano TALKY1 con il capo Kotlin (`Talky1Link`) su localhost.

La lancia `Talky1LinkTest`, quindi basta `./gradlew testDebugUnitTest`: niente
Bonjour, niente rete di casa, nessun dispositivo vero coinvolto. Il protocollo
qui e' riscritto da docs/TALKY1.md, non copiato dal Kotlin.

Argomento: la porta del capo Kotlin. Le righe "DO ..." chiedono al test di far
fare qualcosa al capo Kotlin; il test risponde "done" quando l'ha fatto.
"""
import socket
import struct
import sys
import time
import uuid
from urllib.parse import quote, unquote

PORTA = int(sys.argv[1])
falliti = []


def esito(ok, msg):
    print(("OK      " if ok else "FALLITO ") + msg, flush=True)
    if not ok:
        falliti.append(msg)


def chiedi(comando):
    print("DO " + comando, flush=True)
    sys.stdin.readline()


def riga(tipo, **campi):
    corpo = "".join(f"|{quote(k, safe='-._~')}={quote(v, safe='-._~')}" for k, v in campi.items())
    return f"TALKY1|{tipo}{corpo}\n".encode()


def decodifica(payload):
    if not payload.startswith(b"TALKY1|"):
        return None
    parti = payload.decode().rstrip("\n").split("|")
    campi = dict(p.split("=", 1) for p in parti[2:] if "=" in p)
    return parti[1], {unquote(k): unquote(v) for k, v in campi.items()}


class Telefono:
    def __init__(self, sock, uid, nome="Prova", canale="public", **altro):
        self.sock, self.uid = sock, uid
        self.sock.settimeout(5)
        self.manda(riga("HELLO", uid=uid, name=nome, channel=canale, **altro))
        self.saluto = decodifica(self.ricevi())

    def manda(self, payload):
        self.sock.sendall(struct.pack(">I", len(payload)) + payload)

    def leggi(self, n):
        dati = b""
        while len(dati) < n:
            pezzo = self.sock.recv(n - len(dati))
            if not pezzo:
                raise ConnectionError("chiusa")
            dati += pezzo
        return dati

    def ricevi(self, timeout=5):
        self.sock.settimeout(timeout)
        (n,) = struct.unpack(">I", self.leggi(4))
        return self.leggi(n)

    def prossimo(self, timeout=5):
        """Il prossimo frame che non sia un HEARTBEAT, None se non arriva niente."""
        try:
            while True:
                frame = self.ricevi(timeout)
                msg = decodifica(frame)
                if not msg or msg[0] != "HEARTBEAT":
                    return frame
        except socket.timeout:
            return None

    def chiuso(self, timeout=3):
        try:
            self.sock.settimeout(timeout)
            while self.sock.recv(65536):
                pass
            return True
        except socket.timeout:
            return False
        except OSError:
            return True

    def voce(self, pcm, **ponte):
        self.manda(riga("AUDIO_META", byteCount=str(len(pcm)), sampleRate="48000", channels="1",
                        encoding="pcm_s16le", **ponte))
        self.manda(pcm)

    def chiudi(self):
        self.sock.close()


def chiama(uid, **kw):
    return Telefono(socket.create_connection(("127.0.0.1", PORTA), timeout=5), uid, **kw)


def ponte(origine, ttl="2", **kw):
    return dict(msgId=str(uuid.uuid4()), origin=origine, originName="Chi parla", ttl=ttl,
                reached=origine[:8].lower(), **kw)


A, B_PY, C = "aaaaaaaa-prova", "dddddddd-prova", "cccccccc-prova"
pcm = bytes(range(256)) * 16

ascolto = socket.create_server(("127.0.0.1", 0))
ascolto.settimeout(10)

# Il capo Kotlin ci trova e ci chiama, poi chiamiamo anche noi: due connessioni.
chiedi(f"DISCOVER {A} {ascolto.getsockname()[1]}")
uno = Telefono(ascolto.accept()[0], A, nome="Prova è 📻")
tipo, campi = uno.saluto
esito(tipo == "HELLO" and campi["channel"] == "public" and campi["uid"] and campi["name"] == "Telefono Kotlin",
      "il capo Kotlin chiama da solo e saluta con uid, name, channel")
kotlin = campi["uid"]
due = chiama(A)
esito(due.saluto[0] == "HELLO", "risponde HELLO anche a chi lo chiama")
time.sleep(0.5)
esito(not uno.chiuso(0.5), "la seconda connessione non chiude la prima")

# Un messaggio di una versione vecchia, un tipo sconosciuto, un INVITE, un doppione.
uno.voce(pcm)
uno.manda(riga("NOVITA", campo="x"))
uno.manda(riga("HEARTBEAT"))
uno.manda(riga("INVITE"))
esito(decodifica(uno.prossimo() or b"") == ("ACCEPT", {}), "a INVITE risponde ACCEPT")
doppione = ponte(A, ttl="1")
uno.voce(pcm, **doppione)
due.voce(pcm, **doppione)

# Il capo Kotlin parla: una volta sola per telefono, non per socket.
chiedi("TALK_BEGIN")
chiedi("FRAMES")
chiedi("TALK_END")
arrivi = {}
for nome, telefono in (("uno", uno), ("due", due)):
    frames = []
    while (frame := telefono.prossimo(1)) is not None:
        frames.append(frame)
    arrivi[nome] = frames
pieni = [f for f in arrivi.values() if f]
esito(len(pieni) == 1, "la trasmissione arriva su una sola delle due connessioni")
if pieni:
    frames = pieni[0]
    meta = decodifica(frames[0])
    esito(meta[0] == "AUDIO_META" and meta[1]["stream"] == "1" and meta[1]["ttl"] == "2"
          and meta[1]["sampleRate"] == "48000" and meta[1]["channels"] == "1"
          and meta[1]["encoding"] == "pcm_s16le" and meta[1]["origin"] == kotlin
          and len(meta[1]["msgId"]) <= 64 and A[:8] in meta[1]["reached"].split(","),
          "AUDIO_META con i campi del formato e del ponte")
    esito(b"".join(frames[1:-1]) == b"\x01\x02" * 2048 * 3, "i pezzi di voce arrivano interi e in ordine")
    esito(decodifica(frames[-1]) == ("AUDIO_END", {}), "chiude con AUDIO_END")

# Ponte A-B-C.
tre = chiama(C)
time.sleep(0.3)


def ritrasmesso(timeout=3):
    frame = tre.prossimo(timeout)
    if frame is None:
        return None
    meta = decodifica(frame)
    return meta[1], tre.prossimo(timeout)


mandato = ponte(A)
uno.voce(pcm, **mandato)
r = ritrasmesso()
esito(r is not None and r[1] == pcm and r[0]["ttl"] == "1" and r[0]["msgId"] == mandato["msgId"]
      and r[0]["originName"] == "Chi parla" and "stream" not in r[0]
      and {A[:8], C[:8], kotlin[:8].lower()} <= set(r[0]["reached"].split(",")),
      "il ponte ritrasmette con una tratta in meno e l'elenco di chi l'ha avuto")
esito(uno.prossimo(0.5) is None and due.prossimo(0.5) is None, "mai indietro a chi l'ha mandato")

uno.voce(pcm, **ponte(A, ttl="1"))
esito(ritrasmesso(1) is None, "con ttl 1 non si ritrasmette")
uno.voce(pcm, **ponte(A, ttl="9"))
r = ritrasmesso()
esito(r is not None and r[0]["ttl"] == "1", "un ttl troppo alto si abbassa a 2")
gia = ponte(A)
gia["reached"] += "," + C[:8]
uno.voce(pcm, **gia)
esito(ritrasmesso(1) is None, "chi e' gia' in reached non lo riceve")

flusso = ponte(A, stream="1")
uno.manda(riga("AUDIO_META", byteCount="4096", sampleRate="48000", channels="1", encoding="pcm_s16le", **flusso))
for _ in range(3):
    uno.manda(pcm)
esito(tre.prossimo(0.7) is None, "un flusso non si ritrasmette a meta'")
uno.manda(riga("AUDIO_END"))
r = ritrasmesso()
esito(r is not None and r[1] == pcm * 3, "un flusso Android si ritrasmette intero dopo AUDIO_END")

# Due minuti, il massimo: il ponte li tiene tutti e li rimanda a pezzi sotto 1 MiB.
lungo = pcm * (120 * 96_000 // len(pcm))
MIB = 1024 * 1024
uno.manda(riga("AUDIO_META", byteCount=str(len(lungo)), sampleRate="48000", channels="1", encoding="pcm_s16le",
               **ponte(A, stream="1")))
for i in range(0, len(lungo), MIB):
    uno.manda(lungo[i:i + MIB])
uno.manda(riga("AUDIO_END"))
meta = decodifica(tre.prossimo(5))
arrivato = b""
while decodifica(frame := tre.prossimo(5)) is None:
    arrivato += frame
esito(meta[1].get("stream") == "1" and arrivato == lungo, f"due minuti passano interi dal ponte: {len(arrivato) / 96_000:.0f} s")

# Mentre il tasto e' premuto la ritrasmissione aspetta.
chiedi("TALK_BEGIN")
while (frame := tre.prossimo(0.5)) is not None:
    pass
uno.voce(pcm, **ponte(A))
time.sleep(0.5)
chiedi("TALK_END")
dopo = []
while (frame := tre.prossimo(1)) is not None:
    dopo.append(decodifica(frame))
tipi = [m[0] if m else "PCM" for m in dopo]
esito(tipi == ["AUDIO_END", "AUDIO_META", "PCM"], f"la ritrasmissione non entra nel nostro flusso: {tipi}")
while uno.prossimo(0.5) is not None:
    pass
while due.prossimo(0.5) is not None:
    pass

# Le ricevute: chi le chiede le ha a messaggio intero e per i doppioni, chi non le chiede no.
esito(campi.get("ack") == "1", "nell'HELLO dice di saper rispondere")
chiesto = ponte(A, ttl="1", ack="1")
uno.voce(pcm, **chiesto)
r = decodifica(uno.prossimo(3) or b"")
esito(r == ("AUDIO_ACK", {"msgId": chiesto["msgId"]}), "risponde a un messaggio intero")
due.voce(pcm, **chiesto)
r = decodifica(due.prossimo(3) or b"")
esito(r == ("AUDIO_ACK", {"msgId": chiesto["msgId"]}), "risponde anche a un doppione")
uno.voce(pcm, **ponte(A, ttl="1"))
esito(uno.prossimo(0.7) is None, "a chi non la chiede non risponde")

# Chi ha detto di saper rispondere e se ne va senza farlo: il messaggio non risulta consegnato.
sa = chiama("5a5a5a5a-prova", ack="1")
time.sleep(0.3)
chiedi("TALK_BEGIN")
chiedi("FRAMES")
chiedi("TALK_END")
detto = [decodifica(f) for f in iter(lambda: sa.prossimo(0.7), None)]
metas = [m for m in detto if m and m[0] == "AUDIO_META"]
esito(len(metas) == 1 and metas[0][1].get("ack") == "1", "nel nostro messaggio chiede la ricevuta")
sa.manda(riga("AUDIO_ACK", msgId=metas[0][1]["msgId"]))
time.sleep(0.3)
sa.chiudi()
time.sleep(0.3)
chiedi("LOST 0")
sa = chiama("5a5a5a5a-prova", ack="1")
time.sleep(0.3)
chiedi("TALK_BEGIN")
chiedi("FRAMES")
chiedi("TALK_END")
sa.chiudi()
time.sleep(0.5)
chiedi("LOST 1")
for t in (uno, due, tre):
    while t.prossimo(0.5) is not None:
        pass

# Due che parlano insieme: i pezzi non si alternano, il secondo si sente intero dopo il primo.
def inizio(telefono, origine):
    telefono.manda(riga("AUDIO_META", byteCount="4096", sampleRate="48000", channels="1", encoding="pcm_s16le",
                        **ponte(origine, ttl="1", stream="1")))


inizio(uno, A)
uno.manda(pcm)
time.sleep(0.2)
inizio(tre, C)
tre.manda(pcm[:2048])
time.sleep(0.1)
uno.manda(pcm)
tre.manda(pcm[:2048])
time.sleep(0.1)
uno.manda(riga("AUDIO_END"))
time.sleep(0.1)
tre.manda(riga("AUDIO_END"))
time.sleep(0.2)

# Una copia interrotta a meta' non blocca quella intera da un'altra strada.
interrotto = ponte(C)
monco = chiama("eeeeeeee-prova")
monco.manda(riga("AUDIO_META", byteCount=str(len(pcm) * 2), sampleRate="48000", channels="1",
                 encoding="pcm_s16le", **interrotto))
monco.manda(pcm)
time.sleep(0.3)
monco.chiudi()
time.sleep(0.5)
tre.voce(pcm * 2, **interrotto)
frame = uno.prossimo(3) or due.prossimo(1)
esito(frame is not None and decodifica(frame)[1]["msgId"] == interrotto["msgId"],
      "dopo una copia interrotta passa quella intera")
for t in (uno, due):
    while t.prossimo(0.5) is not None:
        pass

# Frame oltre 1 MiB e canale sbagliato.
grosso = chiama("ffffffff-prova")
grosso.sock.sendall(struct.pack(">I", 1024 * 1024 + 1))
esito(grosso.chiuso(), "un frame oltre 1 MiB chiude la connessione")
estraneo = chiama("99999999-prova", canale="ch3")
esito(estraneo.chiuso(), "chi e' su un altro canale viene chiuso")

# Massimo 8 dispositivi: A, C e altri cinque, piu' il telefono Kotlin.
altri = [chiama(f"{i}0000000-prova") for i in range(5)]
time.sleep(0.3)
ottavo = chiama("80000000-prova")
esito(ottavo.chiuso(), "il nono dispositivo resta fuori")
esito(not altri[-1].chiuso(0.5), "l'ottavo dentro")
for t in altri:
    t.chiudi()
tre.chiudi()

# Caduta di un collegamento vero: richiama da solo.
uno.chiudi()
due.chiudi()
inizio = time.time()
try:
    ripreso = Telefono(ascolto.accept()[0], A)
    esito(1 < time.time() - inizio < 5, f"richiama dopo la caduta in {time.time() - inizio:.1f} s")
    ripreso.chiudi()
except socket.timeout:
    esito(False, "non richiama dopo la caduta")

# Uno che non risponde mai: tre giri, poi basta.
muto = socket.create_server(("127.0.0.1", 0))
ascolto.close()
chiedi(f"DISCOVER {B_PY} {muto.getsockname()[1]}")
muto.settimeout(9)
giri = []
try:
    while True:
        muto.accept()[0].close()
        giri.append(time.time())
except socket.timeout:
    pass
pause = [round(b - a) for a, b in zip(giri, giri[1:])]
esito(len(giri) == 3 and pause == [2, 5], f"tre giri con attese di 2 e 5 s: {len(giri)} giri, pause {pause}")

# Cambio di canale: le connessioni del canale vecchio si chiudono.
vecchio = chiama("12121212-prova")
chiedi("CHANNEL ch3")
esito(vecchio.chiuso(), "cambiando canale si chiude il collegamento vecchio")
nuovo = chiama("13131313-prova", canale="ch3")
esito(nuovo.saluto[1]["channel"] == "ch3" and not nuovo.chiuso(0.5), "sul canale nuovo si entra")

print(f"DO END {len(falliti)}", flush=True)
sys.exit(1 if falliti else 0)
