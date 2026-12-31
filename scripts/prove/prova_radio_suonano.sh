#!/bin/bash
# Suona tutte le radio del catalogo in un'app minuscola con le stesse regole di
# rete di Talky. Un server puo' rispondere a curl e restare muto nell'app.
# Da lanciare da sola: con altro traffico in corso le piu' lente risultano mute.
set -euo pipefail
cd "$(dirname "$0")/../.."
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
a="$d/ProvaRadio.app/Contents"; mkdir -p "$a/MacOS"
swiftc -O -o "$a/MacOS/suona" scripts/prove/radio_suonano.swift
python3 - "$a" <<'PY'
import plistlib, re, subprocess, sys
a = sys.argv[1]
regole = plistlib.load(open("WalkieTalkie/Info.plist", "rb"))["NSAppTransportSecurity"]
plistlib.dump({"CFBundleIdentifier": "prova.radio.ats", "CFBundleExecutable": "suona", "CFBundlePackageType": "APPL",
               "LSUIElement": True, "NSAppTransportSecurity": regole}, open(a + "/Info.plist", "wb"))
subprocess.run(["codesign", "-s", "-", "--force", a.removesuffix("/Contents")], check=True, capture_output=True)
radio = {u: (i, n) for i, n, u in re.findall(r'RadioStation\(id: (\d+), name: "([^"]*)".*?streamURL: "([^"]+)', open("Shared/RealRadio/RadioManager.swift").read())}

def mute(indirizzi, insieme):
    giri = [subprocess.Popen([a + "/MacOS/suona"] + indirizzi[i::insieme], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)
            for i in range(insieme) if indirizzi[i::insieme]]
    righe = [r for g in giri for r in g.communicate()[0].splitlines()]
    return [r.split()[1] for r in righe if r.startswith("MUTA")]

tutte, dubbie = list(radio), []
for i in range(0, len(tutte), 84):
    dubbie += mute(tutte[i:i + 84], 6)
restano = [u for i in range(0, len(dubbie), 6) for u in mute(dubbie[i:i + 6], 1)]
print(len(tutte), "radio,", len(restano), "mute due volte")
for u in restano:
    print(" ", *radio[u], u)
sys.exit(len(restano) > 3)
PY
