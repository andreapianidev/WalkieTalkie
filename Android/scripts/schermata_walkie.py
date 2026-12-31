#!/usr/bin/env python3
"""La prima schermata della scheda Google Play: il walkie-talkie con due telefoni collegati, in 18 lingue e tre formati.

    scripts/schermata_walkie.py [lingue...]          su emulator-5580, o SERIE=<seriale>; FORMATO=<uno solo> per rifarne uno

I due telefoni li fa questo script: parlano TALKY1 (docs/TALKY1.md) con l'app vera attraverso adb forward, perche' nella
rete dell'emulatore Bonjour non arriva. Serve la Debug installata, col primo avvio gia' fatto.
"""
import os, re, socket, struct, subprocess, sys, threading, time
from pathlib import Path

ADB = [str(Path.home() / "Library/Android/sdk/platform-tools/adb"), "-s", os.environ.get("SERIE", "emulator-5580")]
APP = "com.immaginet.talky.android"
QUI = Path(__file__).resolve().parent
IMMAGINI = QUI.parent / "store/immagini"
FORMATI = {"phoneScreenshots": "wm size 1080x2400; wm density 420", "sevenInchScreenshots": "wm size 1200x1920; wm density 320",
           "tenInchScreenshots": "wm size 1600x2560; wm density 320"}
if solo := os.environ.get("FORMATO"):
    FORMATI = {solo: FORMATI[solo]}
VERDE = (52, 199, 89)


def shell(comando):
    return subprocess.run(ADB + ["shell", comando], capture_output=True, text=True, timeout=60).stdout


def porta():
    """La porta su cui l'app aspetta gli altri telefoni: in ascolto (0A) e sua di utente."""
    uid = re.search(r"uid:(\d+)", shell(f"pm list packages -U {APP}")).group(1)
    for riga in shell("cat /proc/net/tcp /proc/net/tcp6").splitlines():
        campi = riga.split()
        if len(campi) > 7 and campi[3] == "0A" and campi[7] == uid:
            return int(campi[1].split(":")[1], 16)


def telefono(uid, nome):
    """Resta collegato finche' lo script gira; se l'app chiude o cambia porta, richiama."""
    while True:
        try:
            aperta = porta()
            if not aperta:
                raise OSError("l'app non e' in ascolto")
            locale = subprocess.run(ADB + ["forward", "tcp:0", f"tcp:{aperta}"], capture_output=True, text=True).stdout.strip()
            try:
                with socket.create_connection(("127.0.0.1", int(locale)), timeout=5) as s:
                    saluto = f"TALKY1|HELLO|uid={uid}|name={nome}|channel=public\n".encode()
                    s.sendall(struct.pack(">I", len(saluto)) + saluto)
                    s.settimeout(None)
                    while s.recv(65536):
                        pass
            finally:
                subprocess.run(ADB + ["forward", "--remove", f"tcp:{locale}"], capture_output=True)
        except (OSError, ValueError):
            pass
        time.sleep(1)


def collegata(png):
    """La spia dell'app: nella scheda in alto il punto e' verde solo con qualcuno collegato, a destra o, in arabo, a sinistra.
    Sotto, "nessun errore" e' verde: una riga rossa ("nessuna rete Wi-Fi") non va in vetrina."""
    from PIL import Image
    foto = Image.open(png).convert("RGB")
    scheda = foto.crop((0, int(foto.height * .1), foto.width, int(foto.height * .42)))
    lato = scheda.width // 4
    verdi = max(sum(max(abs(a - b) for a, b in zip(p, VERDE)) < 30 for p in scheda.crop(bordo).resize((180, 180)).get_flattened_data())
                for bordo in ((0, 0, lato, scheda.height), (scheda.width - lato, 0, scheda.width, scheda.height)))
    rossi = sum(r > 220 and g < 110 and b < 110 for r, g, b in scheda.get_flattened_data())
    return verdi > 15 and rossi < 40


lingue = sys.argv[1:] or sorted(p.stem for p in (QUI.parent / "store/testi").glob("*.json"))
shell("settings put global device_name Android; settings put global sysui_demo_allowed 1; "
      "settings put system accelerometer_rotation 0; settings put system user_rotation 0")
for c in ("exit", "enter", "clock -e hhmm 0941", "battery -e level 100 -e plugged false", "network -e wifi show -e level 4 -e fully true",
          "network -e mobile hide", "notifications -e visible false"):
    shell(f"am broadcast -a com.android.systemui.demo -e command {c}")
for uid, nome in (("a1b2c3d4-prova", "iPhone"), ("e5f6a7b8-prova", "Pixel")):
    threading.Thread(target=telefono, args=(uid, nome), daemon=True).start()
mancate = []
for formato, misura in FORMATI.items():
    shell(f"{misura}; am force-stop {APP}; am start -W -n {APP}/com.immaginet.talky.MainActivity "
          "-a android.intent.action.VIEW -d talky://walkie/channel")
    time.sleep(6)
    for lingua in lingue:
        shell(f"cmd locale set-app-locales {APP} --user 0 --locales {lingua}")
        dove = IMMAGINI / lingua / formato / "0-walkie.png"
        dove.parent.mkdir(parents=True, exist_ok=True)
        for _ in range(8):
            time.sleep(1.5)
            dove.write_bytes(subprocess.run(ADB + ["exec-out", "screencap", "-p"], capture_output=True, timeout=60).stdout)
            if collegata(dove):
                break
        else:
            mancate.append(f"{lingua} {formato}")
    print(formato, len(lingue), "lingue", flush=True)
shell("wm size reset; wm density reset")
print("senza collegamento:", mancate or "nessuna")
sys.exit(bool(mancate))
