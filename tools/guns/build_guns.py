"""
The artillery's pieces (6-pounders, heavier guns and mortars), each a low poly copy of one real gun (docs/guns-models.md names the piece, the
photos and which measures are read from a source and which off the photo). Modelled here, nothing copied from
anyone's mesh. Built with the weapons' own mesh tools (tools/arms/build_arms.py).

    python tools/guns/build_guns.py <out_dir> [pictures] [item ...]

In inches: x ahead (to the muzzle, or to the team), s to the right, d down, so a height above the ground is -d.
A gun's and a limber's 0 is on the ground under its axle, a barrel's in its trunnions, a wheel's in its hub (its
outside to the right; the left wheel is the same mesh turned half round).
"""

import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "arms"))
import bpy
import build_arms as arms
from mathutils import Vector

OUT = arms.OUT
K = arms.K = 0.09  # studs an inch: a 60 inch wheel stands 5.4 studs, to a soldier's hairline, as a real one does
KEYS = arms.KEYS
# The arms' colour rows, with what they are on a gun: wood = the painted carriage, dark = its painted ironwork and
# shadowed wood, brass = the bronze barrel, maple = bare ash (rammers, handspikes), white = fleece, paper = rope.
PAINTS = {
    "gun_paint_grey": {"wood": (104, 116, 122), "dark": (38, 40, 43), "iron": (48, 49, 51), "brass": (164, 126, 62), "maple": (150, 112, 70), "paper": (184, 162, 118)},
    "gun_paint_green": {"wood": (92, 106, 66), "dark": (32, 34, 32), "iron": (38, 39, 40), "brass": (150, 114, 58), "maple": (150, 112, 70), "paper": (184, 162, 118)},
    "gun_paint_ochre": {"wood": (204, 154, 46), "dark": (34, 32, 30), "iron": (40, 39, 38), "brass": (178, 138, 66), "maple": (150, 112, 70), "paper": (184, 162, 118), "leather": (84, 46, 30)},
    "gun_paint_russian": {"wood": (90, 108, 42), "dark": (30, 32, 26), "iron": (36, 37, 36), "brass": (178, 140, 62), "maple": (150, 112, 70), "paper": (184, 162, 118)},
}
arms.FINISHES.clear()
arms.FINISHES.update(PAINTS)


class Mesh(arms.Mesh):
    def __init__(self):
        super().__init__(0, 0)

    def rod(self, a, b, r, colour, r2=None, sides=6):
        """A round bar between two points (x, s, height)."""
        self.tube([(a[0], a[1], -a[2], r), (b[0], b[1], -b[2], r if r2 is None else r2)], colour, sides)

    def side(self, outline, s, thick, colour, bevel=0.35, splay=0.0):
        """A plank cut to a side outline [(x, height)...], its middle s inches right; splay: how much further out an
        inch further back stands."""
        self.bm.verts.ensure_lookup_table()
        n = len(self.bm.verts)
        self.slab([(x, -h) for x, h in outline], s, thick, colour, bevel)
        if splay:
            self.bm.verts.ensure_lookup_table()
            for v in self.bm.verts[n:]:
                v.co.x -= math.copysign(splay, s) * v.co.y

    def box(self, x0, x1, s0, s1, h0, h1, colour, bevel=0.35):
        self.side([(x0, h0), (x1, h0), (x1, h1), (x0, h1)], (s0 + s1) / 2, abs(s1 - s0), colour, bevel)

    def ring(self, r0, r1, s0, s1, n, colour, faces="ioab"):
        """A flat hoop round the hub's line: radii r0 to r1, from s0 to s1; faces: inside, outside, and its two sides."""
        spots = []
        for k in range(n):
            t = 2 * math.pi * k / n
            c, z = math.cos(t), math.sin(t)
            spots.append([self.vert(c * r, s, -z * r, 0.5 - z * 0.35) for r, s in ((r0, s0), (r0, s1), (r1, s1), (r1, s0))])
        for a, b in zip(spots, spots[1:] + spots[:1]):
            for i, side in enumerate("iboa"):
                if side in faces:
                    j = (i + 1) % 4
                    self.bm.faces.new((a[i], a[j], b[j], b[i])).material_index = KEYS.index(colour)

    def loop(self, points, r, colour, sides=5):
        """A bent iron bar through (x, s, height) points: a handle or an eye."""
        self.tube([(x, s, -h, r) for x, s, h in points], colour, sides)

    def lathe(self, line, colour, sides, end=None):
        """A turned shape round the gun's own line: (x, radius) from its closed end, over a lip and back in if wanted;
        end: the colour of the face it finishes on."""
        rows = []
        for x, r in line:
            spots = [(math.cos(2 * math.pi * k / sides), math.sin(2 * math.pi * k / sides)) for k in range(sides)]
            rows.append([self.vert(x, c * r, -z * r, 0.5 - 0.35 * z) for c, z in spots])
        for a, b in zip(rows, rows[1:]):
            for k in range(sides):
                j = (k + 1) % sides
                self.bm.faces.new((a[k], a[j], b[j], b[k])).material_index = KEYS.index(colour)
        self.bm.faces.new(rows[0][::-1]).material_index = KEYS.index(colour)
        self.bm.faces.new(rows[-1]).material_index = KEYS.index(end or colour)

    def eye(self, x, s, h, radius, r, colour, flat=True):
        """A closed iron ring, lying flat or standing along the gun."""
        pts = []
        for k in range(11):
            t = 2 * math.pi * k / 10
            pts.append((x + math.cos(t) * radius, s + (math.sin(t) * radius if flat else 0), h + (0 if flat else math.sin(t) * radius)))
        self.loop(pts, r, colour)


# ---- barrels: (inches from the base ring's back, radius) down to the knob and on to the muzzle's face
BARRELS = {
    # Austrian 6-pounder of the Liechtenstein system, traced from the scaled sheet: 57.7 in from base ring to muzzle
    "austrian": dict(trunnion=26, bore=1.86, low=2.0, dolphins=True, profile=[
        (-4.4, 0.9), (-4.0, 1.9), (-2.9, 2.2), (-1.9, 1.7), (-1.5, 1.3), (-1.2, 1.6), (-1.0, 3.2), (-0.4, 4.4), (0, 5.0), (1.8, 5.0),
        (1.9, 4.7), (10.5, 4.65), (10.7, 5.0), (12, 5.0), (12.1, 4.6), (29.5, 4.4), (29.7, 4.75), (31, 4.75), (31.1, 4.2), (48.6, 3.55), (48.8, 3.95),
        (50, 3.95), (50.1, 3.55), (53.6, 4.0), (55.4, 4.9), (56.8, 4.9), (57.7, 4.3)]),
    # British light 6-pounder, 5 ft: Blomefield's pattern, its rings as on the Woolwich model
    "british": dict(trunnion=25.5, bore=1.83, low=0.6, profile=[
        (-6.6, 0.8), (-6.2, 1.55), (-5.0, 1.95), (-3.9, 1.5), (-3.2, 1.1), (-2.5, 1.3), (-2.2, 2.9), (-1.0, 4.0), (0, 4.95), (1.3, 4.95),
        (1.4, 4.55), (6.6, 4.5), (6.7, 4.8), (7.5, 4.8), (7.6, 4.5), (16.6, 4.3), (16.7, 4.7), (18.2, 4.7), (18.3, 4.1), (30.2, 3.85), (30.3, 4.2),
        (31.6, 4.2), (31.7, 3.6), (51.6, 2.95), (51.7, 3.35), (52.8, 3.35), (52.9, 2.95), (55.8, 3.1), (58.4, 3.95), (59.2, 3.95), (60, 3.5)]),
    # French Year XI: 65 in from base ring to muzzle, plain but for one ring near the muzzle, two dolphins
    "french": dict(trunnion=27.5, bore=1.89, low=0.8, dolphins=True, profile=[
        (-5.9, 0.9), (-5.4, 1.9), (-4.1, 2.35), (-2.8, 1.9), (-2.2, 1.45), (-1.6, 1.6), (-1.3, 3.4), (-0.4, 4.7), (0, 5.35), (1.6, 5.35),
        (1.7, 5.0), (36, 4.4), (55.6, 3.55), (55.7, 4.0), (57.4, 4.0), (57.5, 3.5), (61.5, 3.9), (63.9, 4.55), (64.6, 4.55), (65, 4.1)]),
}


_b = BARRELS["british"]
# British 9-pounder of 1805, Blomefield's pattern too: 71.4 in, calibre 4.2 in, 13.5 cwt; the light 6-pounder's lines, its
# metal thickened until the weight is right.
BARRELS["nine"] = dict(trunnion=30.3, bore=2.1, low=0.8, arms=(10.6, 2.3), shoulders=(6.6, 3.2), vent=(5.5, 6.25),
                       profile=[(x * 1.19, r * (1.38 - 0.13 * max(x, 0) / 60)) for x, r in _b["profile"]])
# French 12-pounder of Gribeauval's system: 18 calibres of 121 mm, 985 kg; rings, dolphins and bell mouth off the photos
BARRELS["twelve"] = dict(trunnion=36, bore=2.38, low=1.0, dolphins=True, stout=1.42, arms=(11.8, 2.6), shoulders=(7.2, 3.6), vent=(4.2, 6.9), profile=[
    (-7.4, 1.1), (-6.8, 2.4), (-5.2, 2.95), (-3.6, 2.4), (-2.8, 1.8), (-2.1, 2.0), (-1.7, 4.6), (-0.5, 6.4), (0, 7.3), (2.2, 7.3), (2.3, 6.9),
    (43.8, 6.3), (43.9, 6.7), (46, 6.7), (46.1, 5.75), (73.5, 4.75), (73.6, 5.25), (75.2, 5.25), (75.3, 4.7), (79.5, 4.95), (83.2, 6.0),
    (84.8, 6.2), (86, 5.6)])
# Austrian 12-pounder of the Liechtenstein system, traced from the scaled sheet: 16 shot of 11.4 cm, about 814 kg
BARRELS["austrian12"] = dict(trunnion=30.4, bore=2.33, low=2.3, dolphins=True, stout=1.3, arms=(12.0, 2.35), shoulders=(8.0, 3.3), vent=(4.0, 6.3), profile=[
    (-9.7, 0.9), (-9.1, 1.9), (-7.4, 2.5), (-5.4, 2.1), (-3.6, 1.5), (-2.8, 1.9), (-2.4, 4.0), (-1.2, 5.4), (0, 6.5), (2.1, 6.5), (2.2, 6.1),
    (16.4, 5.9), (16.5, 6.35), (18.4, 6.35), (18.5, 5.8), (33, 5.45), (33.1, 5.9), (34.8, 5.9), (34.9, 5.2), (56, 4.2), (56.1, 4.65), (57.6, 4.65),
    (57.7, 4.2), (64.6, 4.1), (68.4, 5.0), (70.2, 5.3), (71.8, 4.6)])
# Russian half-pood unicorn of 1805: bore 152 mm, 155 cm over all, 762 kg; its outline off the foot artillery's smaller one
BARRELS["unicorn"] = dict(trunnion=25.6, bore=2.99, low=1.2, dolphins=True, stout=1.35, arms=(12.4, 2.7), shoulders=(8.8, 3.7), vent=(3.6, 7.05), profile=[
    (-7.2, 1.2), (-6.5, 2.2), (-5.0, 2.6), (-3.6, 2.1), (-2.8, 1.6), (-2.2, 1.9), (-1.8, 4.9), (-0.7, 6.5), (0, 7.4), (2.2, 7.4), (2.3, 6.85),
    (14.8, 6.75), (14.9, 7.2), (16.8, 7.2), (16.9, 6.6), (32.4, 6.2), (32.5, 6.7), (34.2, 6.7), (34.3, 5.75), (45.6, 5.25), (45.7, 5.75), (47.2, 5.75),
    (47.3, 5.3), (49.8, 5.6), (52.4, 6.5), (53.8, 5.9)])
# Russian 12-pounder "of the smaller proportion", 1805: 121 mm, 172 cm over all, 479 kg, off a side view of the gun cast in 1812
BARRELS["russian12"] = dict(trunnion=27.6, bore=2.38, low=1.0, dolphins=True, stout=1.12, arms=(12.4, 2.7), shoulders=(8.8, 3.3), vent=(3.4, 5.55), profile=[
    (-6.7, 1.0), (-6.1, 1.9), (-4.8, 2.25), (-3.5, 1.8), (-2.7, 1.35), (-2.1, 1.6), (-1.7, 3.8), (-0.6, 5.1), (0, 5.9), (1.9, 5.9), (2.0, 5.4),
    (16.4, 5.2), (16.5, 5.6), (18.2, 5.6), (18.3, 5.0), (34.8, 4.5), (34.9, 4.95), (36.4, 4.95), (36.5, 4.25), (53.2, 3.65), (53.3, 4.1), (54.6, 4.1),
    (54.7, 3.7), (57.2, 3.95), (59.4, 4.75), (61, 4.3)])


def barrel(name):
    b = BARRELS[name]
    m, t = Mesh(), b["trunnion"]
    face = b["profile"][-1]
    # Down the bore as well: the end of the skin turns in, so a man in front sees a dark mouth.
    line = [(x - t, 0, 0, r) for x, r in b["profile"]]
    m.tube(line + [(face[0] - t + 0.02, 0, 0, b["bore"])], "brass", 14, 0)
    m.tube([(face[0] - t - 0.3, 0, 0, b["bore"] * 1.04), (face[0] - t + 0.1, 0, 0, b["bore"])], "black", 14, 0)
    for out, r in (b.get("arms", (8.1, 1.8)), b.get("shoulders", (4.9, 2.5))):  # the trunnions and their shoulders
        m.tube([(0, -out, b["low"], r), (0, out, b["low"], r)], "brass", 10)
    if "vent" in b:
        m.tube([(b["vent"][0] - t, 0, -b["vent"][1] - 0.18, 0.6), (b["vent"][0] - t, 0, -b["vent"][1] + 0.4, 0.6)], "black", 6)
    else:
        m.tube([(4.6 - t if name == "british" else 3.2 - t, 0, -b["profile"][11][1] - 0.18, 0.55), (4.6 - t if name == "british" else 3.2 - t, 0, -b["profile"][11][1] + 0.4, 0.55)], "black", 6)  # the vent
    if b.get("dolphins"):
        q = b.get("stout", 1)
        for s in (-1.9 * q, 1.9 * q):
            m.loop([(x * q, s * k, h * q) for x, k, h in ((-4.2, 1.35, 3.7), (-3.9, 1.2, 5.6), (-2.0, 1.05, 7.0), (0.6, 1.05, 7.1), (2.6, 1.2, 5.8), (3.4, 1.35, 3.5))], 0.75 * q, "brass", 6)
    return m


# ---- wheels
WHEELS = {
    "british": dict(r=30, spokes=12, felloe=4.2, wide=2.7, hub=(5.4, 6.6), nave=13, dish=2.2),
    "austrian": dict(r=26.7, spokes=12, felloe=4.4, wide=2.8, hub=(5.4, 6.8), nave=15, dish=2.6, plates=True),
    "austrian_limber": dict(r=21, spokes=10, felloe=4.2, wide=2.6, hub=(5.0, 6.2), nave=13, dish=2.0, plates=True),
    "french": dict(r=28.5, spokes=12, felloe=4.8, wide=3.0, hub=(5.6, 7.4), nave=16, dish=2.8),
    "nine": dict(r=30, spokes=12, felloe=4.8, wide=3.3, hub=(6.2, 7.6), nave=15, dish=2.4),
    "twelve": dict(r=28.8, spokes=12, felloe=5.6, wide=3.7, hub=(6.4, 8.4), nave=18, dish=3.0),
    "austrian12": dict(r=26.7, spokes=12, felloe=5.4, wide=3.5, hub=(6.2, 8.0), nave=17, dish=3.0, plates=True),
    "russian": dict(r=26.5, spokes=12, felloe=5.0, wide=3.2, hub=(6.0, 8.0), nave=18, dish=3.0, plates=True),
    "french_limber": dict(r=22, spokes=10, felloe=4.4, wide=2.8, hub=(5.2, 6.6), nave=14, dish=2.2),
}


def wheel(name):
    w = WHEELS[name]
    m, r, d = Mesh(), w["r"], w["dish"]
    inner = r - 0.6 - w["felloe"]
    half = w["wide"] / 2
    m.ring(inner, r - 0.6, d - half, d + half, 28, "wood", "iab")
    m.ring(r - 0.6, r, d - half - 0.12, d + half + 0.12, 28, "iron", "oab")
    if w.get("plates"):  # tyres in strakes: a plate over every joint of the rim, its nails standing out
        for k in range(w["spokes"] // 2 * 2):
            t = 2 * math.pi * k / w["spokes"]
            spots = []
            for a in (t - 0.1, t + 0.1):
                spots.append([m.vert(math.cos(a) * q, d + z, -math.sin(a) * q, 0.4) for q, z in ((inner - 0.15, -half - 0.2), (inner - 0.15, half + 0.2), (r + 0.25, half + 0.2), (r + 0.25, -half - 0.2))])
            p, q = spots
            for i in range(4):
                j = (i + 1) % 4
                m.bm.faces.new((p[i], p[j], q[j], q[i])).material_index = KEYS.index("iron")
            m.bm.faces.new(p[::-1]).material_index = KEYS.index("iron")
            m.bm.faces.new(q).material_index = KEYS.index("iron")
    r1, r2 = w["hub"]
    n0, n1 = -w["nave"] * 0.46, w["nave"] * 0.54
    m.tube([(0, n0, 0, r1 * 0.92), (0, n0 + 1.6, 0, r1 * 0.96), (0, -2.1, 0, r2), (0, 2.1, 0, r2), (0, n1 - 2.2, 0, r1 * 0.86), (0, n1, 0, r1 * 0.78)], "wood", 12)
    for s, rr, thick in ((n0 - 0.1, r1 * 0.98, 1.4), (-2.9, r2 * 1.03, 0.9), (2.0, r2 * 1.03, 0.9), (n1 - 1.4, r1 * 0.86, 1.5)):
        m.tube([(0, s, 0, rr), (0, s + thick, 0, rr)], "iron", 12)
    m.tube([(0, n1, 0, 1.9), (0, n1 + 2.4, 0, 1.6)], "iron", 8)  # the axle's end, and its linchpin
    m.tube([(0, n1 + 1.3, -3, 0.45), (0, n1 + 1.3, 3, 0.45)], "iron", 5)
    for k in range(w["spokes"]):
        t = 2 * math.pi * (k + 0.5) / w["spokes"]
        c, z = math.cos(t), math.sin(t)
        m.tube([(c * (r2 - 1), 0, -z * (r2 - 1), 1.55), (c * r2 * 1.7, d * 0.25, -z * r2 * 1.7, 1.15), (c * (inner + 0.5), d, -z * (inner + 0.5), 1.05)], "wood", 5, 0.2)
    return m


def axle(m, h, half, arm, wide=5.6, tall=6.5, colour="wood"):
    m.box(-wide / 2, wide / 2, -half, half, h - tall * 0.45, h + tall * 0.55, colour)
    for s in (-1, 1):
        m.rod((0, s * (half - 1), h), (0, s * arm, h), 1.9, "iron", 1.6, 8)
    m.box(-wide / 2 - 0.15, wide / 2 + 0.15, -half * 0.42, -half * 0.42 + 1.6, h - tall * 0.5, h + tall * 0.6, "iron", 0)
    m.box(-wide / 2 - 0.15, wide / 2 + 0.15, half * 0.42 - 1.6, half * 0.42, h - tall * 0.5, h + tall * 0.6, "iron", 0)


def capsquare(m, x, h, s, wide, r=2.0):
    """The iron strap over a trunnion: along the cheek's top, up and over, and down again, with its keys."""
    pts = [(x - r - 4.5, h + 0.1), (x - r - 0.4, h + 0.4), (x - r * 0.75, h + r * 0.95), (x, h + r + 0.55), (x + r * 0.75, h + r * 0.95), (x + r + 0.4, h + 0.4), (x + r + 3.2, h + 0.1)]
    low = [(a, b - 0.8) for a, b in pts]
    m.side(pts + low[::-1], s, wide, "iron", 0)
    for a in (x - r - 2.6, x + r + 1.6):
        m.rod((a, s, h - 0.3), (a, s, h + 1.7), 0.5, "iron", sides=5)
    m.eye(x + r + 1.6, s, h + 2.1, 0.75, 0.2, "iron", False)


def british(nine=False):
    """The Royal Horse Artillery's gun: one solid block trail, two short cheeks, a box on each side of the axle. The
    9-pounder's is the same pattern, wider for the stouter barrel, its trail longer and heavier."""
    m = Mesh()
    c, thick, block, k = (8.3, 3.7, 10.6, 1.09) if nine else (6.0, 3.0, 8.6, 1)  # the cheeks' middle, theirs and the trail's thickness
    screw = -35 if nine else -29.5
    half = block / 2

    def t(x):  # the trail behind the cheeks, stretched
        return x if x > -34 else -34 + (x + 34) * k

    axle(m, 30, 24.5, 36.5, *((6.6, 7.6) if nine else ()))
    # The block, from under the breast to the toe on the ground.
    m.side([(t(x), h) for x, h in ((11, 27.5), (11, 35), (-10, 35.5), (-27, 31.5), (-60, 17.5), (-82, 9), (-86, 6.6), (-86, 3.4), (-82, 0.4), (-75, 0.2), (-60, 7), (-27, 20.5), (-6, 26.5))], 0, block, "wood", 0.6)
    for s in (-1, 1):
        m.side([(12, 28), (12, 40), (9.5, 42.6), (-6, 42.8), (-12, 40.5), (-31, 31.6), (-34, 28.2), (-33, 25), (-27, 22.6), (-8, 28)], s * c, thick, "wood", 0.45)
        capsquare(m, 1.5, 42.8, s * c, thick - 0.6, 2.5 if nine else 2.0)
        m.side([(-9, 42.3), (-9, 41.5), (-31, 31.2), (-31, 32.2)], s * c, thick - 0.7, "iron", 0)
        m.side([(12.3, 28), (12.3, 40.2), (11.6, 40.2), (11.6, 28)], s * c, thick - 0.4, "iron", 0)
        for x, h in ((-14, 33), (-25, 28), (5, 34)):  # bolts through the cheeks
            m.rod((x, s * (c + thick / 2 - 0.2), h), (x, s * (c + thick / 2 + 0.6), h), 1.0, "iron", sides=6)
        # The axletree box, a zinc lid over it, and the rail a gunner holds.
        a, b = sorted((s * (c + thick / 2 + 0.9), s * 23.6))
        m.box(-8.5, 8.5, a, b, 33.4, 40.6, "wood")
        m.box(-9.2, 9.2, a - 0.4, b + 0.4, 40.6, 41.7, "steel", 0.3)
        for x in (-6.4, 6.4):
            m.box(x - 0.8, x + 0.8, a - 0.2, b + 0.2, 33.2, 34.4, "iron", 0)
        m.box(-9.3, -8.4, s * 16 - 1.1, s * 16 + 1.1, 36.8, 41.9, "iron", 0)
        m.loop([(-7, s * 22.4, 41.4), (-7, s * 22.4, 44.4), (7, s * 22.4, 44.4), (7, s * 22.4, 41.4)], 0.42, "iron")
        m.loop([(t(-69), s * (half - 0.1), 11), (t(-69), s * (half + 2.3), 11.6), (t(-78), s * (half + 2.3), 8.2), (t(-78), s * (half - 0.1), 7.6)], 0.5, "iron")  # to lift the trail
    # The elevating screw in its brass box, up to the knob.
    m.box(screw - 5, screw + 3, -2.6, 2.6, 26.6 if nine else 29, 32.6, "brass")
    m.rod((screw, 0, 31), (screw, 0, 40.9 if nine else 41.2), 0.95, "steel", sides=8)
    m.loop([(screw, -4.4, 33.6), (screw, 4.4, 33.6)], 0.5, "steel")
    # Iron round the trail, the handspike folded along it, the toe's plate and the eye.
    for x, h0, h1 in ((-42, 13.6, 25.6), (-61, 6.0, 17.6)):
        m.box(t(x) - 1, t(x) + 1, -half - 0.3, half + 0.3, h0, h1, "iron", 0)
    m.side([(t(x), h) for x, h in ((-74, 0), (-82, 0), (-86.4, 3.2), (-86.4, 6.8), (-81.5, 9.4), (-74, 12.4), (-74, 11.6), (-81.5, 8.6), (-85.6, 6.3), (-85.6, 3.6), (-81.6, 0.8), (-74, 0.8))], 0, block + 0.4, "iron", 0)
    m.rod((t(-44), 1.8, 24.8), (t(-79), 1.8, 10.7), 0.95, "iron", 0.7)
    m.loop([(t(-45), -5.2, 24.8), (t(-45), 7.6, 24.8)], 0.55, "iron")
    m.eye(t(-86) - 3.2, 0, 5.4, 2.7, 0.8, "iron")
    return m


def bench(m, line, half, end=3.5):
    """The Wurst: a stuffed leather saddle along the trail, higher at both ends. line: (x, height of its foot)."""
    round_ = [(-1, 0), (-0.97, 3.4), (-0.72, 6.2), (0, 7.4), (0.72, 6.2), (0.97, 3.4), (1, 0)]
    rows = [(line[0][0] + 0.01, line[0][1], end)] + [(x, h, 0) for x, h in line] + [(line[-1][0] - 0.01, line[-1][1], end)]
    rows[1] = (line[0][0] - 5, line[0][1] - 1.2, 0.2)
    rows[-2] = (line[-1][0] + 5, line[-1][1] + 1.6, 0.2)
    spots = [[m.vert(x, s * half, -(h + d * (1 + up / 7.4)), 0.3 + 0.5 * d / 7.4) for s, d in round_] for x, h, up in rows]
    k = KEYS.index("leather")
    for a, b in zip(spots, spots[1:]):
        for i in range(len(round_) - 1):
            m.bm.faces.new((a[i], a[i + 1], b[i + 1], b[i])).material_index = k
    m.bm.faces.new(spots[0][::-1]).material_index = k
    m.bm.faces.new(spots[-1]).material_index = k


def austrian():
    """The cavalry gun of the Liechtenstein system: the common 6-pounder's two planks, two feet longer behind, with a
    padded bench on them for five gunners and a rail each side for their feet."""
    m = Mesh()
    axle(m, 26.8, 23, 38, 6.2, 7)
    line = [(16, 35), (13.6, 43.4), (0, 40.2), (-22, 33.6), (-30, 31), (-102, 8.8), (-107, 8.4), (-114, 9.6), (-116, 4.6), (-113, 1.2), (-106, 0), (-100, 0.2), (-90, 2.8), (-30, 20.6), (-20, 23.6), (2, 29.8)]
    for s in (-1, 1):
        m.side(line, s * 7.4, 2.9, "wood", 0.4, 0.014)
        capsquare(m, 5.1, 41.7, s * 7.2, 2.3)
        # Two broad bands down the cheek, the long straps at the trail's end, and its toe's shoe.
        for x, lean, h0, h1 in ((-23, 2.6, 22.6, 33.7), (-1, 2.6, 28.8, 40.4)):
            m.side([(x - 1.3 + lean, h0), (x + 1.3 + lean, h0 + 0.7), (x + 1.3, h1 + 0.7), (x - 1.3, h1)], s * 7.4, 3.4, "iron", 0, 0.014)
        m.side([(16.3, 35), (13.8, 43.8), (12.6, 43.4), (15, 34.7)], s * 7.4, 3.3, "iron", 0, 0.014)
        m.side([(-84, 9.6), (-104, 3.6), (-104, 5.6), (-84, 11.4)], s * 7.4, 3.4, "iron", 0, 0.014)
        m.side([(-105.6, -0.2), (-103.6, -0.2), (-103.6, 8.9), (-105.6, 8.9)], s * 7.4, 3.4, "iron", 0, 0.014)
        m.side([(-109, 0.4), (-113.2, 0.9), (-116.4, 4.6), (-114.3, 10), (-109, 9.2), (-109, 8.6), (-113.8, 9.2), (-115.6, 4.8), (-112.8, 1.5), (-109, 1)], s * 7.4, 3.5, "iron", 0, 0.014)
        for x, h in ((-13, 31), (-36, 23.6), (6, 36)):
            m.side([(x - 1.2, h - 1.2), (x + 1.2, h - 1.2), (x + 1.2, h + 1.2), (x - 1.2, h + 1.2)], s * 9.2, 1.1, "iron", 0.3, 0.014)
        # Hooks for the drag ropes, ahead and at the toe, and the lever that shifts the trail.
        m.loop([(11, s * 7.8, 37), (12, s * 11.6, 37), (9.4, s * 12.4, 35.4), (8.6, s * 11, 34.4)], 0.6, "iron")
        m.loop([(-104, s * 9.4, 5), (-105, s * 12.4, 5), (-102.4, s * 13, 4), (-101.4, s * 11.8, 3.4)], 0.6, "iron")
        m.loop([(-109, s * 7.4, 9), (-111, s * 7.4, 13), (-116, s * 7.4, 14)], 0.6, "iron")
        # The bench's side board, and the foot rail hung from it on straps.
        m.side([(-38, 28.2), (-38, 33.4), (-97, 15.4), (-97, 10)], s * 7.0, 1.5, "wood", 0.2)
        for x in (-42, -67, -92):
            top = 28.4 + (x + 38) * 0.305
            m.side([(x - 0.7, top + 3.2), (x + 0.7, top + 3.2), (x + 0.7, top - 12.4), (x - 0.7, top - 12.4)], s * 10.6, 0.4, "leather", 0)
            m.loop([(x, s * 7.4, top + 3), (x, s * 10.6, top + 3)], 0.4, "leather", 4)
        m.rod((-38, s * 10.6, 16.6), (-96, s * 10.6, -1.0 + 0.6), 0.9, "wood", sides=6)
    for x0, x1, h0, h1 in ((8, 13, 33, 40), (-36, -31, 21, 29), (-68, -64, 10.5, 18), (-113, -103, 1.4, 7.6)):
        half = 7.1 + max(0, -x0) * 0.012  # the planks open to the back
        m.box(x0, x1, -half, half, h0, h1, "wood")
    bench(m, [(-38, 33.2), (-58, 27.1), (-78, 21), (-97, 15.2)], 7.4)
    m.side([(-5, 33.6), (-5, 31.4), (-25, 27.4), (-25, 29.6)], 0, 13.4, "wood", 0.2)  # its bed
    # The wedge under the breech, iron along its foot, and the screw that pushes it.
    m.side([(-6, 33), (-6, 35), (-23, 38.6), (-23, 29)], 0, 7.4, "wood", 0.3)
    m.side([(-23, 37.6), (-23.8, 37.6), (-23.8, 29), (-23, 29)], 0, 7.8, "iron", 0)
    m.rod((-23, 0, 32.6), (-30, 0, 31), 0.9, "steel", sides=8)
    m.loop([(-29.4, -3.4, 31.2), (-29.4, 3.4, 31.2)], 0.55, "iron")
    m.box(-111, -105, -3.2, 3.2, 7.2, 8.4, "iron", 0)
    m.eye(-108, 0, 8.6, 2.3, 0.7, "iron")  # the limber's spike comes up through here
    m.eye(-114.8, 0, 5.4, 2.4, 0.55, "iron")
    return m


def french():
    """The Year XI carriage: two long planks on edge, splayed to the back and tied by transoms."""
    m = Mesh()
    axle(m, 28.5, 23, 38, 6.4, 7.6)
    m.box(-3, 3, -23, 23, 31.4, 33, "iron", 0)
    line = [(13, 28), (14, 38.5), (12, 42.4), (-8, 43), (-12, 42), (-15, 38.8), (-38, 31.5), (-68, 14.6), (-84, 7.6), (-88, 3.4), (-84, 0.3), (-76, 0.2), (-66, 4.4), (-38, 18.6), (-14, 27), (4, 27)]
    for s in (-1, 1):
        m.side(line, s * 6.6, 3.7, "wood", 0.45, 0.035)
        capsquare(m, 2.5, 42.7, s * 6.7, 2.9)
        # Iron along the top edge, round the toe, and in bands down the plank, as the Invalides gun wears it.
        m.side([(-15, 39.4), (-15, 38.4), (-38, 31.0), (-68, 14.1), (-68, 15.1), (-38, 32.1)], s * 6.6, 3.0, "iron", 0, 0.035)
        m.side([(14.2, 28), (14.4, 38.6), (12.2, 42.8), (11.4, 42.4), (13.4, 38.4), (13.2, 28)], s * 6.6, 4.0, "iron", 0, 0.035)
        m.side([(-70, 13.6), (-84, 7.6), (-88.4, 3.4), (-84, -0.1), (-76, -0.1), (-76, 0.6), (-83.6, 0.6), (-87.4, 3.4), (-83.6, 6.9), (-70, 12.8)], s * 6.6, 4.1, "iron", 0, 0.035)
        for x, h0, h1 in ((-14, 26.6, 39), (-40, 17.2, 30.8), (-62, 6, 18)):
            m.side([(x - 0.9, h0), (x + 0.9, h0 + 0.6), (x + 0.9, h1 + 0.6), (x - 0.9, h1)], s * 6.6, 4.1, "iron", 0, 0.035)
        for x, h in ((-8, 34), (-24, 30), (-31, 26), (7, 33)):
            m.side([(x - 1, h - 1), (x + 1, h - 1), (x + 1, h + 1), (x - 1, h + 1)], s * 8.7, 1.0, "iron", 0.25, 0.035)
        m.eye(8, s * 9.4, 33, 1.9, 0.45, "iron", False)  # the drag rope's hook and ring
        m.rod((8, s * 8, 35), (8, s * 9.8, 35), 0.6, "iron", sides=5)
        # Sockets for the two handspikes that stick out behind.
        m.loop([(-74, s * 8.6, 11.4), (-74, s * 12.6, 11.8), (-78, s * 12.6, 10), (-78, s * 8.6, 9.6)], 0.5, "iron")
    for x0, x1, h0, h1 in ((8, 12.4, 28, 34), (-16, -12, 26, 32), (-46, -41, 17.5, 25.5), (-83, -72, 3, 8.4)):
        m.box(x0, x1, -5.6 + min(0, x0 * 0.035), 5.6 - min(0, x0 * 0.035), h0, h1, "wood")
    # The bed the breech lies on, hinged ahead, and the screw under it.
    m.side([(-6, 34.2), (-6, 32.2), (-30, 32.0), (-30, 34.4)], 0, 8.4, "wood")
    m.rod((-26, 0, 21), (-26, 0, 32.4), 1.0, "steel", sides=8)
    m.loop([(-26, -4, 25), (-26, 4, 25)], 0.5, "iron")
    m.box(-28, -24, -6.6, 6.6, 27, 29, "iron")
    m.box(-83, -72, -5, 5, 8.0, 9.2, "iron", 0)
    m.eye(-79, 0, 9.6, 2.9, 0.8, "iron")  # the pintle's hole, ringed with iron
    return m


def twelve():
    """Gribeauval's carriage for the 12-pounder: the Year XI one's elder, two heavy planks with a second pair of trunnion
    seats further back (the barrel rode there on long marches) and iron handles on the trail to lift it by."""
    m = Mesh()
    axle(m, 28.8, 23, 38.5, 7.4, 8.6)
    m.box(-3.6, 3.6, -23, 23, 32.4, 34, "iron", 0)
    c, thick, lean = 9.4, 4.4, 0.02
    line = [(16, 28), (17, 38), (14.6, 42.4), (-10.4, 42.9), (-12, 40.9), (-14.4, 40.9), (-16, 43), (-20, 42.4), (-24, 38.6), (-43, 31),
            (-75, 14.8), (-92, 7.8), (-96.5, 3.6), (-92, 0.3), (-83, 0.2), (-72, 4.6), (-43, 18), (-16, 26.4), (4, 26.6)]
    for s in (-1, 1):
        m.side(line, s * c, thick, "wood", 0.45, lean)
        capsquare(m, 2.5, 42.6, s * c, 3.4, 2.9)
        m.side([(-24, 39.2), (-24, 38.1), (-43, 30.5), (-75, 14.3), (-75, 15.4), (-43, 31.6)], s * c, thick - 0.6, "iron", 0, lean)
        m.side([(17.2, 28), (17.5, 38.1), (14.8, 42.8), (13.8, 42.4), (16.3, 37.9), (16.1, 28)], s * c, thick + 0.4, "iron", 0, lean)
        m.side([(-77, 13.9), (-92, 7.8), (-97, 3.6), (-92, -0.1), (-83, -0.1), (-83, 0.6), (-91.6, 0.6), (-96, 3.6), (-91.6, 7.1), (-77, 13.1)], s * c, thick + 0.4, "iron", 0, lean)
        for x, h0, h1 in ((-22.5, 24, 39.2), (-46, 16.4, 29.8), (-68, 6, 18.6)):
            m.side([(x - 1, h0), (x + 1, h0 + 0.6), (x + 1, h1 + 0.6), (x - 1, h1)], s * c, thick + 0.4, "iron", 0, lean)
        for x, h in ((-9, 34), (-18, 31), (-31, 27.4), (-37, 24), (9, 33)):
            m.side([(x - 1.1, h - 1.1), (x + 1.1, h - 1.1), (x + 1.1, h + 1.1), (x - 1.1, h + 1.1)], s * (c + thick / 2 + 0.2), 1.0, "iron", 0.25, lean)
        out = c + thick / 2
        m.eye(10, s * (out + 0.8), 34, 2.1, 0.5, "iron", False)  # the drag rope's hook and ring
        m.rod((10, s * (out - 0.6), 36.1), (10, s * (out + 1.2), 36.1), 0.7, "iron", sides=5)
        m.loop([(-51, s * (c + 0.4), 26.4), (-51.6, s * (c + 0.8), 31.6), (-58.6, s * (c + 1), 28), (-58.4, s * (c + 0.8), 22.8)], 0.6, "iron")  # the lifting handles
        m.loop([(-81, s * (out + 1), 11.4), (-81, s * (out + 4.4), 11.8), (-85, s * (out + 4.4), 10), (-85, s * (out + 1), 9.6)], 0.55, "iron")
    for x0, x1, h0, h1 in ((9, 14, 28, 34), (-20, -15, 26, 32), (-52, -47, 17, 25), (-91, -79, 3, 8.6)):
        half = c - 1 + max(0, -x0) * lean
        m.box(x0, x1, -half, half, h0, h1, "wood")
    # The bed under the breech and its screw.
    m.side([(-10, 35.2), (-10, 33), (-37, 32), (-37, 35.4)], 0, 11, "wood")
    m.rod((-32, 0, 20), (-32, 0, 33), 1.15, "steel", sides=8)
    m.loop([(-32, -4.6, 24), (-32, 4.6, 24)], 0.55, "iron")
    m.box(-34.4, -29.6, -9, 9, 26, 28.4, "iron")
    m.box(-91, -79, -7, 7, 8.2, 9.5, "iron", 0)
    m.eye(-87, 0, 9.9, 3.0, 0.85, "iron")
    return m


def austrian12():
    """The Liechtenstein carriage for the 12-pounder: the cavalry gun's two planks, heavier, without the bench or the two
    feet it was longer by."""
    m = Mesh()
    axle(m, 26.8, 23, 38.5, 7.2, 8.2)
    c, thick, lean = 8.6, 4.1, 0.016
    line = [(17.4, 33.4), (15, 42.6), (0, 39.8), (-20, 34.6), (-31, 30.6), (-90, 11.0), (-98, 9.2), (-106, 10.6), (-109, 5.2), (-105.6, 1.2), (-98, 0), (-90, 0.2), (-80, 3), (-31, 18.6), (-20, 21.8), (3, 27.6)]
    for s in (-1, 1):
        out = c + thick / 2
        m.side(line, s * c, thick, "wood", 0.45, lean)
        capsquare(m, 5.1, 41.1, s * c, 3.1, 2.4)
        for x, tilt, h0, h1 in ((-25, 2.9, 19.8, 33.0), (-1, 2.8, 26.2, 40), (-52, 2.6, 11.6, 24.2)):  # broad bands down the cheek
            m.side([(x - 1.5 + tilt, h0), (x + 1.5 + tilt, h0 + 0.8), (x + 1.5, h1 + 0.8), (x - 1.5, h1)], s * c, thick + 0.5, "iron", 0, lean)
        m.side([(17.7, 33.4), (15.2, 43), (13.9, 42.7), (16.2, 33.1)], s * c, thick + 0.4, "iron", 0, lean)
        m.side([(-20, 35.2), (-20, 34.2), (-31, 30.2), (-52, 23.2), (-52, 24.2), (-31, 31.2)], s * c, thick - 0.6, "iron", 0, lean)
        m.side([(-72, 9.8), (-94, 3.0), (-94, 5.0), (-72, 11.8)], s * c, thick + 0.5, "iron", 0, lean)  # the straps at its end, and its shoe
        m.side([(-97, -0.2), (-94.6, -0.2), (-94.6, 10.2), (-97, 9.7)], s * c, thick + 0.5, "iron", 0, lean)
        m.side([(-101, 0.4), (-106, 0.9), (-109.4, 5.2), (-106.4, 11), (-101, 10), (-101, 9.4), (-105.8, 10.2), (-108.6, 5.4), (-105.6, 1.6), (-101, 1)], s * c, thick + 0.6, "iron", 0, lean)
        for x, h in ((-13, 30), (-37, 23), (9, 35)):
            m.side([(x - 1.4, h - 1.4), (x + 1.4, h - 1.4), (x + 1.4, h + 1.4), (x - 1.4, h + 1.4)], s * (out + 0.1), 1.3, "iron", 0.3, lean)
        m.loop([(12, s * (out - 0.6), 36), (13, s * (out + 3.6), 36), (10.2, s * (out + 4.4), 34.4), (9.4, s * (out + 3), 33.4)], 0.7, "iron")  # hooks for the drag ropes
        m.loop([(-92, s * (out + 1.2), 5.6), (-93, s * (out + 5.2), 5.6), (-90.2, s * (out + 5.8), 4.6), (-89.2, s * (out + 4.6), 4)], 0.7, "iron")
        m.loop([(-99, s * c, 9.4), (-101.4, s * c, 14.4), (-107.4, s * c, 15.4)], 0.7, "iron")  # the lever that shifts the trail
    for x0, x1, h0, h1 in ((8.6, 14.2, 32, 39), (-37, -31, 19, 27.6), (-66, -61, 8.6, 16.6), (-105.4, -93.6, 1.4, 8.4)):
        half = c - 1 + max(0, -x0) * lean
        m.box(x0, x1, -half, half, h0, h1, "wood")
    # The wedge under the breech on its bed, and the screw that pushes it.
    m.side([(-4, 32.4), (-4, 30), (-31, 24.4), (-31, 27)], 0, 14.4, "wood", 0.2)
    m.side([(-7, 31.4), (-7, 33.4), (-29, 37.2), (-29, 26.4)], 0, 8.6, "wood", 0.3)
    m.side([(-29, 36), (-29.9, 36), (-29.9, 26.6), (-29, 26.6)], 0, 9.0, "iron", 0)
    m.rod((-29, 0, 30.4), (-38, 0, 28.6), 1.05, "steel", sides=8)
    m.loop([(-37.2, -4, 28.8), (-37.2, 4, 28.8)], 0.65, "iron")
    m.box(-103, -96, -3.6, 3.6, 8, 9.3, "iron", 0)
    m.eye(-99.4, 0, 9.6, 2.6, 0.8, "iron")  # the limber's spike comes up through here
    m.eye(-107.6, 0, 6, 2.7, 0.65, "iron")
    return m


def russian():
    """The 1805 carriage of the heavy Russian pieces: two deep planks in one straight slope to the ground, all their edges
    bound in black, flower-shaped washers, a wedge on a screw under the breech, a drag chain on the breast."""
    m = Mesh()
    axle(m, 26.5, 23, 38.5, 7.2, 8.4)
    c, thick, lean = 9.3, 4.0, 0.018
    line = [(14.6, 27), (15.6, 41), (13.4, 42), (-3, 42), (-7, 40.2), (-30, 31.4), (-78, 11.4), (-88, 8.8), (-92.4, 4.4), (-89, 0.6), (-80, 0), (-70, 1.6), (-30, 17.6), (-8, 24), (2, 25)]
    for s in (-1, 1):
        out = c + thick / 2
        m.side(line, s * c, thick, "wood", 0.45, lean)
        capsquare(m, 2.5, 41.8, s * c, 3.0, 2.7)
        m.side([(-7, 41), (-7, 39.8), (-30, 31), (-78, 11), (-78, 12.1), (-30, 32.3)], s * c, thick - 0.4, "iron", 0, lean)  # the bound top edge
        m.side([(15, 27), (16, 41.2), (13.6, 42.4), (12.8, 41.7), (14.9, 40.6), (13.9, 27)], s * c, thick + 0.4, "iron", 0, lean)
        m.side([(-76, 12.4), (-88, 9.2), (-92.9, 4.4), (-89.2, 0.2), (-80, -0.3), (-80, 0.5), (-88.7, 1.2), (-91.7, 4.4), (-87.6, 8.3), (-76, 11.5)], s * c, thick + 0.5, "iron", 0, lean)
        for x, h0, h1 in ((-33, 16.2, 30.3), (-38.4, 14, 28.1), (-68, 2.2, 15.8)):  # bands, two of them close behind the breech
            m.side([(x - 1.1, h0), (x + 1.1, h0 + 0.8), (x + 1.1, h1 + 0.8), (x - 1.1, h1)], s * c, thick + 0.5, "iron", 0, lean)
        for x, h in ((-13, 31), (-24, 26)):  # washers like a flower: two squares, one on its corner
            m.side([(x - 1.5, h - 1.5), (x + 1.5, h - 1.5), (x + 1.5, h + 1.5), (x - 1.5, h + 1.5)], s * (out + 0.1), 0.8, "iron", 0, lean)
            m.side([(x - 2.3, h), (x, h - 2.3), (x + 2.3, h), (x, h + 2.3)], s * (out + 0.1), 0.6, "iron", 0, lean)
            m.rod((x, s * (out + 0.2 - x * lean), h), (x, s * (out + 1.7 - x * lean), h), 0.85, "iron", sides=6)
        m.eye(-15, s * (out + 0.75), 36, 1.6, 0.42, "iron", False)
        m.rod((-15, s * (out - 0.4), 37.5), (-15, s * (out + 1.2), 37.5), 0.55, "iron", sides=5)
        m.loop([(4, s * (out - 0.4), 36.4), (3.4, s * (out + 1), 37), (0.6, s * (out + 1), 34.6), (3.2, s * (out + 1), 31), (6.6, s * (out + 1), 33.6), (5.6, s * (out - 0.4), 35.4)], 0.85, "iron")  # the breast's drag hook
        m.loop([(-52, s * (out + 0.6), 19), (-52.6, s * (out + 3.4), 20), (-60, s * (out + 3.4), 17), (-60, s * (out + 0.6), 15.8)], 0.6, "iron")  # handles to lift the trail by
        m.eye(-82, s * (out + 2.2), 5.4, 2.5, 0.6, "iron", False)
        m.rod((-82, s * (out + 0.8), 7.8), (-82, s * (out + 2.6), 7.8), 0.7, "iron", sides=5)
    for x0, x1, h0, h1 in ((8, 13.6, 28, 34), (-44, -38.6, 14.6, 23), (-88, -76, 2, 8.4)):
        half = c - 1 + max(0, -x0) * lean
        m.box(x0, x1, -half, half, h0, h1, "wood")
    # The bed between the planks with the wedge on it, the screw behind that draws it, its crank across.
    m.side([(-7, 31.6), (-7, 29), (-41, 21.4), (-41, 24)], 0, 15.6, "wood", 0.2)
    m.side([(-9, 30.6), (-9, 32.2), (-32, 35.6), (-32, 25.4)], 0, 10.6, "wood", 0.3)
    m.side([(-32, 35), (-32.9, 35), (-32.9, 25.4), (-32, 25.4)], 0, 11, "iron", 0)
    m.rod((-32.4, 0, 29.6), (-42, 0, 27.4), 1.0, "steel", sides=8)
    m.loop([(-41.2, -4.4, 27.6), (-41.2, 4.4, 27.6)], 0.7, "brass")
    # The chain hanging on the breast.
    for k in range(4):
        m.eye(14.6, 0, 30.4 - k * 2.5, 1.5, 0.42, "iron", False)
    m.rod((13.2, 0, 31.8), (15.2, 0, 31.8), 0.7, "iron", sides=5)
    m.box(-88, -76, -7, 7, 8.0, 9.3, "iron", 0)
    m.eye(-83, 0, 9.7, 2.9, 0.85, "iron")
    return m


# ---- the mortar: 12 pouces, Gribeauval's iron bed and the tube with Gomer's cone-shaped chamber
def mortar_barrel():
    """81 cm long with a mouth of 32.5 cm: 0 in the trunnions, close to the breech."""
    m = Mesh()
    skin = [(-7.6, 2.6), (-7, 5.0), (-5.4, 6.6), (0, 7.7), (4, 8.4), (5.6, 8.8), (5.7, 9.3), (7.2, 9.3), (7.3, 8.9), (18.4, 8.9), (18.5, 9.4),
            (19.7, 9.4), (19.8, 9.0), (21.8, 9.2), (22.2, 10.1), (23.7, 10.1), (24.3, 9.6)]
    m.lathe(skin + [(24.3, 6.9), (23.6, 6.4), (19.2, 6.4)], "brass", 18, "black")
    m.tube([(0, -17.8, 0, 3.8), (0, 17.8, 0, 3.8)], "brass", 12)
    for s in (-1, 1):  # the webs that carry the shock into the trunnions
        m.rod((8.5, s * 7.4, 0), (1.2, s * 14.2, 0), 3.3, "brass", 3.0, 8)
    m.loop([(10.4, -3.8, 8), (10.8, -3.8, 11.2), (11.4, -2.6, 12), (11.4, 2.6, 12), (10.8, 3.8, 11.2), (10.4, 3.8, 8)], 0.95, "brass", 6)
    m.box(-0.8, 3.4, -2.6, 2.6, 6.6, 9.0, "brass")  # the pan, and the vent in it
    m.tube([(1.3, 0, -8.6, 0.6), (1.3, 0, -9.12, 0.6)], "black", 6)
    return m


def mortar_bed():
    """Two cast iron cheeks bolted through three timbers. Stands on 0; the trunnions lie 19.3 up."""
    m = Mesh()
    cheek = [(24, 0.8), (24, 12.6), (22.6, 14.8), (20, 14.6), (15, 11.6), (10, 12.4), (5.8, 15.4), (4.4, 19.4), (3.3, 16.9), (1.4, 15.6), (-1.4, 15.6), (-3.3, 16.9),
             (-4.3, 19.6), (-4.6, 22.4), (-9.4, 22.8), (-17, 18.4), (-22, 13), (-27, 12), (-30, 10.4), (-30, 6.6), (-27.4, 5.4), (-27.4, 0.8), (-26, 0), (22.8, 0)]
    for s in (-1, 1):
        m.side(cheek, s * 14.4, 6.2, "iron", 0.6)
        for x, h, r, out in ((19, 6, 1.7, 23.2), (-22.6, 6, 1.7, 23.2), (-15, 13.6, 1.3, 19.4), (9, 6, 1.3, 19.0)):
            m.rod((x, s * 16, h), (x, s * out, h), r, "iron", sides=8)
            m.rod((x, s * (out - 2.2), h), (x, s * (out - 0.6), h), r * 1.45, "iron", sides=6)  # its nut
        m.side([(4.6, 19.2), (3.5, 16.7), (1.4, 15.4), (-1.4, 15.4), (-3.5, 16.7), (-4.5, 19.4), (-5.3, 19.4), (-4.2, 16.2), (-1.7, 14.7), (1.7, 14.7), (4.2, 16.2), (5.3, 19.2)], s * 14.4, 6.6, "steel", 0)
    m.side([(13, 3), (22.6, 3), (22.6, 15), (19, 15.4), (18.4, 23.4), (13, 18)], 0, 23.4, "maple", 0.4)  # the bolster the tube lies on
    m.box(20.4, 23, -11.8, 11.8, 5, 7, "iron", 0)
    m.box(20.4, 23, -11.8, 11.8, 11, 13, "iron", 0)
    m.box(-26, -13, -11.6, 11.6, 3.4, 12.4, "maple", 0.6)
    m.box(-14, 15, -11.6, 11.6, 1, 5, "maple", 0.3)
    return m


def iron_mortar_barrel():
    """The British 10-inch land service mortar in cast iron, 33 inches long, 16 cwt: one plain drum on a round breech."""
    m = Mesh()
    skin = [(-4, 2.4), (-3.4, 4.6), (-1.6, 6.4), (2, 7.6), (6, 8.3), (10.8, 8.7), (10.9, 9.2), (12.6, 9.2), (12.7, 8.75), (25.4, 8.75), (25.6, 9.2), (26.6, 9.6), (28.2, 9.6), (29, 9.1)]
    m.lathe(skin + [(29, 5.35), (28.3, 5.0), (23.6, 5.0)], "iron", 18, "black")
    m.tube([(0, -15.6, 0, 3.1), (0, 15.6, 0, 3.1)], "iron", 12)
    for s in (-1, 1):
        m.rod((7, s * 6, 0), (1, s * 10, 0), 2.6, "iron", 2.4, 8)
    m.loop([(15, -2.4, 8), (15, -2.4, 10.6), (15, 0, 11.6), (15, 2.4, 10.6), (15, 2.4, 8)], 0.9, "iron", 6)  # its one lug
    m.box(-0.6, 2.6, -2, 2, 5.6, 8.2, "iron")
    m.tube([(1, 0, -7.9, 0.55), (1, 0, -8.32, 0.55)], "black", 6)
    return m


def iron_mortar_bed():
    """Its cast bed, painted grey: two humped cheeks on runners, their ends rolled over, a big wooden quoin ahead under
    the tube. The trunnions lie 15.5 up."""
    m = Mesh()
    cheek = [(34, 1.4), (34, 6.6), (36, 8.6), (35.6, 11.2), (33.2, 12.4), (30, 11.4), (25, 10.8), (18, 12.4), (10, 15.8), (4.4, 16.6), (3.3, 14.2), (1.4, 12.5), (-1.4, 12.5), (-3.3, 14.2),
             (-4.4, 16.6), (-8, 16), (-12, 12.6), (-15.4, 10.8), (-18, 12), (-20.6, 11), (-21, 8.4), (-19.4, 6.4), (-19.4, 1.4)]
    for s in (-1, 1):
        m.side(cheek, s * 12.6, 4.4, "wood", 0.5)
        m.side([(35.6, 0), (35.6, 2), (-20.8, 2), (-20.8, 0)], s * 12.6, 7.2, "wood", 0.4)
        hoop = [(6.6, 15.9), (4.6, 17.9), (2.6, 19.7), (0, 20.3), (-2.6, 19.7), (-4.6, 17.9), (-6.6, 15.9)]
        m.side(hoop + [(-4.4, 15.6), (-3.2, 17), (-1.8, 18.4), (0, 18.8), (1.8, 18.4), (3.2, 17), (4.4, 15.6)], s * 12.6, 3.4, "iron", 0.2)
        for x, h in ((28, 6.6), (-14.6, 6.4)):  # the bolts a handspike shifts it by
            m.rod((x, s * 14, h), (x, s * 18.3, h), 1.5, "iron", sides=8)
            m.rod((x, s * 14.6, h), (x, s * 15.7, h), 2.3, "iron", sides=6)
        for x, h in ((13, 7), (3, 7)):
            m.rod((x, s * 14.4, h), (x, s * 15.4, h), 1.1, "iron", sides=6)
    for x, h, r in ((-14.6, 6.4, 1.5), (32, 5.4, 1.4), (6, 5, 1.4)):
        m.rod((x, -13, h), (x, 13, h), r, "iron", sides=8)
    m.box(12.6, 28.6, -10.6, 10.6, 2.2, 11.8, "wood", 0.4)
    m.side([(13, 11.4), (28.4, 11.4), (28.4, 23.6), (21.4, 24.2), (14.6, 17.4)], 0, 20.6, "maple", 0.5)
    m.box(27.9, 29.1, -10.7, 10.7, 14, 16.2, "iron", 0)
    return m


def royal_barrel():
    """The brass 5 1/2 inch "Royal" of 1794: 16 1/4 inches long, all of it."""
    m = Mesh()
    skin = [(-2.65, 1.2), (-2.2, 2.5), (-0.8, 3.4), (2.2, 3.95), (4.6, 4.2), (4.7, 4.65), (5.3, 4.65), (5.4, 4.3), (6.0, 4.3), (6.1, 4.6), (6.6, 4.6), (6.7, 4.2), (9.6, 4.15), (11, 4.5), (12.2, 5.3), (13, 5.4), (13.6, 5.1)]
    m.lathe(skin + [(13.6, 3.05), (13.1, 2.8), (9.8, 2.8)], "brass", 16, "black")
    m.tube([(0, -8.5, 0, 1.7), (0, 8.5, 0, 1.7)], "brass", 10)
    m.box(1.0, 3.2, -1.1, 1.1, 3.4, 4.9, "brass", 0.2)
    m.tube([(2.1, 0, -4.7, 0.42), (2.1, 0, -5.02, 0.42)], "black", 6)
    return m


def royal_bed():
    """Its bed, one block of wood painted black with rings to carry it by; the trunnions lie 8.2 up."""
    m = Mesh()
    m.side([(14.3, 0.3), (14.3, 9.4), (13.2, 10.5), (-17, 10.5), (-18, 9.4), (-18, 1.6), (-16.6, 0), (14, 0)], 0, 15.7, "dark", 0.6)
    for s in (-1, 1):
        m.side([(5.6, 10.2), (4.6, 11.3), (1.9, 11.5), (0, 11.9), (-1.9, 11.5), (-4.6, 11.3), (-5.6, 10.2)], s * 6.3, 2.0, "iron", 0.2)  # the straps over the trunnions
        for x in (-5.6, 5.6):
            m.eye(x, s * 6.3, 11.4, 1.0, 0.42, "iron", False)
        m.loop([(4.8, s * 7.7, 10.8), (5.2, s * 8.3, 8.4), (4.8, s * 8.2, 5.6)], 0.32, "iron", 4)  # a key on its chain
        for x in (9.4, -14):
            m.rod((x, s * 7.4, 6.6), (x, s * 8.7, 6.6), 0.55, "iron", sides=5)
            m.eye(x, s * 8.5, 5.4, 1.35, 0.35, "iron", False)
    return m


def royal_shell():
    """A 5 1/2 inch shell, 0 in its middle, the fuse ahead."""
    m = Mesh()
    m.tube([(2.66 * math.sin(a), 0, 0, max(2.66 * math.cos(a), 0.05)) for a in (math.radians(d) for d in (-88, -58, -30, 0, 30, 58, 88))], "iron", 10)
    m.tube([(2.4, 0, 0, 0.5), (3.7, 0, 0, 0.42)], "maple", 6)
    return m


def royal_box():
    """An open box with the next shells."""
    m = Mesh()
    m.box(-9.6, 9.6, -6.6, 6.6, 0, 1, "maple", 0.2)
    for s in (-6.1, 6.1):
        m.box(-9.6, 9.6, s - 0.5, s + 0.5, 0.6, 5.6, "maple", 0.2)
        m.loop([(-3, s * 1.08, 3.4), (-2, s * 1.3, 2.4), (2, s * 1.3, 2.4), (3, s * 1.08, 3.4)], 0.4, "paper")
    for x in (-9.1, 9.1):
        m.box(x - 0.5, x + 0.5, -5.8, 5.8, 0.6, 5.6, "maple", 0.2)
    for x in (-5.8, 0, 5.8):
        for s in (-2.8, 2.8):
            ball(m, x, s, 3.4, 2.66, "iron", 8)
            m.rod((x, s, 5.7), (x, s, 7.2), 0.5, "maple", 0.42, 6)
    return m


def mortar_platform():
    """Two sleepers' worth of planks, laid across."""
    m = Mesh()
    for k in range(9):
        x = -42 + k * 9.4
        d = (0, 0.5, -0.4, 0.3, -0.6, 0.2, 0.6, -0.3, 0)[k]
        m.box(x, x + 9.1, -27 + d, 27 + d, 0.4, 2.2 - abs(d) * 0.2, "maple", 0.25)
    for s in (-1, 1):
        m.box(-41.6, 42, s * 19 - 3, s * 19 + 3, -1.2, 0.8, "dark", 0)
    return m


def ball(m, x, s, h, r, colour, sides):
    m.tube([(x, s, -(h + r * math.sin(a)), max(r * math.cos(a), 0.05)) for a in (math.radians(d) for d in ((-88, -62, -36, -12, 12, 36, 62, 88) if sides > 9 else (-88, -50, -16, 16, 50, 88)))], colour, sides)


def mortar_shell(m=None, x=0.0, s=0.0, h=0.0):
    """A 12-inch bomb, 0 in its middle: the fuse on top and the two lugs its hooks take."""
    alone = m is None  # not one of the pile
    m = m or Mesh()
    ball(m, x, s, h, 6.1, "iron", 12 if alone else 9)
    m.rod((x, s, h + 5.6), (x, s, h + 7.6), 0.95, "maple", 0.8, 7)
    for k in (-1, 1):
        if not alone:
            m.box(x - 1.5, x + 1.5, s + k * 3.4 - 0.5, s + k * 3.4 + 0.5, h + 4, h + 6.8, "steel", 0)
            continue
        m.eye(x, s + k * 3.4, h + 5.7, 1.35, 0.42, "steel", False)
        # the double hook it hangs from
        m.loop([(x + 0.6, s + k * 3.4, h + 6.2), (x, s + k * 3.6, h + 6.9), (x, s + k * 2.8, h + 7.4), (x, s, h + 8.0)], 0.45, "iron", 5)
    if alone:
        m.eye(x, s, h + 8.7, 1.0, 0.45, "iron", False)
    return m


def mortar_bar():
    """The bar two men carry a bomb by, across them: 54 inches."""
    m = Mesh()
    m.tube([(0, -27, 0, 1.0), (0, -8, 0, 1.25), (0, 8, 0, 1.25), (0, 27, 0, 1.0)], "maple", 7)
    m.tube([(0, -1.6, 0, 1.5), (0, 1.6, 0, 1.5)], "iron", 7)
    return m


def mortar_pile():
    """The next bombs, on a plank bed."""
    m = Mesh()
    for s in (-7.5, 7.5):
        m.box(-22, 22, s - 2.4, s + 2.4, 0, 2.4, "maple", 0.3)
    for x in (-18, 18):
        m.box(x - 1.5, x + 1.5, -9, 9, 0.4, 1.8, "maple", 0)
    for x in (-13, 0, 13):
        for s in (-6.4, 6.4):
            mortar_shell(m, x, s, 7.4)
    return m


def mortar_powder():
    """The charge in its leather bucket."""
    m = Mesh()
    m.tube([(5, 0, 0, 3.0), (-5, 0, 0, 2.4)], "leather", 9)
    m.tube([(4.8, 0, 0, 2.6), (5.12, 0, 0, 2.6)], "black", 9)
    m.loop([(4.6, -2.9, 0), (8.4, -1.6, 0), (8.4, 1.6, 0), (4.6, 2.9, 0)], 0.35, "leather", 4)
    return m


def mortar_plumb():
    """The line and bob the gunner lays it by: 0 at his fingers, the bob ahead."""
    m = Mesh()
    m.tube([(-0.6, 0, 0, 0.35), (0.6, 0, 0, 0.35)], "maple", 5)
    m.tube([(0, 0, 0, 0.16), (17, 0, 0, 0.16)], "white", 4)
    m.tube([(16.6, 0, 0, 0.4), (17.6, 0, 0, 1.0), (20, 0, 0, 0.25)], "brass", 7)
    return m


def rope():
    """A drag rope from the hook at the gun (0) to a hauler's hands, 66 inches, with its wooden grip."""
    m = Mesh()
    m.loop([(2.4, 0, 0), (0.4, 0, 1.1), (-0.8, 0, 0), (0.4, 0, -1.1), (2.4, 0, 0)], 0.45, "iron", 5)
    m.tube([(1.8, 0, 0, 0.55), (62, 0, 0, 0.55)], "paper", 6)
    m.tube([(61, -7, 0, 0.8), (61, 7, 0, 0.8)], "maple", 6)
    return m


def chest(m, x0, x1, s0, s1, h0, h1, lid="steel"):
    m.box(x0, x1, s0, s1, h0, h1, "wood", 0.5)
    m.box(x0 - 0.6, x1 + 0.6, s0 - 0.6, s1 + 0.6, h1, h1 + 1.2, lid, 0.35)
    for h in (h0 + 1.2, h1 - 4):  # corner irons
        for s in (s0, s1):
            for x in (x0, x1):
                m.box(x - 1.4, x + 1.4, s - 1.4, s + 1.4, h, h + 1.4, "iron", 0)
                m.box(x - 0.25, x + 0.25, s - 2.6, s + 2.6, h, h + 1.4, "iron", 0)
    m.box(x0 - 0.8, x0 + 0.2, (s0 + s1) / 2 - 1, (s0 + s1) / 2 + 1, h1 - 4, h1 + 1.4, "iron", 0)
    for s in (s0, s1):  # the handles gunners sit between
        out = math.copysign(1.6, s - (s0 + s1) / 2)
        m.loop([(x0 + 2, s, h1 - 1), (x0 + 2, s + out, h1 + 3.4), (x1 - 2, s + out, h1 + 3.4), (x1 - 2, s, h1 - 1)], 0.42, "iron")


def limber_british():
    """Two boxes side by side for two gunners to sit on, a small one between, and shafts set to the right: the off
    wheel horse goes between them, the near one, with its driver, beside it."""
    m = Mesh()
    axle(m, 30, 24.5, 36.5)
    for s in (-13, 0, 13):  # the futchells, from the axle to the splinter bar
        m.side([(-9, 32.4), (-9, 36), (27, 35.4), (27, 32.4)], s, 3.2, "wood")
    m.box(25, 29, -30, 31, 32.6, 36, "wood")
    m.box(9.4, 21, -20, 20, 35.2, 36.6, "wood", 0)  # the footboard
    for s in (-1, 1):
        a, b = sorted((s * 3.2, s * 22.4))
        chest(m, -9, 9, a, b, 35.4, 50)
        m.eye(30, s * 13 - 8.4 if s < 0 else -9, 34, 1.3, 0.4, "iron")
    m.box(-9.6, -1, -2.8, 2.8, 35.4, 44, "wood")
    m.box(-10, -0.6, -3.1, 3.1, 43.7, 44.9, "steel", 0)
    for s in (3.5, 29.5):  # the shafts rise and bend in to the horse's shoulders
        m.tube([(20, s, -34, 1.7), (38, s, -35, 1.9), (70, s, -40, 1.7), (108, s, -44, 1.35)], "wood", 6)
        m.rod((92, s, 42), (94, s, 42.4), 2.0, "iron")
    # The hook the gun's eye drops over, and its key's chain.
    m.box(-9.8, -8.6, -4, 4, 26, 35, "iron", 0)
    m.loop([(-9, 0, 27), (-13, 0, 26), (-14.6, 0, 28), (-14.6, 0, 32)], 0.95, "iron", 6)
    m.loop([(-9.6, 3.2, 30), (-10.4, 3.2, 26), (-10, 3.2, 20)], 0.3, "iron", 4)
    return m


def pole(m, h, tip, long, s=0):
    m.tube([(6, s, -h, 2.1), (long * 0.5, s, -(h + tip) / 2, 1.9), (long, s, -tip, 1.35)], "wood", 7)
    m.rod((long - 4, s, tip - 0.1), (long + 0.6, s, tip), 1.65, "iron")
    m.loop([(long - 2, s, tip - 1), (long - 1, s, tip - 5), (long + 2, s, tip - 5.4)], 0.4, "iron", 4)
    m.loop([(long - 6, -9, tip + 0.4), (long - 6, 9, tip + 0.4)], 0.8, "wood")  # the bar that holds the horses' collars


def limber_austrian():
    """No chest: the spike stands in an iron dish over the axle (the rounds came up on two pack horses)."""
    m = Mesh()
    axle(m, 21, 23, 36, 6.2, 7)
    m.box(-4.4, 4.4, -13, 13, 24.6, 29.4, "wood", 0.8)
    m.tube([(0, 0, -29.2, 6.4), (0, 0, -30.4, 6.8)], "iron", 12)
    m.rod((0, 0, 30), (0, 0, 40), 1.35, "iron", 0.7)
    for s in (-1, 1):
        m.side([(-6, 24), (-6, 27.4), (25, 28), (25, 25)], s * 8.5, 3.2, "wood", 0.35)
        m.rod((25, s * 25, 27), (2, s * 22.4, 22), 0.6, "iron", sides=5)
        for x in (-2.6, 2.6):
            m.box(x - 0.6, x + 0.6, s * 10.8 - 1, s * 10.8 + 1, 24.2, 30, "iron", 0)
    m.box(23.6, 27.4, -29, 29, 26, 29.4, "wood")
    pole(m, 27, 33, 116)
    # The tow rope the gun was dragged by in action, coiled on its hook.
    for r in (4.4, 5.4):
        m.eye(-5.4, 17, 24 - r * 0.4, r, 0.7, "paper", False)
    return m


def limber_french():
    """The Gribeauval kind the Year XI guns kept: small wheels, a bolster with the pintle standing in it, no chest (the
    ready rounds ride in a coffer between the gun's cheeks)."""
    m = Mesh()
    axle(m, 22, 23, 35, 6.2, 7)
    m.box(-4, 4, -17, 17, 25.6, 31.2, "wood", 0.8)  # the bolster
    m.box(-4.3, 4.3, -5, 5, 31, 32, "iron", 0)
    m.rod((0, 0, 30), (0, 0, 38.5), 1.35, "iron", 0.8)  # the pintle
    for s in (-1, 1):
        m.side([(-22, 25), (-22, 28), (24, 27.4), (24, 24.4)], s * 9, 3.2, "wood", 0.35, 0.12)
        m.loop([(2, s * 13.4, 30.2), (2, s * 13.4, 36), (-3, s * 13.4, 36), (-3, s * 13.4, 30.2)], 0.45, "iron")
        m.rod((25, s * 24, 28), (2, s * 22, 23), 0.6, "iron", sides=5)
    m.box(-24, -20.4, -16, 16, 27.4, 30.2, "wood")  # the sweep bar the trail slides on
    m.box(23, 26.8, -29, 29, 26.6, 30, "wood")
    pole(m, 27, 33, 116)
    # The coffer of ready rounds, moved here from the trail while the gun is in action.
    return m


def limber_russian():
    """The 1805 limber of the 12-pounder and the half-pood unicorn: low wheels, the pintle on the axle's bolster and a
    small chest of ready rounds ahead of it, under a sloped lid."""
    m = Mesh()
    axle(m, 22, 23, 35, 6.2, 7)
    m.box(-4, 4, -16, 16, 25.6, 31.2, "wood", 0.8)
    m.box(-4.3, 4.3, -5, 5, 31, 32, "iron", 0)
    m.rod((0, 0, 30), (0, 0, 38.5), 1.35, "iron", 0.8)
    for s in (-1, 1):
        m.side([(-20, 25), (-20, 28), (30, 27.4), (30, 24.4)], s * 9.4, 3.2, "wood", 0.35, 0.1)
        m.rod((31, s * 24, 28), (2, s * 22, 23), 0.6, "iron", sides=5)
    m.box(-22, -18.6, -15, 15, 27.4, 30.2, "wood")
    m.box(29, 32.8, -29, 29, 26.6, 30, "wood")
    m.box(8, 26, -15, 15, 27.6, 38, "wood", 0.5)
    m.side([(6.8, 38), (27.2, 38), (27.2, 39.2), (18, 43.2), (16, 43.2), (6.8, 39.2)], 0, 32, "wood", 0.5)
    for s in (-9, 9):
        m.side([(7.7, 28), (7.7, 38.4), (6.5, 39.4), (15.9, 43.6), (18.1, 43.6), (27.5, 39.4), (26.3, 38.4), (26.3, 28)], s, 1.6, "iron", 0)
    for s in (-1, 1):
        m.loop([(13, s * 14.8, 34), (13, s * 17, 33), (21, s * 17, 33), (21, s * 14.8, 34)], 0.5, "iron")
    pole(m, 27, 33, 116)
    return m


def coffer():
    """The French coffer: a chest with a hipped roof, carried between the cheeks on the road."""
    m = Mesh()
    m.box(-12, 12, -8.5, 8.5, 0, 9, "wood", 0.4)
    m.side([(-13, 9), (13, 9), (13, 10), (3, 14.5), (-3, 14.5), (-13, 10)], 0, 18.4, "wood", 0.5)
    for x in (-8, 8):
        m.box(x - 0.7, x + 0.7, -8.8, 8.8, 0, 9.6, "iron", 0)
    for s in (-1, 1):
        m.loop([(-9, s * 8.4, 6), (-9, s * 10.4, 6), (-26, s * 10.4, 6)], 0.9, "wood")
        m.loop([(9, s * 8.4, 6), (9, s * 10.4, 6), (26, s * 10.4, 6)], 0.9, "wood")
    return m


# ---- what the crew handle: each with its grip at 0, its working end ahead
def sponge():
    """Fleece at one end and the rammer's head at the other, 76 inches in all; the fleece is ahead."""
    m = Mesh()
    m.tube([(-34, 0, 0, 0.95), (30, 0, 0, 0.95)], "maple", 7)
    m.tube([(-38.5, 0, 0, 1.45), (-38, 0, 0, 1.75), (-34.5, 0, 0, 1.75), (-33.6, 0, 0, 1.0)], "maple", 9)
    m.tube([(28.8, 0, 0, 1.1), (29.8, 0, 0, 1.75), (36.6, 0, 0, 1.8), (37.4, 0, 0, 1.2)], "white", 9)
    return m


def handspike():
    m = Mesh()
    m.tube([(-10, 0, 0, 1.0), (26, 0, 0, 1.15), (52, 0, 0, 1.5), (58, 0, 0, 1.2)], "maple", 7)
    m.tube([(47, 0, 0, 1.62), (49.5, 0, 0, 1.66)], "iron", 7)
    return m


def bucket():
    m = Mesh()
    m.tube([(0, 0, 9, 3.9), (0, 0, 0, 4.6)], "dark", 10)
    m.tube([(0, 0, 0.3, 4.1), (0, 0, -0.12, 4.1)], "black", 10)
    for d in (2, 7):
        m.tube([(0, 0, d, 4.65 - d * 0.07), (0, 0, d + 1, 4.6 - d * 0.07)], "iron", 10)
    m.loop([(0, -4.6, -1), (0, -4.2, 4), (0, 0, 6), (0, 4.2, 4), (0, 4.6, -1)], 0.32, "iron")
    return m


def portfire():
    """The burning match on its stick."""
    m = Mesh()
    m.tube([(-8, 0, 0, 0.75), (22, 0, 0, 0.65)], "maple", 6)
    m.tube([(21, 0, 0, 0.9), (24, 0, 0, 0.9)], "iron", 6)
    m.tube([(23, 0, 0, 0.55), (33, 0, 0, 0.5)], "paper", 6)
    m.tube([(32.7, 0, 0, 0.6), (34.4, 0, 0, 0.25)], "red", 6)
    return m


def round_shot():
    """A 6-pound ball strapped to its powder bag."""
    m = Mesh()
    m.tube([(6.2, 0, 0, 0.4), (5.6, 0, 0, 1.2), (4.2, 0, 0, 1.75), (2.9, 0, 0, 1.45), (2.4, 0, 0, 1.2)], "iron", 9)
    m.tube([(3.4, 0, 0, 1.6), (1.4, 0, 0, 1.6)], "maple", 9)
    m.tube([(1.6, 0, 0, 1.5), (-5.6, 0, 0, 1.55), (-6.6, 0, 0, 0.8), (-7.6, 0, 0, 0.9)], "red", 9)
    return m


def canister():
    """A tin of 41 small balls on its powder bag."""
    m = Mesh()
    m.tube([(6.6, 0, 0, 1.55), (6.5, 0, 0, 1.75), (0.2, 0, 0, 1.75)], "steel", 9)
    m.tube([(0.5, 0, 0, 1.6), (-1.0, 0, 0, 1.6)], "maple", 9)
    m.tube([(-0.8, 0, 0, 1.5), (-6.6, 0, 0, 1.55), (-7.6, 0, 0, 0.8), (-8.4, 0, 0, 0.9)], "red", 9)
    return m


ITEMS = {}
for _g in ("british", "french", "austrian"):
    ITEMS[f"gun_{_g}_barrel"] = lambda g=_g: barrel(g)
    ITEMS[f"gun_{_g}_carriage"] = globals()[_g]
    ITEMS[f"gun_{_g}_wheel"] = lambda g=_g: wheel(g)
    ITEMS[f"limber_{_g}_body"] = globals()[f"limber_{_g}"]
ITEMS |= {"gun_nine_barrel": lambda: barrel("nine"), "gun_nine_carriage": lambda: british(True), "gun_nine_wheel": lambda: wheel("nine"),
          "gun_twelve_barrel": lambda: barrel("twelve"), "gun_twelve_carriage": twelve, "gun_twelve_wheel": lambda: wheel("twelve"), "gun_rope": rope,
          "mortar_barrel": mortar_barrel, "mortar_bed": mortar_bed, "mortar_platform": mortar_platform, "mortar_shell": mortar_shell, "mortar_bar": mortar_bar,
          "mortar_pile": mortar_pile, "mortar_powder": mortar_powder, "mortar_plumb": mortar_plumb}
ITEMS |= {"gun_austrian12_barrel": lambda: barrel("austrian12"), "gun_austrian12_carriage": austrian12, "gun_austrian12_wheel": lambda: wheel("austrian12"),
          "gun_unicorn_barrel": lambda: barrel("unicorn"), "gun_russian12_barrel": lambda: barrel("russian12"), "gun_russian_carriage": russian,
          "gun_russian_wheel": lambda: wheel("russian"), "limber_russian_body": limber_russian,
          "mortar_iron_barrel": iron_mortar_barrel, "mortar_iron_bed": iron_mortar_bed,
          "mortar_royal_barrel": royal_barrel, "mortar_royal_bed": royal_bed, "mortar_royal_shell": royal_shell, "mortar_royal_box": royal_box}
ITEMS["limber_french_wheel"] = lambda: wheel("french_limber")
ITEMS["limber_austrian_wheel"] = lambda: wheel("austrian_limber")
ITEMS |= {"gun_coffer": coffer, "gun_sponge": sponge, "gun_handspike": handspike, "gun_bucket": bucket,
          "gun_portfire": portfire, "gun_round": round_shot, "gun_canister": canister}

if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for paint in PAINTS:
        arms.save_paint(paint)
    for name in [a for a in sys.argv[2:] if a in ITEMS] or list(ITEMS):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ob = ITEMS[name]().object(name, arms.material("gun_paint_grey"))
        print(name, "triangles", sum(len(p.vertices) - 2 for p in ob.data.polygons), "size", [round(x, 2) for x in ob.dimensions])
        bpy.ops.export_scene.fbx(filepath=str(OUT / f"{name}.fbx"), object_types={"MESH"}, add_leaf_bones=False)
