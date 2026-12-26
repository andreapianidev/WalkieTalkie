#!/usr/bin/env python3
"""Prova i messaggi scritti nelle stanze private di Talky sul server vero.

A e B entrano con lo stesso codice, X resta nella radice senza codice. Controlla
che il testo di A arrivi a B e non a X, che X non possa scrivere nella stanza, e
che accenti, faccine e i segni < > & scritti come entita' passino uguali.

Uso:  python3 scripts/audit/stanze_testo_prova.py      (esce con 1 se qualcosa fallisce)
"""
import html
from pathlib import Path

# Il telefono finto e' quello di stanze_prova.py, che pero' all'import farebbe tutte le sue prove.
altra = Path(__file__).resolve().with_name("stanze_prova.py")
exec(compile(altra.read_text().split('\nprint("codice di prova"')[0], str(altra), "exec"))


def dentro(chi, tok):
    chi.pump(2)
    risposta = chi.ask_room(tok) or ""
    canale = chi.cid(risposta.split()[-1]) if risposta.startswith("ok ") else None
    if canale is not None:
        chi.send(9, f_int(1, chi.me) + f_int(5, canale))
        chi.pump(1.5)
    return canale


def scrivi(chi, canale, testo):
    chi.send(11, f_int(3, canale) + f_str(5, html.escape(testo, quote=False)))


a, b, x = (C("testo%s-%d" % (n, secrets.randbelow(1000)), t) for n, t in (("A", [token]), ("B", [token]), ("X", [])))
canale = dentro(a, token)
check("A e B nella stessa stanza", canale is not None and dentro(b, token) == canale)
x.pump(2)

for testo in ("Ciao, arrivo fra 5 minuti!", "Perché no? 你好 สวัสดี مرحبا 👨‍👩‍👧", "3 < 5 & 7 > 2 <b>non grassetto</b>", "così " * 100):
    prima = len(b.texts)
    scrivi(a, canale, testo)
    b.pump(1.5)
    arrivati = [html.unescape(t) for s, t in b.texts[prima:] if s == a.me]
    check("arriva uguale: " + testo[:30], [t.strip() for t in arrivati] == [testo.strip()], repr(arrivati)[:120])

x.pump(1)
check("X senza codice non legge niente", not x.texts, str(x.texts))
a.pump(0.5)
prima = len(a.texts)
scrivi(x, canale, "intruso")
a.pump(1.5); x.pump(0.5)
check("X senza codice non scrive nella stanza", len(a.texts) == prima and bool(x.denied), str(x.denied))
print("\n%d prove su %d riuscite" % (sum(results), len(results)))
sys.exit(0 if all(results) else 1)
