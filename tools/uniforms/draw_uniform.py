"""
Paints the classic Roblox Shirt and Pants pictures (585 x 559) for a line-infantry uniform that
players can dye. One pair of pictures serves every colour scheme:

    slot       set in Roblox by                         painted here as
    coat       Color of the torso and arm parts         nothing, only soft black shading (Shirt)
    trousers   Color of the leg parts                   nothing, only soft black shading (Pants)
    facings    Shirt.Color3 (lapels, collar, cuffs)     near-white cloth (Shirt)
    skin       Color of the head and hand parts         left empty
    fixed      Pants.Color3 stays white                 belts, brass, waistcoat, gaiters (Pants)

The Pants picture also covers the torso, underneath the Shirt, which is what lets the belts and brass
keep their own colours while the Shirt is dyed. It relies on Roblox drawing half-transparent
clothing over the part's colour: check that in Studio before anything is built on it.

    python tools/uniforms/draw_uniform.py out_dir [cut ...]

Cuts (CUTS below; the first is the default): lapels, closed-single, closed-double. A cut is a different
pair of pictures; colours never are. A cut with "black belts" differs only in its Pants picture.

How it is painted: each body part is one strip that wraps right round it (front, left, back, right),
so folds, belts and cuffs carry on across the corners. A HEIGHT layer holds folds, straps, seams and
buttons, and one light from the upper left shades everything at the end.

Template regions (Roblox classic clothing), x y w h:
  torso  U 231,8,128,64   R 165,74,64,128  F 231,74,128,128  L 361,74,64,128  B 427,74,128,128
         D 231,204,128,64
  right limb  U 217,289   L 19  B 85  R 151  F 217  (y 355, 64 x 128)   D 217,485
  left limb   U 308,289   F 308  L 374  B 440  R 506  (y 355, 64 x 128)  D 308,485
R15 shares the rows out like this (devforum 2566314): torso 96 upper, 32 lower; limbs 64 upper,
48 lower, 16 hand or foot.
"""

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

W, H, K = 585, 559, 4  # template size, and how much larger we paint

WHITE, BRASS, BLACK = (236, 233, 224), (222, 172, 66), (36, 35, 38)
BASE = "base"  # shows the body part's own colour: the coat on torso and arms, the trousers on legs


# How a coat is made up: rows of buttons on a closed front (0 = lapels), fringed shoulder wings,
# a buttoned flap on the cuff.
CUTS = {
    "lapels": {"rows": 0, "wings": True, "flap": True},
    "closed-single": {"rows": 1, "wings": False, "flap": False},
    "closed-double": {"rows": 2, "wings": False, "flap": False},
    "greatcoat": {"rows": 2, "wings": False, "flap": False, "long": True},  # its skirts are models (hats.py)
}
BELTS = {"": WHITE, "-black-belts": (44, 42, 44), "-no-belts": None}  # none: under a sash or cuirass


def facing(v=0.9):
    """Cloth dyed by Shirt.Color3; v is how light it is before the dye."""
    return ("facing", v)


TORSO = {"F": (231, 74, 128, 128), "L": (361, 74, 64, 128), "B": (427, 74, 128, 128), "R": (165, 74, 64, 128)}
RIGHT = {"F": (217, 355, 64, 128), "L": (19, 355, 64, 128), "B": (85, 355, 64, 128), "R": (151, 355, 64, 128)}
LEFT = {"F": (308, 355, 64, 128), "L": (374, 355, 64, 128), "B": (440, 355, 64, 128), "R": (506, 355, 64, 128)}


def blur(a, r):
    """Soft blur (three box passes) that wraps round the strip sideways."""
    n = max(1, int(r * 1.2))
    for _ in range(3):
        for axis, mode in ((0, "edge"), (1, "wrap")):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (n + 1, n)
            c = np.cumsum(np.pad(a, pad, mode), axis=axis)
            m = a.shape[axis]
            a = (np.take(c, range(2 * n + 1, 2 * n + 1 + m), axis) - np.take(c, range(m), axis)) / (2 * n + 1)
    return a


class Strip:
    def __init__(self, w, h, seed):
        self.w, self.h = w, h
        self.rng = np.random.default_rng(seed)
        self.fixed = np.zeros((h * K, w * K, 4))  # undyed things: colour (already times cover), cover
        self.dyed = np.zeros((h * K, w * K, 2))  # facings: lightness (times cover), cover
        self.hgt = np.zeros((h * K, w * K))
        self.dark = np.ones((h * K, w * K))
        self.alpha = np.ones((h * K, w * K))

    def mask(self, draw):
        """draw(d, p) paints white on black; p scales points. Repeated so it wraps sideways."""
        im = Image.new("L", (self.w * K * 3, self.h * K), 0)
        d = ImageDraw.Draw(im)
        for o in (0, 1, 2):
            draw(d, lambda pts, o=o: [((x + o * self.w) * K, y * K) for x, y in pts])
        a = np.asarray(im.filter(ImageFilter.GaussianBlur(1.1)), float) / 255
        return a[:, self.w * K:2 * self.w * K]

    def poly(self, *pts):
        return self.mask(lambda d, p: d.polygon(p(pts), fill=255))

    def path(self, pts, width):
        def f(d, p):
            q = p(pts)
            d.line(q, fill=255, width=max(1, round(width * K)), joint="curve")
        return self.mask(f)

    def disc(self, x, y, r):
        return self.mask(lambda d, p: d.ellipse(p([(x - r, y - r), (x + r, y + r)]), fill=255))

    def lay(self, m, colour, up=1.0, bevel=1.0, shadow=0.45, drop=1.6, keep=0.35):
        """Lay a piece of cloth, strap or metal on top: colour, rounded edge, shadow underneath."""
        if shadow:
            s = blur(np.roll(np.roll(m, int(drop * K), 0), int(drop * 0.5 * K), 1), 1.3 * K)
            self.dark *= 1 - shadow * s * (1 - m)
        self.fixed *= 1 - m[..., None]
        self.dyed *= 1 - m[..., None]
        if colour != BASE:
            if colour[0] == "facing":
                self.dyed += np.array([colour[1], 1.0]) * m[..., None]
            else:
                self.fixed += np.array([*colour, 1.0]) * m[..., None]
        self.dark = self.dark * (1 - m) + (self.dark * keep + (1 - keep)) * m
        self.hgt = self.hgt * (1 - m * (1 - keep)) + up * K * np.clip(blur(m, bevel * K) * 2 - 1, 0, 1)

    def fold(self, pts, size=1.0, width=2.6):
        """One soft fold along a curve through pts, thickest in the middle, fading to nothing."""
        P = np.array(pts, float)
        t = np.linspace(0, 1, int(np.abs(np.diff(P, axis=0)).sum() * 1.5) + 12)
        s = np.linspace(0, 1, len(P))
        if len(P) == 3:  # quadratic curve
            c = 2 * P[1] - (P[0] + P[2]) / 2
            q = ((1 - t) ** 2)[:, None] * P[0] + (2 * t * (1 - t))[:, None] * c + (t ** 2)[:, None] * P[2]
        else:
            q = np.stack([np.interp(t, s, P[:, i]) for i in (0, 1)], 1)
        # only the pixels near the curve; columns wrap round the strip
        m = 3.5 * width
        cols = np.arange(math.floor((q[:, 0].min() - m) * K), math.ceil((q[:, 0].max() + m) * K))
        rows = np.arange(max(0, math.floor((q[:, 1].min() - m) * K)), min(self.h * K, math.ceil((q[:, 1].max() + m) * K)))
        xx, yy = np.meshgrid(cols / K, rows / K)
        best = np.zeros_like(xx)
        for (px, py), u in zip(q, t):
            amp = math.sin(math.pi * u)
            r = width * (0.45 + 0.55 * amp)
            best = np.maximum(best, abs(amp) ** 0.8 * np.exp(-((xx - px) ** 2 + (yy - py) ** 2) / (2 * r * r)))
        self.hgt[np.ix_(rows, cols % (self.w * K))] += size * K * best

    def seam(self, pts):
        self.hgt -= 0.55 * K * self.path(pts, 0.8)
        self.dark *= 1 - 0.3 * self.path(pts, 0.7)

    def button(self, x, y, r=2.3, colour=BRASS):
        self.lay(self.disc(x, y, r), colour, up=0.3, bevel=0.3, shadow=0.7, drop=1.0, keep=0)
        yy, xx = np.mgrid[0:self.h * K, 0:self.w * K] / K
        d = np.minimum(np.abs(xx - x % self.w), self.w - np.abs(xx - x % self.w)) ** 2 + (yy - y) ** 2
        self.hgt += np.sqrt(np.clip(r * r - d, 0, None)) * K * 0.75

    def belt(self, pts, width=9, colour=WHITE):
        self.lay(self.path(pts, width), colour, up=1.1, bevel=0.8, shadow=0.55, drop=2.0, keep=0.15)
        P = np.array(pts, float)
        for side in (-1, 1):  # a stitched groove just inside each edge
            off = []
            for i in range(len(P)):
                a, b = P[max(0, i - 1)], P[min(len(P) - 1, i + 1)]
                n = np.array([-(b - a)[1], (b - a)[0]]) / np.linalg.norm(b - a)
                off.append(tuple(P[i] + n * side * (width / 2 - 1.5)))
            self.hgt -= 0.18 * K * self.path(off, 0.5)

    def finish(self, faces, shade_on_fixed=False):
        """Shade by the height layer; return the dyed cuts (for the Shirt) and the fixed ones (Pants)."""
        h = blur(self.hgt, 0.35 * K)
        gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2
        gy = np.gradient(h, axis=0)
        light = 1 + np.clip(0.75 * gx + 1.0 * gy, -0.55, 0.5)
        light *= 1 + np.clip((h - blur(h, 4 * K)) / K * 0.10, -0.2, 0.12)  # hollows darker, ridges lighter
        wool = blur(self.rng.normal(0, 1, h.shape), 0.25 * K)
        light *= 1 + 0.02 * wool / wool.std()
        light *= np.linspace(1.05, 0.92, self.h * K)[:, None]
        light *= self.dark
        # shading over a dyed part can only darken, so the lightest folds sit at the plain colour
        dim = np.clip(light / 1.1, 0, 1)
        base = np.clip(1 - self.fixed[..., 3] - self.dyed[..., 1], 0, 1)
        shade = base * (1 - dim)
        fixed = np.dstack([self.fixed[..., :3] * light[..., None], self.fixed[..., 3] * 255])
        dyed = np.dstack([self.dyed[..., :1] * np.clip(light, 0, 1.1)[..., None] * 255] * 3 + [self.dyed[..., 1] * 255])
        (fixed if shade_on_fixed else dyed)[..., 3] += shade * 255
        out = []
        for layer in (dyed, fixed):
            layer = layer * self.alpha[..., None]
            cuts, x = {}, 0
            for k in ("F", "L", "B", "R"):
                w = faces[k][2]
                cut = layer[:, x * K:(x + w) * K].reshape(self.h, K, w, K, 4).mean((1, 3)) if w else None
                if w:
                    a = cut[..., 3:]
                    rgb = np.where(a > 0.5, cut[..., :3] * 255 / np.maximum(a, 0.5), 0)
                    cuts[k] = np.clip(np.dstack([rgb, a]), 0, 255).round().astype(np.uint8)
                x += w
            out.append(cuts)
        return out


def paste(sheet, faces, cuts):
    for k, (x, y, w, h) in faces.items():
        sheet[y:y + h, x:x + w] = cuts[k]
        # one extra pixel all round, so filtering at the edges does not pick up empty space
        sheet[y - 1, x:x + w], sheet[y + h, x:x + w] = cuts[k][0], cuts[k][-1]
        sheet[y - 1:y + h + 1, x - 1] = sheet[y - 1:y + h + 1, x]
        sheet[y - 1:y + h + 1, x + w] = sheet[y - 1:y + h + 1, x + w - 1]


def plain(sheets, box, draw, shade_on_fixed=False):
    """An end face (top or bottom of a part), into the Shirt and Pants sheets."""
    x, y, w, h = box
    s = Strip(w, h, x + y)
    draw(s)
    none = (0, 0, 0, h)
    for sheet, cuts in zip(sheets, s.finish({"F": (0, 0, w, h), "L": none, "B": none, "R": none}, shade_on_fixed)):
        if sheet is not None:
            sheet[y:y + h, x:x + w] = cuts["F"]


def lapels(s, f):
    """Lapels buttoned back, white piping, the waistcoat in the cutaway below."""
    s.lay(s.poly((f - 8, 92), (f + 8, 92), (f + 38, 129), (f - 38, 129)), WHITE, up=-0.8, shadow=0)
    s.seam([(f, 94), (f, 128)])
    for y in (103, 112, 121):
        s.button(f, y, 1.8)
    for d in (-1, 1):
        edge = [(f, 9), (f + d * 40, 9), (f + d * 43, 24), (f + d * 36, 60), (f + d * 24, 94), (f, 96)]
        s.lay(s.poly(*edge), WHITE, up=0.7, bevel=0.6)
        inner = [(f, 9), (f + d * 38.4, 9), (f + d * 41.2, 24), (f + d * 34.4, 60), (f + d * 22.8, 92.6), (f, 94.4)]
        s.lay(s.poly(*inner), facing(), up=0.7, bevel=0.6, shadow=0)
        for i in range(7):
            y = 18 + i * 11.4
            x = f + d * float(np.interp(y, [9, 24, 60, 94], [34, 36, 29.5, 18]))
            s.hgt -= 0.5 * K * s.path([(x - d * 3, y), (x - d * 12, y + 0.6)], 0.8)  # buttonhole
            s.button(x, y, 2.3)
    s.seam([(f, 10), (f, 95)])
    s.dark *= 1 - 0.35 * s.path([(f + 0.6, 10), (f + 0.6, 95)], 1.2)


def closed_front(s, f, rows, long=False):
    """Buttoned to the waist: the left side laps over the right, piped, and the skirts hang closed."""
    edge = f - (6 if rows == 1 else 17)  # where the overlapping side ends
    s.lay(s.poly((edge, 8), (edge + 60, 8), (edge + 60, 129), (edge, 129)), BASE, up=0.8, bevel=0.5, shadow=0.55, keep=1)
    s.lay(s.path([(edge, 8), (edge, 129)], 1.7), facing(1.0), up=0.5, bevel=0.4, shadow=0.35, keep=0)
    if not long:
        s.lay(s.path([(-1, 126.8), (385, 126.8)], 3.2), facing(1.0), up=0.5, bevel=0.4, shadow=0.3, keep=0)
    s.seam([(-1, 98), (385, 98)])  # the waist
    # the chest pads out over the ribs; cloth strains a little at each button
    for d in (-1, 1):
        s.fold([(f + d * 44, 14), (f + d * 50, 34), (f + d * 40, 58)], 0.8, 3.6)
    for i in range(8):
        y = 16 + i * 11
        for d in ((0,) if rows == 1 else (-1, 1)):
            x = f + d * float(np.interp(y, [16, 50, 93], [19, 17, 11]))
            s.fold([(x + 3, y), (x + 10, y + 1.2), (x + 17, y + 3.4)], 0.3, 1.5)
            if rows == 2:
                s.fold([(x - 3, y), (x - 9, y + 1.2), (x - 15, y + 3.4)], 0.25, 1.5)
            s.hgt -= 0.45 * K * s.path([(x - 4.5, y), (x + 4.5, y)], 0.7)
            s.button(x, y, 2.4)


def tails(s, b):
    """The short tails behind, and the pocket flaps."""
    # back: turnbacks in the facings, waist buttons, the pleats of the tails
    for d in (-1, 1):
        s.lay(s.poly((b + d * 1, 104), (b + d * 20, 129), (b + d * 1, 129)), facing(), up=0.5, bevel=0.5, shadow=0.35, keep=0.5)
    for d in (-1, 1):
        for i, x in enumerate((13, 24)):
            s.fold([(b + d * x, 97), (b + d * (x + 1), 114), (b + d * (x + 3), 132)], 1.1, 2.0)
        s.button(b + d * 13, 99, 2.7)
    s.dark *= 1 - 0.5 * s.path([(b, 98), (b, 128)], 1.4)
    # pocket flaps low on the hips
    for cx in (160, 352):
        s.lay(s.poly((cx - 17, 111), (cx + 17, 111), (cx + 18, 121), (cx, 124), (cx - 18, 121)), BASE, up=0.7, bevel=0.5)
        for x in (-12, 0, 12):
            s.button(cx + x, 119, 1.8)


def crossbelts(s, f, b, belts):
    # over each shoulder, across the chest, round the opposite hip, up the back
    s.belt([(113, 0), (0, 100), (-32, 107), (-64, 100), (-177, 0)], colour=belts)
    s.belt([(15, 0), (128, 100), (160, 107), (192, 100), (305, 0)], colour=belts)
    # brass plate where they cross
    plate = s.mask(lambda d, p: d.rounded_rectangle(p([(f - 7, 35), (f + 7, 52)]), radius=2 * K, fill=255))
    s.lay(plate, BRASS, up=1.0, bevel=0.7, shadow=0.6, keep=0)
    s.hgt -= 0.5 * K * (s.disc(f, 43.5, 4.6) - s.disc(f, 43.5, 3.4))
    s.hgt += 0.4 * K * s.disc(f, 43.5, 1.8)
    # cartridge box on the right hip at the back (strip x runs left to right as seen from behind)
    x0 = b + 22
    s.lay(s.poly((x0, 92), (x0 + 36, 92), (x0 + 36, 117), (x0, 117)), BLACK, up=1.6, bevel=0.8, shadow=0.7, drop=2.5, keep=0)
    s.lay(s.poly((x0 - 1, 91), (x0 + 37, 91), (x0 + 36, 109), (x0 + 18, 113), (x0, 109)), (50, 48, 50), up=1.0, bevel=0.6, shadow=0.6, keep=0.3)
    s.lay(s.disc(x0 + 18, 102, 4.6), BRASS, up=0.8, bevel=0.8, shadow=0.5, keep=0)


# ---- the coat. Strip x: front 0-128, left side 128-192, back 192-320, right side 320-384
def torso(cut, belts):
    s = Strip(384, 128, 11)
    f, b = 64, 256  # centre of the front and of the back
    # cloth pulled in at the waist and out over the hips, right round the man
    for cx in (f, b):
        for d in (-1, 1):
            s.fold([(cx + d * 60, 30), (cx + d * 50, 62), (cx + d * 34, 94)], 0.9, 3.4)
            s.fold([(cx + d * 66, 52), (cx + d * 60, 78), (cx + d * 46, 98)], 0.8, 2.8)
            s.fold([(cx + d * 30, 104), (cx + d * 40, 114), (cx + d * 44, 130)], 0.9, 3.0)
            s.fold([(cx + d * 56, 102), (cx + d * 62, 114), (cx + d * 64, 130)], 0.9, 3.4)
    for cx in (160, 352):  # under the arms
        s.fold([(cx - 14, 8), (cx - 6, 26), (cx + 10, 40)], 1.0, 3.2)
        s.fold([(cx + 16, 14), (cx + 4, 40), (cx - 8, 56)], 0.8, 3.0)
        s.seam([(cx, 0), (cx, 100)])
    # back seams curving to the waist, the centre seam
    s.seam([(b, 10), (b, 98)])
    for d in (-1, 1):
        s.seam([(b + d * 58, 18), (b + d * 44, 40), (b + d * 24, 72), (b + d * 13, 98)])

    if cut["rows"]:
        closed_front(s, f, cut["rows"], cut.get("long"))
    else:
        lapels(s, f)

    if cut.get("long"):  # a greatcoat: a half belt buttoned across the back, no turnbacks
        s.lay(s.poly((b - 40, 95), (b + 40, 95), (b + 40, 108), (b - 40, 108)), BASE, up=1.0, bevel=0.6, shadow=0.6)
        for x in (-33, 33):
            s.button(b + x, 101.5, 2.7)
        for x in (-24, -9, 9, 24):
            s.fold([(b + x, 109), (b + x * 1.1, 118), (b + x * 1.2, 132)], 1.1, 2.2)
    else:
        tails(s, b)

    if belts:
        crossbelts(s, f, b, belts)
    # standing collar, piped, open at the throat over a black stock
    s.lay(s.poly((-1, -1), (385, -1), (385, 9), (-1, 9)), WHITE, up=0.6, bevel=0.5, shadow=0.5, keep=0)
    s.lay(s.poly((-1, -1), (385, -1), (385, 7.8), (-1, 7.8)), facing(), up=0.6, bevel=0.5, shadow=0, keep=0)
    s.lay(s.poly((f - 9, -1), (f + 9, -1), (f + 2, 9), (f - 2, 9)), BLACK, up=-0.5, shadow=0, keep=0)
    return s.finish(TORSO)


def wing(s, a, b, j):
    """A shoulder wing with a fringe, from strip x a to b."""
    for x in np.arange(a + 2, b, 2.6):
        s.lay(s.path([(x, 6), (x + j(0.4), 15 + j(0.7))], 1.9), facing(1.0), up=0.5, bevel=0.4, shadow=0.25, drop=1, keep=0)
    s.lay(s.poly((a, -1), (b, -1), (b, 7), (a, 7)), facing(0.8), up=1.0, bevel=0.9, shadow=0.5, keep=0)
    s.lay(s.path([(a, 7), (b, 7)], 1.5), facing(1.0), up=0.5, bevel=0.4, shadow=0.4, keep=0)


# ---- a limb. Strip x: front 0-64, left side 64-128, back 128-192, right side 192-256
def arm(outer, seed, cut):
    """outer: strip x of the middle of the side facing away from the body."""
    s = Strip(256, 128, seed)
    r = s.rng
    j = lambda a: float(r.uniform(-a, a))
    # long drapes from the shoulder, then the bunching in the crook of the elbow (front)
    for x in (18, 82, 146, 210):
        s.fold([(x + j(8), 16), (x + 9 + j(6), 32), (x - 4 + j(6), 48)], 0.9, 3.4)
    for i, y in enumerate((44, 52, 60, 67)):
        s.fold([(-26 + j(5), y - 7), (32 + j(8), y + 3), (88 + j(5), y - 9)], 1.15 - 0.12 * i, 2.3)
    for y in (47, 58):  # stretched over the point of the elbow (back)
        s.fold([(126 + j(5), y + 6), (160, y - 3), (196 + j(5), y + 7)], 0.7, 3.0)
    for x in (44, 108, 172, 236):
        s.fold([(x + j(6), 66), (x - 6 + j(5), 76), (x + 5 + j(5), 88)], 0.8, 2.8)
    s.seam([(160, 12), (158, 50), (160, 82)])
    # shoulder wing, all round but the side against the body
    a, b = outer - 92, outer + 92
    if cut["wings"]:
        wing(s, a, b, j)
    # cuff: facings, piped, with a buttoned flap on the outside or two plain buttons
    s.lay(s.poly((-1, 85), (257, 85), (257, 129), (-1, 129)), facing(1.0), up=1.1, bevel=0.6, shadow=0.0, keep=0.1)
    s.dark *= 1 - 0.4 * blur(s.path([(-1, 83.5), (257, 83.5)], 2), K)
    s.lay(s.poly((-1, 86.4), (257, 86.4), (257, 129), (-1, 129)), facing(0.8), up=1.0, bevel=0.6, shadow=0, keep=0.1)
    s.fold([(10, 96), (40, 99), (70, 95)], 0.35, 2)
    if cut["flap"]:
        s.lay(s.poly((outer - 9, 81), (outer + 9, 81), (outer + 9, 105), (outer - 9, 105)), facing(1.0), up=0.8, bevel=0.5)
        s.lay(s.poly((outer - 7.8, 82.2), (outer + 7.8, 82.2), (outer + 7.8, 103.8), (outer - 7.8, 103.8)), BASE, up=0.6, bevel=0.5, shadow=0, keep=0.3)
        for y in (86, 93, 100):
            s.button(outer, y, 2.0, facing(1.0))
    else:
        for x in (-5, 5):
            s.button(outer + x, 100, 2.0, facing(1.0))
    s.lay(s.poly((-1, 110.4), (257, 110.4), (257, 129), (-1, 129)), facing(1.0), up=0.5, bevel=0.4, shadow=0, keep=0.2)
    s.alpha[112 * K:] = 0
    return s


def leg(outer, seed):
    s = Strip(256, 128, seed)
    r = s.rng
    j = lambda a: float(r.uniform(-a, a))
    # pulled from the crotch across the thigh, sagging above the knee, gathered behind it
    inner = (outer + 128) % 256
    for i, y in enumerate((10, 20, 31)):
        s.fold([(inner, y), (inner + 34, y + 6 + j(2)), (inner + 66 + j(6), y + 18)], 1.0 - 0.15 * i, 2.8)
        s.fold([(inner, y + 3), (inner - 34, y + 8 + j(2)), (inner - 66 + j(6), y + 20)], 1.0 - 0.15 * i, 2.8)
    for y in (45, 52):
        s.fold([(4 + j(4), y - 3), (32, y + 3), (62 + j(4), y - 4)], 0.8, 2.2)
    for y in (40, 47, 54):
        s.fold([(124 + j(4), y + 3), (160, y - 2), (198 + j(4), y + 4)], 1.0, 2.0)
    for x in (72, 206, 100, 236):
        s.fold([(x + j(5), 24), (x + 5 + j(4), 40), (x - 2 + j(4), 58)], 0.7, 3.0)
    s.seam([(outer, 0), (outer, 64)])
    # black gaiters: a shaped top, buttons down the outside, a strap under the shoe
    top = [(x, 64 - 5 * max(0, math.cos((x - 32) / 128 * math.pi)) ** 3) for x in range(-1, 260, 4)]
    s.lay(s.poly(*top, (258, 129), (-1, 129)), BLACK, up=1.2, bevel=0.7, shadow=0, keep=0.25)
    s.dark *= 1 - 0.35 * blur(s.path([(x, y - 1) for x, y in top], 2), K)
    s.lay(s.path([(x, y + 2.4) for x, y in top], 1.6), (92, 88, 84), up=0.3, bevel=0.3, shadow=0, keep=0.6)
    for y in (100, 107):
        s.fold([(2 + j(3), y - 2), (32, y + 3), (64 + j(3), y - 2)], 0.9, 2.0)
        s.fold([(128 + j(3), y), (160, y + 3), (194 + j(3), y - 1)], 0.8, 2.0)
    for x in (12, 52, 100, 150, 178, 230):
        s.fold([(x, 70), (x + j(4), 82), (x + j(3), 98)], 0.8, 2.8)
    s.seam([(outer - 3.5, 66), (outer - 3.5, 113)])
    for i in range(7):
        s.button(outer, 71 + i * 6.6, 1.7, (150, 140, 118))
    # shoe and sole
    s.lay(s.poly((-1, 114), (257, 114), (257, 129), (-1, 129)), (26, 24, 25), up=0.8, bevel=0.6, shadow=0.3, keep=0)
    s.lay(s.poly((-1, 123.5), (257, 123.5), (257, 129), (-1, 129)), (58, 44, 34), up=0.6, bevel=0.4, shadow=0.4, keep=0)
    return s


def fill(colour):
    return lambda s: s.lay(np.ones_like(s.hgt), colour, up=0, shadow=0)


def paint(cut_name="lapels", belts=WHITE):
    shirt, pants = (np.zeros((H, W, 4), np.uint8) for _ in range(2))
    cut = CUTS[cut_name]
    for sheet, cuts in zip((shirt, pants), torso(cut, belts)):
        paste(sheet, TORSO, cuts)

    def shoulders(s):  # from above: the coat, with the belts going over
        for x in (15, 113) if belts else ():
            s.belt([(x, -2), (x, 66)], colour=belts)
    plain((shirt, pants), (231, 8, 128, 64), shoulders)

    # outer side: the man's right limbs face out on R (strip 224), his left ones on L (strip 96)
    for faces, outer, x, seed in ((RIGHT, 224, 217, 5), (LEFT, 96, 308, 6)):
        paste(shirt, faces, arm(outer, seed, cut).finish(faces)[0])

        def strap(s):
            fill(facing(0.8))(s)
            s.lay(s.poly((-1, 20), (65, 20), (65, 44), (-1, 44)), facing(1.0), up=0.6, shadow=0.3)
            s.lay(s.poly((-1, 21.4), (65, 21.4), (65, 42.6), (-1, 42.6)), BASE, up=0.6, shadow=0)
        plain((shirt, None), (x, 289, 64, 64), strap)
        paste(pants, faces, leg(outer, seed + 2).finish(faces, shade_on_fixed=True)[1])
        plain((None, pants), (x, 485, 64, 64), fill((40, 32, 26)))
    return Image.fromarray(shirt, "RGBA"), Image.fromarray(pants, "RGBA")


def main():
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for cut in sys.argv[2:] or CUTS:
        name = "line-infantry" if cut == "lapels" else cut
        for suffix, belts in BELTS.items():
            shirt, pants = paint(cut, belts)
            if suffix != "-black-belts":  # same Shirt as with white belts
                shirt.save(out / f"shirt-{name}{suffix}.png")
            pants.save(out / f"pants-{name}{suffix}.png")


if __name__ == "__main__":
    main()
