"""Übernimmt Buchstaben, Wörter, Bilder und Aussprache aus der App „Persische Buchstaben“.

Aufruf: python persisch_holen.py <ordner persische-buchstaben-android>     (braucht ffmpeg und Pillow)
Die Dateien landen in assets/persisch und stehen absichtlich nicht im Git: Das Quell-Repo ist privat.
"""
import json, os, subprocess, sys
from PIL import Image

src = os.path.join(sys.argv[1], "app/src/main/assets")
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "persisch")
for d in ("buchstaben", "bilder", "ton"): os.makedirs(f"{out}/{d}", exist_ok=True)
data = json.load(open(f"{src}/words.json", encoding="utf-8"))
for l in data["letters"]: Image.open(f"{src}/letters/{l['id']}.png").save(f"{out}/buchstaben/{l['id']}.png", optimize=True)
for p in {w["picture"] for w in data["words"]}:
    Image.open(f"{src}/pictures/{p}.png").convert("RGBA").resize((320, 320), Image.LANCZOS).save(f"{out}/bilder/{p}.png", optimize=True)
for f in sorted(os.listdir(f"{src}/audio")):
    if f.startswith(("w_", "l_")):
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", f"{src}/audio/{f}", "-af", "loudnorm=I=-15:TP=-1.5", "-ar", "24000", "-c:a", "libvorbis", "-q:a", "4", f"{out}/ton/{f[:-4]}.ogg"], check=True)
json.dump({"letters": data["letters"], "words": data["words"]}, open(f"{out}/woerter.json", "w", encoding="utf-8"), ensure_ascii=False, indent=1)
