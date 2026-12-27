#!/usr/bin/env -S uv run -q
# /// script
# dependencies = ["pillow"]
# ///
"""Writes data/vehicles/register.csv, the list of all vehicles that drive in the city: number, kind, make, type, colour, plate, and textures/plate_letters.png.
The game reads both (scripts/register.gd). Another city or more vehicles: change the numbers here and run it again.

No number in it can belong to a real vehicle: India never gives out the letters I and O in the series
(https://en.wikipedia.org/wiki/Vehicle_registration_plates_of_India), and every series here has one of them.
Colours of the plates, from the same page: private black on white, hire yellow, electric green (private white letters, hire yellow letters)."""
import csv, json, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
ROOT = Path(__file__).resolve().parent.parent
R = random.Random(19)
# how many of each kind are in the list; which plate; how many of a hundred are electric. ESTIMATED
KINDS = {"scooter": (900, "private", 12), "bike": (900, "private", 1), "auto": (500, "hire", 10), "hatchback": (300, "private", 0), "compact": (300, "private", 4), "sedan": (260, "private", 0),
         "saloon": (260, "private", 0), "wagon": (180, "private", 0), "minivan": (180, "private", 0), "car": (300, "private", 3), "mpv": (260, "private", 0), "taxi": (150, "hire", 4), "van": (120, "hire", 0),
         "lorry": (200, "hire", 3), "truck": (120, "hire", 0), "bus": (160, "hire", 0), "bus-express": (100, "hire", 0), "bus-state": (100, "hire", 0), "ambulance": (30, "hire", 0), "police": (30, "private", 0)}
# where they are registered, in a hundred: Mangaluru, Bantwal, Puttur, Udupi, Bengaluru, Kasaragod over the border. ESTIMATED
HOME = [("KA19", 74), ("KA70", 7), ("KA21", 5), ("KA20", 7), ("KA05", 4), ("KL14", 3)]
# paints one sees on the roads, in a hundred. ESTIMATED
PAINT = {"car": [("Pearl white", "f2f2ef", 38), ("Silver", "9ba1a7", 18), ("Granite grey", "5d6166", 15), ("Black", "1d1f22", 8), ("Red", "8c1c1f", 8), ("Blue", "1f3a63", 7), ("Brown", "6b4a33", 3), ("Mustard", "c9a227", 1), ("Green", "3f5b4a", 2)],
         "two": [("Black", "1c1d20", 38), ("Red", "7d1a1c", 20), ("Blue", "1f3a63", 14), ("Grey", "5d6166", 14), ("White", "e8e8e4", 10), ("Green", "37503f", 4)], "bus": [("Blue", "2458a6", 30), ("White", "e9e7df", 20), ("Green", "2f7d4f", 14), ("Maroon", "7b1f2b", 12), ("Orange", "d9722a", 12), ("Purple", "5a3f8f", 6), ("Turquoise", "1f8c93", 6)], "work": [("White", "e9e6dc", 45), ("Ochre", "c08a2b", 20), ("Blue", "39597a", 20), ("Red", "8c1c1f", 15)]}
OWN = {"bus-state", "auto", "ambulance", "police"} # painted in their own way, which the model has
def pick(l): return R.choices([a[:-1] for a in l], [a[-1] for a in l])[0]
def sevens(n): return max(7, n - n % 7) # only numbers that 7 divides: all others belong to the inhabitants, see own() in scripts/register.gd
seen, rows = set(), []
for kind, (n, plate, electric) in KINDS.items():
    for _ in range(n):
        while True:
            a, b = R.choice("ABCDEFGHJKLMNPQRSTUVWXYZ"), R.choice("IO")
            if kind == "bus-state": a = "F"
            number = f"{'KA19' if kind == 'bus-state' else pick(HOME)[0]}{a + b if R.random() < .5 or kind == 'bus-state' else b + a}{sevens(R.randint(1, 9999)):04}"
            if number not in seen: break
        seen.add(number); e = R.random() * 100 < electric
        spec = json.loads((ROOT / f"data/vehicles/{kind}.json").read_text())
        colour, paint = ("as painted by the maker", "") if kind in OWN else ("White", "f2f2ef") if kind == "taxi" else pick(PAINT["bus" if kind.startswith("bus") else "two" if kind in ("bike", "scooter") else "work" if kind in ("van", "lorry", "truck") else "car"])
        rows.append([number, kind, spec["make"], spec["type"], colour, paint, ("electric-" if e else "") + plate])
R.shuffle(rows)
with open(ROOT / "data/vehicles/register.csv", "w", newline="") as f: w = csv.writer(f, lineterminator="\n"); w.writerow(["number", "kind", "make", "type", "colour", "paint", "plate"]); w.writerows(rows)
# letters: 8 x 5 fields of 32 x 64, 0-9 then A-Z, white on black
im = Image.new("L", (256, 320)); d = ImageDraw.Draw(im); f = ImageFont.truetype("LiberationSansNarrow-Bold.ttf", 60)
for i, c in enumerate("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"):
    g = Image.new("L", (64, 64)); ImageDraw.Draw(g).text((32, 32), c, 255, f, anchor="mm"); x0, _, x1, _ = g.getbbox(); g = g.crop((x0, 0, x1, 64))
    if g.width > 28: g = g.resize((28, 64), Image.LANCZOS)
    im.paste(g, (i % 8 * 32 + 16 - g.width // 2, i // 8 * 64))
im.save(ROOT / "textures/plate_letters.png", optimize=True)
print(len(rows), "vehicles")
