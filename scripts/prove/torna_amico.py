#!/usr/bin/env python3
"""Un Talky vicino chiude il collegamento e resta in zona: l'altro deve accorgersene e richiamarlo da solo.

    python3 scripts/prove/torna_amico.py            con Talky aperta sul telefono, stessa Wi-Fi, canale pubblico

Si annuncia, chiama il telefono, dopo 3 s chiude pulito (come chi esce dall'app) e aspetta di essere richiamato. Non manda audio.
Esce con 0 se il telefono chiude la sua parte entro 5 s. Il firewall del Mac puo' fermare la chiamata in arrivo: in quel
caso il richiamo si legge nel registro del telefono ("TALKY1: richiamo Prova ritorno").
"""
import pathlib, socket, subprocess, sys, time, uuid

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "audit"))
from talky1_prova import TIPO, decodifica, manda, ricevi, riga, risolvi, sfoglia  # noqa: E402

UID = "torna-" + uuid.uuid4().hex[:8]
srv = socket.create_server(("", 0))
annuncio = subprocess.Popen(["dns-sd", "-R", "Prova ritorno", TIPO, "local.", str(srv.getsockname()[1]), "proto=talky1",
                             f"uid={UID}", "name=Prova ritorno", "channel=public"], stdout=subprocess.DEVNULL)


def aspetta(secondi):
    """La prossima chiamata con un HELLO vero, None se non arriva."""
    fine = time.time() + secondi
    while (resta := fine - time.time()) > 0:
        srv.settimeout(resta)
        try:
            s = srv.accept()[0]
            manda(s, riga("HELLO", uid=UID, name="Prova ritorno", channel="public"))
            msg = decodifica(ricevi(s, 5))
            if msg and msg[0] == "HELLO":
                return s, msg[1].get("name")
            print("chiamata senza HELLO:", msg, flush=True)
        except TimeoutError:
            pass
        except OSError as e:
            print("chiamata caduta:", e, flush=True)


def chiama():
    for nome in sfoglia(4):
        host, porta, txt = risolvi(nome)
        if txt.get("proto") == "talky1" and txt.get("uid") != UID:
            try:
                s = socket.create_connection((host, porta), timeout=5)
            except OSError as e:
                print("non risponde:", nome, host, e, flush=True)
                continue
            manda(s, riga("HELLO", uid=UID, name="Prova ritorno", channel=txt.get("channel", "public")))
            msg = decodifica(ricevi(s, 5))
            return (s, msg[1].get("name")) if msg and msg[0] == "HELLO" else None


def chiusa(s):
    """Vero se l'altro lato risponde alla nostra chiusura con la sua."""
    s.shutdown(socket.SHUT_WR)
    s.settimeout(5)
    try:
        while s.recv(65536):
            pass
        return True
    except ConnectionError:
        return True
    except OSError:
        return False


try:
    prima = chiama()
    if not prima:
        sys.exit("NO   nessun telefono risponde: Talky e' aperta?")
    print("collegato:", prima[1], flush=True)
    time.sleep(3)
    bene = chiusa(prima[0])
    prima[0].close()
    print("OK   chiude anche lui" if bene else "NO   resta collegato a chi non c'e' piu'", flush=True)
    inizio = time.time()
    seconda = aspetta(15)
    print(f"OK   richiama dopo {time.time() - inizio:.0f} s" if seconda else "---  nessuna chiamata in 15 s: guarda il registro del telefono", flush=True)
    sys.exit(0 if bene else 1)
finally:
    annuncio.terminate()
