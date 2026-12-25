# /// script
# dependencies = ["pillow"]
# ///
"""Shop signs with invented names, 4 by 16 on one picture: uv run tools/make_signs.py   ->  models/city/signs.png
Every name is made up. If one turns out to be a real shop in Mangaluru, take it out here and run this again."""
import os, random
from PIL import Image, ImageDraw, ImageFont
F = '/usr/share/fonts/'; FONTS = [os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'fonts/lilita-one.ttf'), F + 'julietaula-montserrat-fonts/Montserrat-ExtraBold.otf', F + 'aajohan-comfortaa-fonts/Comfortaa-Bold.otf', F + 'open-sans/OpenSans-ExtraBold.ttf'] # all under the Open Font Licence or Apache 2.0
A = 'Purple Crab|Lazy Pelican|Seven Umbrellas|Rubber Duck|Monsoon Moose|Tiny Whale|Red Balloon|Upside Down|Sleepy Otter|Green Comet|Paper Boat|Wobbly Wheel|Loud Parrot|Golden Spanner|Happy Turnip|Midnight Mango'.split('|')
B = 'Cafe|Tailors|Hardware|Books|Bakery|Mobiles|Tyres|Shoes|Juice Bar|Electricals|Pharmacy|Toys|Paints|Stationery|Opticals|Hair Salon|Furniture|Ice Cream|Cycles|Supermarket'.split('|')
C = [('e4572e', 'fff6e0'), ('2a7f9e', 'ffffff'), ('f2c14e', '3a2a20'), ('2f8f5b', 'fff6e0'), ('6d597a', 'ffe9c9'), ('fff3dc', 'c8402a'), ('1f3a5f', 'ffd76a'), ('d1495b', 'ffffff'), ('fdfdf8', '2a6f4f'), ('3b3b44', 'ffcf56')]
r = random.Random(4); im = Image.new('RGB', (2048, 2048)); d = ImageDraw.Draw(im); combos = [(a, b) for a in A for b in B]; r.shuffle(combos)
for i in range(64):
    x, y = i % 4 * 512, i // 4 * 128; bg, fg = C[r.randrange(len(C))]; t = ' '.join(combos[i]); d.rectangle([x, y, x + 511, y + 127], fill='#' + bg); d.rectangle([x + 7, y + 7, x + 504, y + 120], outline='#' + fg, width=4); z = 76; f = FONTS[i % 4]
    while d.textlength(t, ImageFont.truetype(f, z)) > 456: z -= 2
    d.text((x + 256, y + 64), t, fill='#' + fg, font=ImageFont.truetype(f, z), anchor='mm')
im.save(os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'models/city/signs.png'), optimize=True)
