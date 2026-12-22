"""Icona 512 e testata 1024x500 della scheda Google Play, dai disegni dell'app.

    python3 scripts/play_immagini.py <schermata CB del tablet>

La testata usa una cascata vera, presa da una schermata; niente testo da tradurre oltre al nome.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

RADICE = Path(__file__).resolve().parent.parent
GIALLO, NERO = (255, 214, 0), (0, 0, 0)

icona = Image.open(RADICE.parent / "WalkieTalkie/Assets.xcassets/AppIcon.appiconset/1024.png").convert("RGB")
fuori = RADICE / "store/immagini"
fuori.mkdir(parents=True, exist_ok=True)
icona.resize((512, 512), Image.LANCZOS).save(fuori / "icona.png")

k = 2
testata = Image.new("RGB", (1024 * k, 500 * k), GIALLO)
d = ImageDraw.Draw(testata)
cattura = Image.open(sys.argv[1]).convert("RGB")
# Lo strumento, spettro e cascata, nella schermata da 1600x2560.
strumento = cattura.crop((108, 1276, 1492, 1886)).resize((560 * k, int(560 * k * 610 / 1384)), Image.LANCZOS)
x, y = 416 * k, (500 * k - strumento.height) // 2
bordo = 12 * k
d.rounded_rectangle((x - bordo, y - bordo, x + strumento.width + bordo, y + strumento.height + bordo), 26 * k, NERO)
sagoma = Image.new("L", strumento.size, 0)
ImageDraw.Draw(sagoma).rounded_rectangle((0, 0, strumento.width, strumento.height), 16 * k, 255)
testata.paste(strumento, (x, y), sagoma)

# La radiolina dell'icona, senza il suo fondo che e' lo stesso giallo.
radiolina = icona.crop((280, 130, 744, 895)).resize((158 * k, 260 * k), Image.LANCZOS)
testata.paste(radiolina, (124 * k, 44 * k))
font = ImageFont.truetype("/System/Library/Fonts/SFNSRounded.ttf", 92 * k)
font.set_variation_by_axes([900] if len(font.get_variation_axes()) == 1 else [a["default"] if a["name"] != b"Weight" else 900 for a in font.get_variation_axes()])
d.text((203 * k, 376 * k), "Talky", icona.getpixel((512, 640)), font, anchor="mm")
testata.resize((1024, 500), Image.LANCZOS).save(fuori / "testata.png")
