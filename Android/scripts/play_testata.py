#!/usr/bin/env python3
"""La testata 1024x500 della scheda Google Play in ogni lingua: cosa fa l'app a sinistra, il walkie-talkie collegato a destra.

    scripts/play_testata.py          dopo schermata_walkie.py, che fa la schermata 0-walkie.png di ogni lingua

I titoli sono l'inizio della prima sezione della descrizione (store/testi).
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

QUI = Path(__file__).resolve().parent
IMMAGINI = QUI.parent / "store/immagini"
SISTEMA = Path("/System/Library/Fonts")
GIALLO, NERO = (255, 214, 0), (0, 0, 0)
K = 2
TITOLI = {
    "ar": ["ووكي توكي", "بدون إنترنت"], "de-DE": ["Walkie-Talkie", "ohne Internet"], "en-US": ["Walkie-talkie", "without internet"],
    "es-ES": ["Walkie talkie", "sin internet"], "fr-FR": ["Talkie-walkie", "sans internet"], "id": ["Walkie talkie", "tanpa internet"],
    "it-IT": ["Walkie talkie", "senza internet"], "ja-JP": ["インターネット不要の", "トランシーバー"], "ko-KR": ["인터넷 없이", "쓰는 무전기"],
    "ms": ["Walkie talkie", "tanpa internet"], "pl-PL": ["Krótkofalówka", "bez internetu"], "pt-BR": ["Walkie talkie", "sem internet"],
    "ru-RU": ["Рация", "без интернета"], "th": ["วอล์กกี้ทอล์กกี้", "ไม่ใช้อินเทอร์เน็ต"], "tr-TR": ["İnternetsiz", "walkie-talkie"],
    "vi": ["Bộ đàm không cần", "internet"], "zh-CN": ["无需互联网的", "对讲机"], "zh-TW": ["免網路", "對講機"]}
CARATTERI = {"ar": ("SFArabicRounded.ttf", 0), "ja-JP": ("ヒラギノ角ゴシック W8.ttc", 0), "ko-KR": ("AppleSDGothicNeo.ttc", 14),
             "zh-CN": ("Hiragino Sans GB.ttc", 2), "zh-TW": ("Hiragino Sans GB.ttc", 2), "th": ("Supplemental/SukhumvitSet.ttc", 5)}


def carattere(lingua, corpo):
    nome, indice = CARATTERI.get(lingua, ("SFNSRounded.ttf", 0))
    font = ImageFont.truetype(str(SISTEMA / nome), corpo, index=indice)
    if nome.startswith("SF"):
        font.set_variation_by_axes([900 if a["name"] == b"Weight" else a["default"] for a in font.get_variation_axes()])
    return font


def telefono(schermata, larghezza):
    foto = Image.open(schermata).convert("RGB")
    foto = foto.resize((larghezza, larghezza * foto.height // foto.width), Image.LANCZOS)
    bordo = 9 * K
    corpo = Image.new("RGBA", (foto.width + 2 * bordo, foto.height + 2 * bordo))
    ImageDraw.Draw(corpo).rounded_rectangle((0, 0, corpo.width - 1, corpo.height - 1), 38 * K, NERO)
    sagoma = Image.new("L", foto.size, 0)
    ImageDraw.Draw(sagoma).rounded_rectangle((0, 0, foto.width - 1, foto.height - 1), 30 * K, 255)
    corpo.paste(foto, (bordo, bordo), sagoma)
    return corpo


icona = Image.open(QUI.parent.parent / "WalkieTalkie/Assets.xcassets/AppIcon.appiconset/1024.png").convert("RGB")
# La radiolina dell'icona, senza il suo fondo che e' lo stesso giallo.
radiolina = icona.crop((280, 130, 744, 895)).resize((97 * K, 160 * K), Image.LANCZOS)
for lingua, righe in TITOLI.items():
    testata = Image.new("RGB", (1024 * K, 500 * K), GIALLO)
    d = ImageDraw.Draw(testata)
    schermata = next(p for n in ("0-walkie.png", "4-walkie.png") if (p := IMMAGINI / lingua / "phoneScreenshots" / n).exists())
    # Il telefono esce dal bordo in basso: si vedono display, tasti e pulsante per parlare.
    apparecchio = telefono(schermata, 300 * K)
    testata.paste(apparecchio, (656 * K, -72 * K), apparecchio)
    testata.paste(radiolina, (62 * K, 52 * K))
    d.text((176 * K, 140 * K), "Talky", NERO, carattere("en-US", 64 * K), anchor="lm")
    corpo = 66 * K
    while max(d.textlength(r, carattere(lingua, corpo)) for r in righe) > 548 * K:
        corpo -= 2
    for i, riga in enumerate(righe):
        d.text((64 * K, 292 * K + round(i * corpo * 1.18)), riga, NERO, carattere(lingua, corpo), anchor="lm")
    fuori = IMMAGINI / lingua / "featureGraphic/1.png"
    fuori.parent.mkdir(parents=True, exist_ok=True)
    testata.resize((1024, 500), Image.LANCZOS).save(fuori)
print(len(TITOLI), "testate")
