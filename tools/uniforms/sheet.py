"""Puts the coats and hats pictures of render_variants.py on one labelled sheet.

    python tools/uniforms/sheet.py <renders_dir> <out_dir>
"""

import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

SRC, OUT = Path(sys.argv[1]), Path(sys.argv[2])
COATS = ["Lapelled coat", "Closed coat, one row", "Closed coat, two rows", "Sash", "Double sash", "Cuirass", "Greatcoat"]
HATS = ["Flared shako", "Straight shako", "Scooped shako", "Bearskin", "Grenadier cap", "Bicorne", "Tricorne",
        "Dragoon helmet", "Fur-crested helmet", "Highland bonnet", "Round hat", "Peaked cap"]
FONT = ImageFont.truetype("DejaVuSans-Bold.ttf", 21)


def labelled(name, labels):
    im = Image.open(SRC / f"{name}.png").convert("RGB")
    d = ImageDraw.Draw(im)
    for (x, y), text in zip(json.loads((SRC / f"{name}.json").read_text()), labels):
        d.text((x * im.width, y * im.height + 6), text, font=FONT, fill="white", anchor="mt", stroke_width=3, stroke_fill=(24, 28, 36))
    return im


for out, top, bottom in (("variants-front", "coats", "hats"), ("variants-back", "backs", "hatbacks")):
    a, b = labelled(top, COATS), labelled(bottom, HATS)
    b = b.crop((0, 60, b.width, b.height - 50))
    if b.width != a.width:
        b = b.resize((a.width, round(b.height * a.width / b.width)))
    sheet = Image.new("RGB", (a.width, a.height + b.height))
    sheet.paste(a, (0, 0))
    sheet.paste(b, (0, a.height))
    sheet.save(OUT / f"{out}.png")
