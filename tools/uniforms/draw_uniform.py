"""
Paints a classic Roblox Shirt and Pants template (585 x 559) for one line-infantry uniform.

Our own art (Dec 23). Jeremy: "model buttons, folds and creases in. really draw it." So the
picture is painted, not flat colour: wool weave, soft folds with a shadow side and a lit ridge,
creases at elbows, waist, knees and ankles, stitched seams, domed brass buttons with a highlight
and a cast shadow, belts with stitched edges that throw a shadow on the coat.

Painted at 4x and scaled down, so edges stay smooth at the template's real size.

    python tools/uniforms/draw_uniform.py out_dir [side]

Template regions (Roblox classic clothing):
  torso  U (231,8,128,64)  R (165,74,64,128)  F (231,74,128,128)  L (361,74,64,128)
         B (427,74,128,128)  D (231,204,128,64)
  right arm / leg (template left):  U (217,289)  row y=355: L 19, B 85, R 151, F 217  D (217,485)
  left arm / leg (template right):  U (308,289)  row y=355: F 308, L 374, B 440, R 506  D (308,485)
  limb faces are 64 x 128, limb ends 64 x 64.

On the R15 block body a limb column's 128 px cover upper arm, lower arm and hand, top to bottom:
the elbow is near y 45-60, the hand the bottom ~20 px (transparent: the skin BodyColor shows). A
leg's knee is near y 50-65.
"""

import math
import random
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H = 585, 559
K = 4  # paint scale

SIDES = {
    "red": {
        "coat": (164, 30, 36),
        "facing": (30, 66, 46),
        "piping": (234, 230, 218),
        "belt": (236, 234, 226),
        "brass": (214, 166, 62),
        "box": (26, 24, 24),
        "trousers": (192, 194, 198),
        "gaiter": (28, 28, 30),
        "turnback": (234, 230, 218),
    },
    "blue": {
        "coat": (34, 46, 100),
        "facing": (172, 30, 38),
        "piping": (234, 230, 218),
        "belt": (236, 234, 226),
        "brass": (214, 166, 62),
        "box": (26, 24, 24),
        "trousers": (230, 228, 220),
        "gaiter": (28, 28, 30),
        "turnback": (234, 230, 218),
    },
}

TORSO = {"U": (231, 8, 128, 64), "R": (165, 74, 64, 128), "F": (231, 74, 128, 128),
         "L": (361, 74, 64, 128), "B": (427, 74, 128, 128), "D": (231, 204, 128, 64)}
RIGHT = {"U": (217, 289, 64, 64), "L": (19, 355, 64, 128), "B": (85, 355, 64, 128),
         "R": (151, 355, 64, 128), "F": (217, 355, 64, 128), "D": (217, 485, 64, 64)}
LEFT = {"U": (308, 289, 64, 64), "F": (308, 355, 64, 128), "L": (374, 355, 64, 128),
        "B": (440, 355, 64, 128), "R": (506, 355, 64, 128), "D": (308, 485, 64, 64)}

PALE_BUTTON = {"brass": (210, 206, 196)}
DARK_BUTTON = {"brass": (78, 72, 64)}


def shade(c, k):
    return tuple(max(0, min(255, int(v * k))) for v in c)


class Painter:
    """Two layers at 4x: colour (RGBA) and light (L, 128 = no change; blurred, then multiplied)."""

    def __init__(self):
        self.col = Image.new("RGBA", (W * K, H * K), (0, 0, 0, 0))
        self.light = Image.new("L", (W * K, H * K), 128)
        self.d = ImageDraw.Draw(self.col)
        self.l = ImageDraw.Draw(self.light)
        self.weave = np.zeros((H * K, W * K), dtype=np.int16)

    # coordinates are template pixels; everything is scaled by K here
    @staticmethod
    def s(pts):
        return [(x * K, y * K) for x, y in pts]

    def rect(self, x0, y0, x1, y1, fill):
        self.d.rectangle([x0 * K, y0 * K, x1 * K - 1, y1 * K - 1], fill=fill)

    def poly(self, pts, fill):
        self.d.polygon(self.s(pts), fill=fill)

    def line(self, pts, fill, w=1.0):
        self.d.line(self.s(pts), fill=fill, width=max(1, int(w * K)), joint="curve")

    def clear(self, x0, y0, x1, y1):
        self.d.rectangle([x0 * K, y0 * K, x1 * K - 1, y1 * K - 1], fill=(0, 0, 0, 0))

    # light layer: below 128 darkens, above lightens
    def lit(self, pts, v, w):
        self.l.line(self.s(pts), fill=v, width=max(1, int(w * K)), joint="curve")

    def lit_poly(self, pts, v):
        self.l.polygon(self.s(pts), fill=v)

    def cloth(self, box, colour, seed):
        x, y, w, h = box
        rnd = np.random.default_rng(seed)
        self.rect(x, y, x + w, y + h, colour + (255,))
        # wool: fine noise plus faint threads, added unblurred at the end (it is the texture)
        n = rnd.normal(0, 7, (h * K, w * K))
        n += np.where(rnd.random((h * K, 1)) < 0.3, -5, 0)
        n += np.where(rnd.random((1, w * K)) < 0.2, -3, 0)
        self.weave[y * K:(y + h) * K, x * K:(x + w) * K] = n.astype(np.int16)
        # roundness: darker towards the side edges of a face
        for i in range(w * K):
            e = min(i, w * K - 1 - i) / (w * K / 2)
            v = int(128 - 24 * (1 - min(1.0, e * 2.0)))
            self.l.line([(x * K + i, y * K), (x * K + i, (y + h) * K - 1)], fill=v)

    def fold(self, a, b, depth=1.0, width=3.0):
        """A soft fold: a shadow line with a lit ridge beside it."""
        (ax, ay), (bx, by) = a, b
        nx, ny = by - ay, -(bx - ax)
        n = math.hypot(nx, ny) or 1
        nx, ny = nx / n * width * 0.7, ny / n * width * 0.7
        self.lit([a, b], int(128 - 48 * depth), width)
        self.lit([(ax + nx, ay + ny), (bx + nx, by + ny)], int(128 + 36 * depth), width * 0.8)

    def crease(self, pts, depth=1.0):
        """A sharp crease: a thin dark line with a thin highlight just below it."""
        self.lit(pts, int(128 - 72 * depth), 0.9)
        self.lit([(x, y + 0.9) for x, y in pts], int(128 + 42 * depth), 0.6)

    def seam(self, pts, colour):
        """A stitched seam: a sunk line with short stitches along it."""
        self.lit(pts, 94, 0.8)
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            L = math.hypot(bx - ax, by - ay)
            ux, uy = (bx - ax) / L, (by - ay) / L
            for t in range(0, int(L), 3):
                px, py = ax + ux * t, ay + uy * t
                self.d.line([(px * K + 3, py * K), (px * K + 3 + ux * 5, py * K + uy * 5)],
                            fill=shade(colour, 0.78) + (255,), width=2)

    def button(self, x, y, c, r=2.2):
        R = r * K
        cx, cy = x * K, y * K
        self.l.ellipse([cx - R + 2, cy - R + 5, cx + R + 4, cy + R + 7], fill=58)  # cast shadow
        self.l.ellipse([cx - R, cy - R, cx + R, cy + R], fill=134)  # the button itself stays lit
        self.d.ellipse([cx - R, cy - R, cx + R, cy + R], fill=shade(c["brass"], 0.55) + (255,))
        self.d.ellipse([cx - R + 2, cy - R + 2, cx + R - 2, cy + R - 2], fill=c["brass"] + (255,))
        self.d.ellipse([cx - R * 0.55, cy - R * 0.6, cx + R * 0.1, cy - R * 0.05], fill=(255, 240, 186, 255))
        self.d.arc([cx - R + 2, cy - R + 2, cx + R - 2, cy + R - 2], 20, 160,
                   fill=shade(c["brass"], 0.68) + (255,), width=2)

    def belt(self, a, b, c, width=9.0):
        (ax, ay), (bx, by) = a, b
        dx, dy = bx - ax, by - ay
        n = math.hypot(dx, dy)
        nx, ny = -dy / n, dx / n
        self.lit([(ax + 1.4, ay + 1.8), (bx + 1.4, by + 1.8)], 70, width + 1.5)  # cast shadow
        self.lit([a, b], 132, width - 0.4)  # the strap itself is not in its own shadow
        self.line([a, b], shade(c["belt"], 0.8) + (255,), width + 1)
        self.line([a, b], c["belt"] + (255,), width - 0.6)
        for side in (-1, 1):
            off = side * (width / 2 - 1.5)
            for t in range(0, int(n), 3):
                px, py = ax + nx * off + dx / n * t, ay + ny * off + dy / n * t
                self.d.line([(px * K, py * K), (px * K + dx / n * 5, py * K + dy / n * 5)],
                            fill=shade(c["belt"], 0.68) + (255,), width=2)
        # the strap is a little rounded: lit along one side, shaded along the other
        self.lit([(ax - nx * width * 0.25, ay - ny * width * 0.25), (bx - nx * width * 0.25, by - ny * width * 0.25)], 142, width * 0.3)
        self.lit([(ax + nx * width * 0.32, ay + ny * width * 0.32), (bx + nx * width * 0.32, by + ny * width * 0.32)], 112, width * 0.25)

    def finish(self):
        light = np.asarray(self.light.filter(ImageFilter.GaussianBlur(K * 0.9)), dtype=np.int32)
        light = light + self.weave
        col = np.array(self.col, dtype=np.int32)
        for ch in range(3):
            col[..., ch] = np.clip(col[..., ch] * light // 128, 0, 255)
        img = Image.fromarray(col.astype(np.uint8), "RGBA")
        return img.resize((W, H), Image.LANCZOS)


def limb_column(p, box, colour, seed, joint_y, kind):
    """A limb face with its folds: soft lengthwise folds and the elbow or knee creases."""
    x, y, w, h = box
    p.cloth(box, colour, seed)
    rnd = random.Random(seed)
    for _ in range(2):
        fx = x + rnd.uniform(14, w - 14)
        p.fold((fx, y + 6), (fx + rnd.uniform(-4, 4), y + joint_y - 6), 0.7, 3.5)
        p.fold((fx + rnd.uniform(-6, 6), y + joint_y + 8), (fx + rnd.uniform(-4, 4), y + h - 26), 0.6, 3.0)
    jy = y + joint_y
    if kind == "elbow":
        # the cloth bunches at the elbow: curved creases fanning across the sleeve
        for i, dy in enumerate((0, 5, 10)):
            p.crease([(x + 7, jy + dy - 3), (x + w / 2, jy + dy + 1), (x + w - 7, jy + dy - 4)], 0.9 - i * 0.2)
        p.fold((x + 10, jy - 10), (x + w / 2, jy - 2), 0.4, 3)
    else:
        for i, dy in enumerate((-4, 2, 7)):
            p.crease([(x + 10 + i * 3, jy + dy), (x + w / 2, jy + dy + 2), (x + w - 12, jy + dy - 1)], 0.8 - i * 0.2)


def shirt(c, seed=1):
    p = Painter()
    for k, box in TORSO.items():
        p.cloth(box, c["coat"], seed + ord(k))

    # ---- front
    x, y, w, h = TORSO["F"]
    cx = x + w / 2
    for fx in (x + 18, x + 30, x + w - 20, x + w - 34):  # folds pulled in at the waist
        p.fold((fx, y + 70), (fx + (cx - fx) * 0.12, y + 126), 0.8, 3.5)
    p.fold((x + 10, y + 30), (x + 16, y + 92), 0.5, 4)
    p.fold((x + w - 10, y + 30), (x + w - 16, y + 92), 0.5, 4)
    # collar band in facings, piped
    p.rect(x, y, x + w, y + 12, c["facing"] + (255,))
    p.lit([(x, y + 11), (x + w, y + 11)], 90, 2)
    p.line([(x, y + 12), (x + w, y + 12)], c["piping"] + (255,), 1.2)
    p.crease([(x + 10, y + 6), (cx - 10, y + 7)], 0.4)
    p.crease([(cx + 10, y + 7), (x + w - 10, y + 6)], 0.4)
    # lapels down to the waist, piped, with buttons; small pull-creases between the buttons
    for side in (-1, 1):
        pts = [(cx, y + 13), (cx + side * 27, y + 13), (cx + side * 22, y + 94), (cx, y + 98)]
        p.poly(pts, c["facing"] + (255,))
        p.lit([(cx + side * 27.5, y + 14), (cx + side * 22.5, y + 94)], 78, 2.2)
        p.line([(cx + side * 26.6, y + 13), (cx + side * 21.6, y + 93)], c["piping"] + (255,), 1.1)
        for i in range(7):
            by = y + 20 + i * 11
            p.button(cx + side * (19 - i * 0.5), by, c)
            p.crease([(cx + side * 4, by + 4), (cx + side * 14, by + 5.5)], 0.35)
    p.lit([(cx, y + 13), (cx, y + 98)], 70, 1.4)
    # waist seam; the coat cut away below it, white turnbacks showing
    p.seam([(x + 4, y + 100), (cx - 8, y + 102)], c["coat"])
    p.seam([(cx + 8, y + 102), (x + w - 4, y + 100)], c["coat"])
    for side in (-1, 1):
        p.poly([(cx + side * 2, y + 104), (cx + side * 32, y + 128), (cx + side * 5, y + 128)], c["turnback"] + (255,))
        p.lit([(cx + side * 2, y + 104), (cx + side * 32, y + 128)], 84, 1.6)
        p.fold((cx + side * 12, y + 112), (cx + side * 12, y + 128), 0.6, 2)
    # crossbelts, and the brass plate where they cross
    p.belt((x + 5, y + 14), (x + w - 14, y + 124), c)
    p.belt((x + w - 5, y + 14), (x + 14, y + 124), c)
    p.lit_poly([(cx - 9, y + 61), (cx + 11, y + 63), (cx + 11, y + 78), (cx - 9, y + 76)], 66)
    p.d.rounded_rectangle([(cx - 9) * K, (y + 59) * K, (cx + 9) * K, (y + 75) * K], 2 * K, fill=shade(c["brass"], 0.6) + (255,))
    p.d.rounded_rectangle([(cx - 8) * K, (y + 60) * K, (cx + 8) * K, (y + 74) * K], 2 * K, fill=c["brass"] + (255,))
    p.d.rounded_rectangle([(cx - 5.5) * K, (y + 62.5) * K, (cx + 5.5) * K, (y + 71.5) * K], K,
                          outline=shade(c["brass"], 0.7) + (255,), width=3)
    p.line([(cx - 5, y + 62), (cx + 3, y + 62)], (255, 240, 186, 255), 0.8)

    # ---- back
    x, y, w, h = TORSO["B"]
    cx = x + w / 2
    p.rect(x, y, x + w, y + 10, c["facing"] + (255,))
    p.line([(x, y + 10), (x + w, y + 10)], c["piping"] + (255,), 1.1)
    p.seam([(x + 30, y + 12), (x + 42, y + 84)], c["coat"])
    p.seam([(x + w - 30, y + 12), (x + w - 42, y + 84)], c["coat"])
    for fx in (x + 16, x + w - 16):
        p.fold((fx, y + 20), (fx + (cx - fx) * 0.2, y + 86), 0.5, 4)
    p.belt((x + 4, y + 11), (x + w - 10, y + 110), c)
    p.belt((x + w - 4, y + 11), (x + 10, y + 110), c)
    # coat tails: centre vent, two waist buttons, turnbacks with folds
    p.lit([(cx, y + 86), (cx, y + 128)], 60, 1.6)
    p.seam([(x + 6, y + 86), (x + w - 6, y + 86)], c["coat"])
    for side in (-1, 1):
        p.button(cx + side * 12, y + 89, c, 2.8)
        p.poly([(cx + side * 2, y + 98), (cx + side * 26, y + 128), (cx + side * 6, y + 128)], c["turnback"] + (255,))
        p.lit([(cx + side * 2, y + 98), (cx + side * 26, y + 128)], 84, 1.6)
        for fx in (14, 22):
            p.fold((cx + side * fx, y + 96), (cx + side * (fx + 3), y + 128), 0.7, 2.6)
    # cartridge box low on the back
    bx = x + 70
    p.lit_poly([(bx + 1, y + 95), (bx + 43, y + 95), (bx + 43, y + 120), (bx + 1, y + 120)], 60)
    p.d.rounded_rectangle([bx * K, (y + 92) * K, (bx + 40) * K, (y + 116) * K], 3 * K, fill=c["box"] + (255,))
    p.d.rounded_rectangle([(bx + 1) * K, (y + 92) * K, (bx + 39) * K, (y + 104) * K], 2 * K, fill=shade(c["box"], 1.9) + (255,))
    p.lit([(bx + 2, y + 104), (bx + 38, y + 104)], 70, 1.0)
    p.d.ellipse([(bx + 15.5) * K, (y + 102.5) * K, (bx + 24.5) * K, (y + 111.5) * K], fill=c["brass"] + (255,))
    p.d.ellipse([(bx + 17) * K, (y + 104) * K, (bx + 20) * K, (y + 107) * K], fill=(255, 240, 186, 255))

    # ---- sides: side seam, folds into the waist, a pocket flap with three buttons
    for k in ("R", "L"):
        x, y, w, h = TORSO[k]
        p.seam([(x + w / 2, y + 4), (x + w / 2 + 2, y + 100)], c["coat"])
        p.fold((x + 14, y + 40), (x + 18, y + 100), 0.6, 3)
        p.fold((x + w - 14, y + 40), (x + w - 18, y + 100), 0.6, 3)
        p.poly([(x + 8, y + 104), (x + w - 8, y + 104), (x + w - 10, y + 116), (x + 10, y + 116)], shade(c["coat"], 1.03) + (255,))
        p.lit([(x + 9, y + 116.5), (x + w - 9, y + 116.5)], 66, 1.6)
        p.crease([(x + 8, y + 104), (x + w - 8, y + 104)], 0.7)
        for bxp in (x + 18, x + w / 2, x + w - 18):
            p.button(bxp, y + 112, c, 2.0)

    # ---- shoulders from above: facings strap, the belts passing over
    x, y, w, h = TORSO["U"]
    p.rect(x, y + 40, x + w, y + h, c["facing"] + (255,))
    for bx in (x + 8, x + w - 17):
        p.rect(bx, y, bx + 9, y + h, c["belt"] + (255,))
        p.lit([(bx + 10, y), (bx + 10, y + h)], 76, 1.5)

    # ---- sleeves
    for arm in (RIGHT, LEFT):
        for k, box in arm.items():
            if k in ("U", "D"):
                continue
            limb_column(p, box, c["coat"], seed + ord(k) * 7 + (0 if arm is RIGHT else 3), 50, "elbow")
            x, y, w, h = box
            if k == "B":
                p.seam([(x + w / 2, y + 2), (x + w / 2 - 2, y + 84)], c["coat"])
            # cuff in facings, piped, the sleeve folding over its top
            p.rect(x, y + 84, x + w, y + 106, c["facing"] + (255,))
            p.lit([(x, y + 85.5), (x + w, y + 85.5)], 70, 1.8)
            p.line([(x, y + 84), (x + w, y + 84)], c["piping"] + (255,), 1.1)
            p.line([(x, y + 106), (x + w, y + 106)], c["piping"] + (255,), 1.1)
            p.crease([(x + 6, y + 95), (x + w - 6, y + 96)], 0.35)
            if k in ("F", "R"):
                # cuff flap with three buttons on the outer faces
                p.lit_poly([(x + 23, y + 79), (x + 44, y + 79), (x + 44, y + 106), (x + 23, y + 106)], 70)
                p.rect(x + 21, y + 77, x + 42, y + 104, c["coat"] + (255,))
                p.d.rectangle([(x + 21) * K, (y + 77) * K, (x + 42) * K - 1, (y + 104) * K - 1], outline=c["piping"] + (255,), width=4)
                for by in (y + 83, y + 91, y + 99):
                    p.button(x + 31.5, by, c, 2.0)
            p.clear(x, y + 107, x + w, y + h)  # the hand: skin shows through
        x, y, w, h = arm["U"]
        p.cloth(arm["U"], c["coat"], seed + 5)
        p.rect(x + 18, y, x + 46, y + h, c["facing"] + (255,))
        p.d.rectangle([(x + 18) * K, y * K, (x + 46) * K - 1, (y + h) * K - 1], outline=c["piping"] + (255,), width=4)
        p.button(x + 32, y + 52, c, 2.6)
        x, y, w, h = arm["D"]
        p.clear(x, y, x + w, y + h)
    return p.finish()


def pants(c, seed=2):
    p = Painter()
    for k, box in TORSO.items():
        p.cloth(box, c["trousers"], seed + ord(k))
    # the fall-front flap and its buttons, where the coat is cut away
    x, y, w, h = TORSO["F"]
    cx = x + w / 2
    p.seam([(cx - 22, y + 96), (cx - 22, y + 128)], c["trousers"])
    p.seam([(cx + 22, y + 96), (cx + 22, y + 128)], c["trousers"])
    for bx in (cx - 16, cx + 16):
        p.button(bx, y + 104, PALE_BUTTON, 1.8)
    for leg in (RIGHT, LEFT):
        for k, box in leg.items():
            x, y, w, h = box
            if k == "U":
                p.cloth(box, c["trousers"], seed + 9)
                continue
            if k == "D":
                p.rect(x, y, x + w, y + h, (16, 14, 14, 255))
                continue
            limb_column(p, box, c["trousers"], seed + ord(k) * 5 + (0 if leg is RIGHT else 2), 54, "knee")
            if k == "F":
                p.crease([(x + w / 2, y + 2), (x + w / 2, y + 50)], 0.5)  # pressed front crease
            if k in ("L", "R"):
                p.seam([(x + w / 2, y + 2), (x + w / 2 + 1, y + 64)], c["trousers"])
            # gaiters from below the knee, the trousers bunching over their tops
            gy = y + 64
            p.cloth((x, gy, w, h - 64), c["gaiter"], seed + 11 + ord(k))
            p.rect(x, gy - 1, x + w, gy + 3, shade(c["gaiter"], 1.6) + (255,))
            p.lit([(x, gy - 2), (x + w, gy - 2)], 70, 2.4)
            for dx in (10, 22, 36, 50):
                p.fold((x + dx, gy - 10), (x + dx + 1, gy - 2), 0.5, 2.0)
            for fx in (16, w - 16):
                p.fold((x + fx, gy + 8), (x + fx + 1, y + h - 12), 0.6, 3)
            for dy in (h - 26, h - 20):  # bunching at the ankle
                p.crease([(x + 8, y + dy), (x + w / 2, y + dy + 2), (x + w - 8, y + dy)], 0.5)
            if k in ("R", "L"):
                for i in range(6):
                    p.button(x + w / 2, gy + 8 + i * 8.5, DARK_BUTTON, 1.7)
            p.rect(x, y + h - 9, x + w, y + h, (16, 14, 14, 255))  # boot sole
            p.lit([(x, y + h - 9), (x + w, y + h - 9)], 170, 1.0)
    return p.finish()


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    side = sys.argv[2] if len(sys.argv) > 2 else "red"
    c = SIDES[side]
    shirt(c).save(out / f"shirt-{side}.png")
    pants(c).save(out / f"pants-{side}.png")
    print("wrote", out)


if __name__ == "__main__":
    main()
