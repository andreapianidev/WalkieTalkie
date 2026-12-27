#!/usr/bin/env python3
"""Lingue di Talky: le tabelle di testi sono complete e coerenti in ogni lingua.

Guarda tutte le tabelle di iPhone, Mac, Watch e widget contro l'inglese:
chiavi mancanti o in piu', valori vuoti, segnaposto diversi (%@, %d, %1$d),
valori rimasti in inglese dove una traduzione esiste. Poi il progetto: ogni
cartella .lproj deve stare in knownRegions, la lingua di sviluppo e' l'inglese,
e nessun file Swift forza la lingua (AppleLanguages scritto dall'app).

Con --schermate <cartella> legge invece le schermate <lingua>.png fatte da
prova_lingue.sh e controlla che il titolo della prima pagina sia scritto
nella lingua giusta, e non in inglese.

Esce con 1 se trova errori, dopo averli elencati tutti.
Uso: python3 scripts/prove/lingue_testi.py [--schermate <cartella> <lettore>]
"""
import difflib
import subprocess
import unicodedata
import glob
import os
import re
import sys

RADICE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
os.chdir(RADICE)

TABELLE = [
    ("WalkieTalkie", "Localizable.strings"),
    ("WalkieTalkie", "InfoPlist.strings"),
    ("macTalky", "Localizable.strings"),
    ("TalkyWatch", "Watch.strings"),
    ("TalkyWatchWidgets", "WatchWidgets.strings"),
    ("TalkyWidgets", "Localizable.strings"),
    ("Shared/Tour", "Tour.strings"),
]

# Nomi del prodotto: restano uguali in ogni lingua, anche in giapponese.
# "WalkieTalkie" e' l'etichetta della modalita' accanto a "Radio": e' cosi'
# nelle schermate dello Store di ogni lingua, e cambiarla vuol dire rifarle.
UGUALI_OVUNQUE = {"settings.pro.title", "paywall.brand_label", "w_control_name", "walkie_talkie"}

# Parole che le lingue in alfabeto latino usano tali e quali all'inglese
# ("Radio" in tedesco, "Status" in indonesiano, "Error" in spagnolo). In
# giapponese, coreano, cinese e thai invece un valore inglese e' una
# traduzione mancante, e il controllo lo segnala.
UGUALI_IN_ALFABETO_LATINO = {
    "walkie_talkie", "theme.name.cyberpunk", "equalizer.preset.rock", "live_info_squelch",
    "theme.name.hacker", "theme.name.festival", "wr_radio", "radio_info_bitrate", "audio",
    "theme.name.aurora", "status", "genre", "offline", "online",
    "radio_info_genre", "radio_info_state", "radio_info_volume", "theme.name.stealth",
    "live_server", "live_band_local", "contact_subject_idea", "wr_stop", "version",
    "equalizer.title", "equalizer.preset.bass", "settings.personalization.equalizer.title",
    "live_info_signal", "theme.name.retro80s", "live_info_mode", "website", "error",
    "paywall.error_title", "private_channels.form.password_label", "paywall.link.privacy",
    "theme.name.ocean", "contact_subject_bug", "equalizer.preset.vocal", "notifications",
    "performance", "performance_title", "station", "live_info_distance", "contact_subject_chat",
    "w_intent_station", "w_prop_name", "w_prop_title", "tour.perk.eq.title", "tour.perk.sleep.title", "chat_title",
}
ALFABETO_LATINO = {"de", "es", "fr", "id", "it", "ms", "pl", "pt-BR", "tr", "vi"}
# Lingue dell'app, inglese compreso: russo e arabo dalla 4.3.1.
LINGUE_APP = 18

VOCE = re.compile(r'^\s*"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', re.M)
SEGNAPOSTO = re.compile(r"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(?:ll|l|h)?[@dDuUxXoOfeEgGcCsSpaAi]")


def leggi(percorso):
    voci = {}
    doppie = []
    for chiave, valore in VOCE.findall(open(percorso, encoding="utf-8").read()):
        if chiave in voci:
            doppie.append(chiave)
        voci[chiave] = valore
    return voci, doppie


def lingua_di(percorso):
    return os.path.basename(os.path.dirname(percorso))[: -len(".lproj")]


def segnaposto(testo):
    # Ordine non conta quando sono posizionali (%1$d %2$d), conta il tipo.
    return sorted(s[-1].lower().replace("i", "d") for s in SEGNAPOSTO.findall(testo.replace("%%", "")))


VOCE_SWIFT = re.compile(r'\.(\w+):\s*"((?:[^"\\]|\\.)*)"')
# Nelle tabelle Swift "20% a" e' testo, non un %a: niente flag "spazio".
SEGNAPOSTO_SWIFT = re.compile(r"%(?:\d+\$)?[-+#0]*\d*(?:\.\d+)?(?:ll|l|h)?[@dDiuUxXoOfeEgGcCsSpaA]")
NON_LATINE_MAC = {"ja", "ko", "th", "zhHans", "zhHant", "zh-Hans", "zh-Hant"}


def tabelle_mac():
    """Il Mac tiene i testi in tabelle Swift (MacString, OBString): una voce
    mancante ricade in silenzio sull'inglese, quindi si guardano anche quelle."""
    src = open("macTalky/UI/MacStrings.swift", encoding="utf-8").read()
    yield "MacString", {n: dict(VOCE_SWIFT.findall(c)) for n, c in
                        re.findall(r"private static let (\w+): \[MacString: String\] = \[(.*?)\n    \]", src, re.S)}
    ob = open("macTalky/UI/OnboardingView.swift", encoding="utf-8").read()
    ob = re.search(r"private static let table: \[String: \[OBString: String\]\] = \[(.*?)\n    \]", ob, re.S).group(1)
    yield "OBString", {l: dict(VOCE_SWIFT.findall(c)) for l, c in re.findall(r'^\s{8}"([\w-]+)": \[(.*?)^\s{8}\],', ob, re.S | re.M)}


def controlla_mac(errori):
    for nome, tabelle in tabelle_mac():
        base = tabelle.get("en")
        if not base or len(tabelle) < LINGUE_APP:
            errori.append(f"{nome}: trovate {len(tabelle)} lingue invece di {LINGUE_APP}")
            continue
        for lingua, voci in tabelle.items():
            if lingua == "en":
                continue
            for k in sorted(set(base) - set(voci)):
                errori.append(f"{nome}[{lingua}]: manca {k}")
            for k, valore in voci.items():
                if k in base and sorted(SEGNAPOSTO_SWIFT.findall(valore)) != sorted(SEGNAPOSTO_SWIFT.findall(base[k])):
                    errori.append(f"{nome}[{lingua}]: {k} ha segnaposto diversi dall'inglese")
                if not valore.strip():
                    errori.append(f"{nome}[{lingua}]: {k} e' vuota")
                if lingua in NON_LATINE_MAC and valore == base.get(k) and re.search(r"[a-z]{4,}", valore):
                    errori.append(f"{nome}[{lingua}]: {k} e' rimasta in inglese: \"{valore}\"")


def main():
    errori = []
    controlla_mac(errori)
    lingue_viste = set()

    for cartella, nome in TABELLE:
        inglese = f"{cartella}/en.lproj/{nome}"
        if not os.path.exists(inglese):
            errori.append(f"{inglese}: manca la tabella inglese")
            continue
        base, doppie = leggi(inglese)
        for k in doppie:
            errori.append(f"{inglese}: chiave doppia {k}")
        for percorso in sorted(glob.glob(f"{cartella}/*.lproj/{nome}")):
            lingua = lingua_di(percorso)
            lingue_viste.add(lingua)
            if lingua == "en":
                continue
            voci, doppie = leggi(percorso)
            for k in doppie:
                errori.append(f"{percorso}: chiave doppia {k}")
            for k in sorted(set(base) - set(voci)):
                errori.append(f"{percorso}: manca {k}")
            for k in sorted(set(voci) - set(base)):
                errori.append(f"{percorso}: chiave in piu' {k}")
            for k, valore in voci.items():
                if k not in base:
                    continue
                if not valore.strip():
                    errori.append(f"{percorso}: {k} e' vuota")
                if segnaposto(valore) != segnaposto(base[k]):
                    errori.append(f"{percorso}: {k} ha segnaposto {segnaposto(valore)}, l'inglese {segnaposto(base[k])}")
                if valore == base[k] and re.search(r"[A-Za-z]{4,}", valore):
                    ammessa = k in UGUALI_OVUNQUE or (lingua in ALFABETO_LATINO and k in UGUALI_IN_ALFABETO_LATINO)
                    if not ammessa:
                        errori.append(f"{percorso}: {k} e' rimasta in inglese: \"{valore}\"")
        # Ogni lingua dell'app deve avere tutte le tabelle del bersaglio.
        lingue_tabella = {lingua_di(p) for p in glob.glob(f"{cartella}/*.lproj/{nome}")}
        lingue_bersaglio = {lingua_di(p + "/x") for p in glob.glob(f"{cartella}/*.lproj")}
        for l in sorted(lingue_bersaglio - lingue_tabella):
            errori.append(f"{cartella}/{l}.lproj: manca {nome}")

    pbx = open("WalkieTalkie.xcodeproj/project.pbxproj", encoding="utf-8").read()
    regioni = re.search(r"knownRegions = \((.*?)\);", pbx, re.S)
    regioni = {r.strip().strip('"') for r in regioni.group(1).split(",") if r.strip()} if regioni else set()
    for l in sorted(lingue_viste - regioni):
        errori.append(f"project.pbxproj: {l} non e' in knownRegions")
    if "developmentRegion = en;" not in pbx:
        errori.append("project.pbxproj: la lingua di sviluppo non e' l'inglese")

    for percorso in glob.glob("**/*.swift", recursive=True):
        if percorso.startswith(("Android/", "scripts/")):
            continue
        testo = open(percorso, encoding="utf-8", errors="replace").read()
        if re.search(r'set\([^)]*forKey:\s*"AppleLanguages"', testo):
            errori.append(f"{percorso}: l'app scrive AppleLanguages, cioe' forza una lingua")

    for e in errori:
        print("ERRORE ", e)
    tabelle = len(TABELLE)
    print(f"{len(lingue_viste)} lingue, {tabelle} tabelle: {len(errori)} errori")
    return 1 if errori else 0


# Lingue di Vision da provare per ogni lingua dell'app: malese e indonesiano
# Vision non li conosce e si leggono con l'inglese.
VISION = {"de": "de-DE", "en": "en-US", "es": "es-ES", "fr": "fr-FR", "it": "it-IT", "ja": "ja-JP",
          "ko": "ko-KR", "pl": "pl-PL", "pt-BR": "pt-BR", "th": "th-TH", "tr": "tr-TR", "vi": "vi-VT",
          "zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant", "id": "en-US", "ms": "en-US", "ru": "ru-RU", "ar": "ar-SA"}


def piatto(testo):
    testo = unicodedata.normalize("NFKD", testo.replace("\\n", " ")).lower()
    return "".join(c for c in testo if c.isalnum())


def somiglianza(atteso, letto):
    """Quanto il testo atteso compare nella schermata, da 0 a 1: il miglior
    allineamento su una finestra lunga quanto l'atteso."""
    a, b = piatto(atteso), piatto(letto)
    if not a:
        return 0.0
    if a in b:
        return 1.0
    meglio = 0.0
    for i in range(0, max(1, len(b) - len(a) + 1)):
        meglio = max(meglio, difflib.SequenceMatcher(None, a, b[i:i + len(a) + 3]).ratio())
    return meglio


def schermate(cartella, lettore):
    errori = []
    inglese, _ = leggi("Shared/Tour/en.lproj/Tour.strings")
    for png in sorted(glob.glob(f"{cartella}/*.png")):
        lingua = os.path.basename(png)[:-4]
        voci, _ = leggi(f"WalkieTalkie/{lingua}.lproj/Localizable.strings")
        ascolto = leggi(f"Shared/Tour/{lingua}.lproj/Tour.strings")[0]["onboarding_listen_title"]
        letto = subprocess.run([lettore, png, VISION[lingua], "en-US"], capture_output=True, text=True).stdout
        titolo = somiglianza(ascolto, letto)
        bottone = somiglianza(voci["onboarding_continue"], letto)
        in_inglese = lingua != "en" and somiglianza(inglese["onboarding_listen_title"], letto) >= 0.8
        ok = titolo >= 0.8 and bottone >= 0.8 and not in_inglese
        print(f"{'ok    ' if ok else 'ERRORE'} {lingua:8} titolo {titolo:.2f}, bottone {bottone:.2f}"
              f"{', ma in inglese' if in_inglese else ''}  ({ascolto})")
        if not ok:
            errori.append(lingua)
            print("        letto: " + " | ".join(letto.split("\n")[:12]))
    print(f"{len(glob.glob(cartella + '/*.png'))} schermate: {len(errori)} sbagliate")
    return 1 if errori else 0


if __name__ == "__main__":
    if len(sys.argv) == 4 and sys.argv[1] == "--schermate":
        sys.exit(schermate(sys.argv[2], sys.argv[3]))
    sys.exit(main())
