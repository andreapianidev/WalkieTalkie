"""Esce con 0 se la schermata mostra l'app col tema giallo, con 1 se e' nera o ancora all'avvio."""
import sys
from PIL import Image

dati = Image.open(sys.argv[1]).convert("RGB").resize((45, 90)).tobytes()
punti = [dati[i:i + 3] for i in range(0, len(dati), 3)]
nero = sum(max(p) < 40 for p in punti) / len(punti)
giallo = sum(p[0] > 230 and p[1] > 190 and p[2] < 60 for p in punti) / len(punti)
sys.exit(0 if .1 < nero < .65 and giallo > .2 else 1)
