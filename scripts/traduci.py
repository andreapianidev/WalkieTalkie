#!/usr/bin/env python3
"""Traduce con Sonnet le chiavi che mancano nei .strings di Talky: quelli dell'iPhone, la tabella Tour comune al Mac e l'Apple Watch.

    python3 scripts/traduci.py            traduce cio' che manca rispetto all'inglese e all'italiano
    python3 scripts/traduci.py --mancano  elenca soltanto

Italiano e inglese si scrivono a mano. Per le altre lingue ogni risposta passa i controlli (chiavi,
segnaposto, lineette, alfabeto, inglese rimasto) prima di finire nel file, e si salva lingua per
lingua: se si ferma, al giro dopo riparte da quelle che mancano. Si ferma oltre TETTO token."""
import json, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

RADICE = Path(__file__).resolve().parent.parent
TABELLE = (("WalkieTalkie", "Localizable.strings"), ("Shared/Tour", "Tour.strings"),
           ("TalkyWatch", "Watch.strings"), ("TalkyWatch", "InfoPlist.strings"))
TETTO = 200_000
VOCE = re.compile(r'^"((?:[^"\\]|\\.)+)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;', re.M)
SEGNO = re.compile(r"%(?:\d+\$)?(?:lld|@|d|f)|%%")
ALFABETO = {"ar": "\u0600-\u06ff", "ja": "\u3040-\u30ff\u4e00-\u9fff", "ko": "\uac00-\ud7af", "ru": "\u0400-\u04ff",
            "th": "\u0e00-\u0e7f", "zh-Hans": "\u4e00-\u9fff", "zh-Hant": "\u4e00-\u9fff"}
CONTESTO = ("Talky is an iPhone app: internet radio stations, live CB/shortwave/POC listening from real receivers, and a "
            "walkie-talkie between nearby phones that both have Talky. Private rooms let invited people talk over the internet, "
            "also from an Apple Watch. Its paid version is called Talky Pro.")


def voci(lingua, cartella, tabella):
    return dict(VOCE.findall((RADICE / cartella / f"{lingua}.lproj" / tabella).read_text()))


def difetto(lingua, inglese, testo):
    if not isinstance(testo, str) or not testo.strip():
        return "vuota"
    if sorted(SEGNO.findall(inglese)) != sorted(SEGNO.findall(testo)):
        return "segnaposto"
    if re.search("[\u2013\u2014]", testo):
        return "lineetta"
    if lingua in ALFABETO and not re.search(f"[{ALFABETO[lingua]}]", testo):
        return "alfabeto"
    if len(inglese) > 12 and testo == inglese:
        return "rimasta in inglese"
    return None


def sonnet(lingua, blocco, esempi):
    richiesta = (f"{CONTESTO}\n\nTranslate these interface texts into the language with code {lingua}. Informal, natural, "
                 "short: buttons and titles have little room. Arabic is Modern Standard Arabic, never dialect; Japanese uses the polite form. Keep Talky, Talky Pro, Apple Watch, iPhone, SCAN, CB, HF, POC, Wi-Fi, Bluetooth and "
                 "every placeholder (%d, %@, %%) as they are. Never use the characters U+2014 or U+2013. The app already "
                 f"speaks like this, keep the same words and form of address:\n{json.dumps(esempi, ensure_ascii=False)}\n\n"
                 "Each text comes in English and Italian. Answer with a JSON object only, same keys, translated strings as "
                 f"values:\n{json.dumps(blocco, ensure_ascii=False, indent=1)}")
    esito = subprocess.run(["claude", "-p", "--model", "claude-sonnet-5-6", "--output-format", "json", "--tools", "",
                            "--strict-mcp-config", "--setting-sources", ""], input=richiesta, text=True,
                           capture_output=True, timeout=400, check=True)
    risposta = json.loads(esito.stdout)
    uso = risposta["usage"]
    corpo = risposta["result"]
    testi = json.JSONDecoder().raw_decode(corpo, corpo.index("{"))[0]
    # Con un testo solo Sonnet a volte mette come chiave la lingua.
    if len(blocco) == 1 and len(testi) == 1:
        testi = dict(zip(blocco, testi.values()))
    return testi, uso["input_tokens"] + uso["output_tokens"]


def completa(posto, tabella, spesi):
    """Una tabella in tutte le lingue: restituisce (testi rimasti fuori, token spesi finora)."""
    en, it = voci("en", posto, tabella), voci("it", posto, tabella)
    if set(en) ^ set(it):
        print("solo in inglese o solo in italiano:", sorted(set(en) ^ set(it)))
    lavori = []
    for cartella in sorted((RADICE / posto).glob("*.lproj")):
        lingua = cartella.stem
        if lingua in ("en", "it", "Base"):
            continue
        sue = voci(lingua, posto, tabella)
        mancano = [k for k in en if k in it and k not in sue]
        if not mancano or "--mancano" in sys.argv:
            if mancano:
                print(tabella, lingua, len(mancano), mancano)
            continue
        esempi = {en[k]: sue[k] for k in ("onboarding_two_talky_body", "paywall.plan.lifetime_detail",
                                          "invite_button_short", "voice_someone", "voice_another", "hear_again", "live_pro_free_message", "onboarding_two_talky_range", "paywall.focus.live.subtitle") if k in sue and k in en}
        lavori.append((lingua, cartella, mancano, esempi))

    def lingua_intera(lavoro):
        lingua, cartella, mancano, esempi = lavoro
        nonlocal spesi
        for giro in range(3):
            if not mancano or spesi > TETTO:
                break
            fatte, token = sonnet(lingua, {k: {"en": en[k], "it": it[k]} for k in mancano}, esempi)
            spesi += token
            buone = {}
            for k in mancano:
                perche = difetto(lingua, en[k], fatte.get(k))
                if perche:
                    print(f"  {lingua} {k}: {perche}: {fatte.get(k)!r}")
                else:
                    buone[k] = fatte[k].replace('\\"', '"').replace('"', '\\"').replace("\n", "\\n")
            with open(cartella / tabella, "a") as f:
                f.writelines(f'"{k}" = "{v}";\n' for k, v in buone.items())
            mancano = [k for k in mancano if k not in buone]
        print(f"{lingua}: ne mancano {len(mancano)}, token spesi finora {spesi}")
        return len(mancano)

    # Ogni lingua scrive solo il suo file: quattro insieme.
    with ThreadPoolExecutor(4) as gruppo:
        falliti = sum(gruppo.map(lingua_intera, lavori))
    return falliti, spesi


def main():
    falliti, spesi = 0, 0
    for posto, tabella in TABELLE:
        rimasti, spesi = completa(posto, tabella, spesi)
        falliti += rimasti
    sys.exit(1 if falliti else 0)


if __name__ == "__main__":
    main()
