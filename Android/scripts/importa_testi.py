#!/usr/bin/env python3
"""Porta in Android i testi gia' tradotti dell'app iOS.

Le traduzioni si scrivono una volta sola, nei .strings di iOS. Qui diventano
res/values*/strings_ios.xml, con questi nomi:

    WalkieTalkie/Localizable.strings   "paywall.title"      -> R.string.ios_paywall_title
    Shared/Tour/Tour.strings           "tour.perk.live..."  -> R.string.tour_perk_live_...
    TalkyWidgets/Localizable.strings   "widget.x"           -> R.string.wid_widget_x

    scripts/importa_testi.py              tutte le chiavi (mentre si scrive)
    scripts/importa_testi.py --solo-usati solo quelle citate nel codice (prima del commit)
                                          (quelli che iOS ha tolto e Android usa ancora restano)
    scripts/importa_testi.py --cerca "Sleep"   trova la chiave dal testo inglese
"""
import json, re, subprocess, sys
from pathlib import Path

ANDROID = Path(__file__).resolve().parent.parent
REPO = ANDROID.parent
RES = ANDROID / "app/src/main/res"
SOURCES = [(REPO / "WalkieTalkie", "Localizable", "ios_"),
           (REPO / "Shared/Tour", "Tour", ""),
           (REPO / "TalkyWidgets", "Localizable", "wid_")]
LOCALES = {"en": "values", "ar": "values-ar", "de": "values-de", "es": "values-es", "fr": "values-fr",
           "id": "values-in", "it": "values-it", "ja": "values-ja", "ko": "values-ko", "ms": "values-ms",
           "pl": "values-pl", "pt-BR": "values-pt-rBR", "ru": "values-ru", "th": "values-th",
           "tr": "values-tr", "vi": "values-vi", "zh-Hans": "values-zh-rCN", "zh-Hant": "values-zh-rTW"}
# Testi veri solo su iOS: li' l'ascolto gratis e' di 10 minuti al giorno, su
# Android di 5 (FreeMinutes.kt). Resta la riga che c'e'.
KEPT = {"tour_perk_live_detail"}
SPEC = re.compile(r"%(?:(\d+)\$)?([-+ 0#]*\d*(?:\.\d+)?)(@|l{0,2}[dui]|l{0,2}[fg]|[cs])")


def name_for(prefix, key):
    return (prefix + re.sub(r"[^a-z0-9]+", "_", key.lower())).strip("_")


def convert(text):
    count = 0

    def spec(m):
        nonlocal count
        count += 1
        kind = {"@": "s", "s": "s", "c": "c"}.get(m[3]) or ("f" if m[3][-1] in "fg" else "d")
        return f"%{m[1] or count}${m[2]}{kind}"

    text = SPEC.sub(spec, text.replace("%%", "\0"))
    text = text.replace("\0", "%%" if count else "%")
    text = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    text = text.replace("\\", "\\\\").replace("'", "\\'").replace('"', '\\"').replace("\n", "\\n")
    if text[:1] in "@?":
        text = "\\" + text
    return f'"{text}"' if text != text.strip() or "  " in text else text


def read(path):
    out = subprocess.run(["plutil", "-convert", "json", "-o", "-", str(path)], capture_output=True, check=True)
    return json.loads(out.stdout)


def load(lang):
    names = {}
    for folder, table, prefix in SOURCES:
        path = folder / f"{lang}.lproj" / f"{table}.strings"
        if path.is_file():
            for key, text in read(path).items():
                names.setdefault(name_for(prefix, key), text)
    return names


def used():
    code = [p.read_text() for ext in ("*.kt", "*.xml") for p in (ANDROID / "app/src").rglob(ext)
            if p.name != "strings_ios.xml"]
    return set(re.findall(r"(?:R\.string\.|@string/)(\w+)", "\n".join(code)))


def imported(path):
    """Le righe gia' importate, per nome."""
    if not path.is_file():
        return {}
    return {m[1]: m[0] for m in re.finditer(r'^    <string name="(\w+)">.*</string>$', path.read_text(), re.M)}


def main():
    english = load("en")
    if "--cerca" in sys.argv:
        needle = sys.argv[sys.argv.index("--cerca") + 1].lower()
        for name, text in sorted(english.items()):
            if needle in text.lower() or needle in name:
                print(f"R.string.{name}\t{text!r}")
        return
    in_code = used()
    wanted = set(english) & in_code if "--solo-usati" in sys.argv else set(english)
    for lang, folder in LOCALES.items():
        texts = load(lang)
        only_here = {name: line for name, line in imported(RES / folder / "strings_ios.xml").items()
                     if name in in_code and (name not in english or name in KEPT)}
        lines = ["<resources>", "    <!-- Generato da scripts/importa_testi.py: non si modifica a mano. -->"]
        for name in sorted(wanted | set(only_here)):
            if name in only_here:
                lines.append(only_here[name])
            elif name in texts:
                lines.append(f'    <string name="{name}">{convert(texts[name])}</string>')
        (RES / folder).mkdir(exist_ok=True)
        (RES / folder / "strings_ios.xml").write_text("\n".join(lines + ["</resources>", ""]))
        missing = [n for n in wanted if n not in texts]
        print(f"{folder}: {len(lines) - 2} testi" + (f", mancano {len(missing)}: {missing[:5]}" if missing else ""))


main()
