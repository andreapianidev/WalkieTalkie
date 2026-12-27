#!/usr/bin/env python3
# creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - rete_che_cade.py
# Passa i byte al server delle stanze, cosi' com'e' cifrato. Finche' esiste il file
# dato chiude tutto e non lascia entrare nessuno: e' la rete che manca, senza
# staccare quella del Mac.   rete_che_cade.py <porta locale> <host> <porta> <file>
import os, socket, sys, threading, time

porta, host, dove, spento = int(sys.argv[1]), sys.argv[2], int(sys.argv[3]), sys.argv[4]
aperti = set()

def chiudi(s):
    aperti.discard(s)
    try: s.shutdown(socket.SHUT_RDWR)
    except OSError: pass
    s.close()

def passa(da, a):
    try:
        while (b := da.recv(65536)): a.sendall(b)
    except OSError: pass
    chiudi(da); chiudi(a)

def guardia():
    while True:
        if os.path.exists(spento):
            for s in list(aperti): chiudi(s)
        time.sleep(0.2)

threading.Thread(target=guardia, daemon=True).start()
ascolto = socket.create_server(("127.0.0.1", porta))
while True:
    app, _ = ascolto.accept()
    if os.path.exists(spento):
        app.close(); continue
    server = socket.create_connection((host, dove), 10)
    server.settimeout(None)
    aperti.update((app, server))
    for coppia in ((app, server), (server, app)): threading.Thread(target=passa, args=coppia, daemon=True).start()
