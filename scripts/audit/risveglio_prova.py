#!/usr/bin/env python3
"""Prova l'invio Firebase del custode delle stanze, senza toccare il server.

Usa lo stesso Pusher di talky_rooms.py con l'account di servizio del vault e un
gettone inventato: Google deve accettare le credenziali e dire che il gettone
non esiste. Un 401 o un 403 vuol dire che l'account non puo' mandare notifiche.
Con un gettone vero come argomento (e l'impronta della stanza) la notifica parte.

Uso:  python3 scripts/audit/risveglio_prova.py [gettone impronta]     (serve PyJWT)
"""
import os, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "server"))
os.environ.setdefault("TALKY_MUMBLE_SUPERUSER_PASSWORD", "-")
os.environ.setdefault("FCM_KEY_PATH", os.path.expanduser("~/.secrets/talky-fcm-service-account.json"))
import talky_rooms

righe = []
talky_rooms.log = lambda *a: righe.append(" ".join(map(str, a)))
pusher = talky_rooms.Pusher()
assert pusher.fcm, "account di servizio non letto"
vero = len(sys.argv) == 3
pusher.send_fcm(*(sys.argv[1:] if vero else ["x" * 152, "0" * 16]), "Prova")
time.sleep(6)
print("\n".join(righe) or "accettata")
buono = not righe if vero else len(righe) == 1 and ("INVALID_ARGUMENT" in righe[0] or "UNREGISTERED" in righe[0])
print("OK" if buono else "NO")
sys.exit(not buono)
