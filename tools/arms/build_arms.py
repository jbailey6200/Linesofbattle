"""
The weapons and extras of the Arms tab, each a low poly copy of one real piece: its outline was read off a
side-on photo with an inch grid laid over it (docs/arms-models.md names the piece and the photo). Modelled here,
nothing copied from anyone's mesh. One mesh each, all sharing one small painted picture, so a weapon is one part on
a man. Muzzle or point at -Y (Roblox -Z), up is +Z, the grip at 0.

    python tools/arms/build_arms.py <out_dir> [pictures|side] [id ...]

Writes <out_dir>/<id>.fbx and the painted picture per finish, fin_*.png; "pictures" also draws <id>.png (and
<id>@<finish>.png) from those same meshes, "side" draws a flat side view at 24 px an inch to lay over the photo.
"""

import math
import sys
from pathlib import Path

import bpy
import bmesh
import numpy as np
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import catalog

OUT = Path(sys.argv[1])
K = 5.6 / 55.25  # studs an inch: the line musket (55.25 in) is 5.6 studs long
PALETTE = {"wood": (88, 53, 35), "dark": (60, 40, 30), "steel": (146, 147, 148), "iron": (88, 87, 86), "brass": (158, 126, 66),
           "leather": (44, 36, 32), "paper": (214, 202, 174), "red": (122, 34, 34), "white": (214, 210, 198), "black": (24, 24, 26),
           "maple": (128, 78, 40), "ivory": (220, 206, 170)}  # new colours go last: a row never moves
KEYS = list(PALETTE)
SIZE, ROW = 256, 16  # the picture is 256 px square, a 16 px row for each colour
# A finish is the same mesh with another picture.
FINISHES = {
    "fin_plain": {},
    "fin_black": {"wood": (40, 34, 32), "dark": (34, 30, 30), "steel": (64, 68, 76), "iron": (46, 50, 58), "brass": (88, 92, 100)},
    "fin_white": {"wood": (222, 216, 202), "dark": (222, 216, 202), "steel": (196, 202, 210), "iron": (150, 156, 166), "brass": (206, 160, 70)},
    "fin_red": {"wood": (132, 22, 28), "dark": (132, 22, 28), "steel": (186, 192, 200), "iron": (92, 96, 104), "brass": (214, 170, 78)},
    "fin_gilt": {"wood": (196, 138, 40), "dark": (196, 138, 40), "steel": (240, 200, 104), "iron": (150, 100, 34), "brass": (252, 232, 170)},
    "fin_veteran": {"wood": (74, 46, 30), "dark": (74, 46, 30), "steel": (176, 128, 62), "iron": (112, 84, 50), "brass": (206, 160, 80)},
    "fin_elite": {"wood": (28, 48, 104), "dark": (28, 48, 104), "steel": (200, 208, 220), "iron": (120, 128, 146), "brass": (232, 188, 88)},
}
for _colours in FINISHES.values():
    if "wood" in _colours:
        _colours["maple"] = _colours["wood"]


def lerp(line, x):
    """A height read off a traced line [(x, value)...]."""
    if x <= line[0][0]:
        return line[0][1]
    for (x0, v0), (x1, v1) in zip(line, line[1:]):
        if x <= x1:
            return v0 + (v1 - v0) * (x - x0) / (x1 - x0) if x1 > x0 else v1
    return line[-1][1]


class Mesh:
    """Built in the photo's own inches: x along the weapon from the butt, d down from the barrel's top, s out to the
    right side (the lock's). place() turns them into studs."""

    def __init__(self, x0, d0):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")
        self.height = self.bm.verts.layers.float.new("height")  # 0 at the top of its piece, 1 at the bottom
        self.x0, self.d0 = x0, d0

    def vert(self, x, s, d, h):
        v = self.bm.verts.new((-s * K, (self.x0 - x) * K, (self.d0 - d) * K))
        v[self.height] = h
        return v

    def skin(self, rings, colour, caps=True):
        faces = [self.bm.faces.new(rings[0]), self.bm.faces.new(rings[-1][::-1])] if caps else []
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(len(r0)):
                j = (i + 1) % len(r0)
                faces.append(self.bm.faces.new((r0[i], r1[i], r1[j], r0[j])))
        for f in faces:
            f.material_index = KEYS.index(colour)
        return faces

    def loft(self, xs, top, bottom, width, colour, butt=None, side=0.0):
        """A rounded bar whose top, bottom and width follow traced lines; butt: the end's own curve [(d, x)...]."""
        rings = []
        for n, x in enumerate(xs):
            t, b, w = lerp(top, x), lerp(bottom, x), lerp(width, x) / 2
            c, ring = (b - t) * 0.27, []
            for s, d in ((w, t + c), (w, b - c), (w * 0.52, b), (-w * 0.52, b), (-w, b - c), (-w, t + c), (-w * 0.5, t), (w * 0.5, t)):
                at = lerp(butt, d) if butt and n == 0 else x
                ring.append(self.vert(at, side + s, d, (d - t) / max(b - t, 0.01)))
            rings.append(ring)
        if butt:  # the wood follows the butt's curve down each side, then goes on with four corners
            (rt, rb, _, _, lb, lt, _, _), t, b = rings[0], lerp(top, xs[0]), lerp(bottom, xs[0])
            w, c = lerp(width, xs[0]) / 2, (b - t) * 0.27
            mids = [t + c + (b - t - 2 * c) * k / 4 for k in (1, 2, 3)]
            right = [rt] + [self.vert(lerp(butt, d), w, d, (d - t) / (b - t)) for d in mids] + [rb]
            left = [lb] + [self.vert(lerp(butt, d), -w, d, (d - t) / (b - t)) for d in mids[::-1]] + [lt]
            for side, i in ((right, 0), (left, 4)):
                self.bm.faces.new([*side, rings[1][i + 1], rings[1][i]]).material_index = KEYS.index(colour)
            for i in (1, 2, 3, 5, 6, 7):
                j = (i + 1) % 8
                self.bm.faces.new((rings[0][i], rings[0][j], rings[1][j], rings[1][i])).material_index = KEYS.index(colour)
            rings = rings[1:]
        self.skin(rings, colour, caps=not butt)
        if butt:
            self.bm.faces.new(rings[-1]).material_index = KEYS.index(colour)

    def sweep(self, stations, colour):
        """A rounded bar through stations that each run from its back to its belly: (x, d, x, d, width)."""
        rings = []
        for x0, d0, x1, d1, wide in stations:
            w = wide / 2
            rings.append([self.vert(x0 + (x1 - x0) * f, s, d0 + (d1 - d0) * f, f)
                          for s, f in ((w, 0.27), (w, 0.73), (w * 0.52, 1), (-w * 0.52, 1), (-w, 0.73), (-w, 0.27), (-w * 0.5, 0), (w * 0.5, 0))])
        self.skin(rings, colour)

    def slab(self, outline, s, thick, colour, bevel=0.0):
        """A flat piece cut to a side outline [(x, d)...], its middle s inches out to the right, edges cut back by bevel."""
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(outline, outline[1:] + outline[:1]))
        ds = [p[1] for p in outline]
        lo, hi = min(ds), max(ds)
        half = thick / 2
        layers = ((-half, bevel), (-half + bevel, 0), (half - bevel, 0), (half, bevel)) if bevel else ((-half, 0), (half, 0))
        rings = []
        for off, inset in layers:
            ring = []
            for i, p in enumerate(outline):
                p, a, b = Vector(p), Vector(outline[i - 1]), Vector(outline[(i + 1) % len(outline)])
                e = (p - a).normalized() + (b - p).normalized()
                inward = Vector((-e.y, e.x)).normalized() * (1 if area > 0 else -1) if e.length > 1e-6 else Vector((0, 0))
                q = p + inward * inset
                ring.append(self.vert(q.x, s + off, q.y, (p.y - lo) / max(hi - lo, 0.01)))
            rings.append(ring)
        self.skin(rings, colour)

    def tube(self, points, colour, sides=6, turn=0.5):
        """A round bar through [(x, s, d, radius)...]."""
        rings = []
        for i, (x, s, d, r) in enumerate(points):
            a, b = Vector(points[max(i - 1, 0)][:3]), Vector(points[min(i + 1, len(points) - 1)][:3])
            along = (b - a).normalized()
            side = Vector((0, 1, 0)) if abs(along.y) < 0.9 else Vector((1, 0, 0))
            up = along.cross(side).normalized()
            side = up.cross(along).normalized()
            ring = []
            for k in range(sides):
                t = 2 * math.pi * (k + turn) / sides
                p = Vector((x, s, d)) + side * (math.cos(t) * r) + up * (math.sin(t) * r)
                ring.append(self.vert(p.x, p.y, p.z, (p.z - d) / (2 * r) + 0.5 if r > 0 else 0.5))
            rings.append(ring)
        self.skin(rings, colour)

    def object(self, name, material):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        self.bm.normal_update()
        for f in self.bm.faces:
            f.smooth = True
        data = bpy.data.meshes.new(name)
        self.bm.to_mesh(data)
        self.bm.free()
        data.set_sharp_from_angle(angle=math.radians(41))
        # The painted light: high on the row where a face looks up or is near the top, low where it looks down.
        uv, height, normals = data.uv_layers[0].data, data.attributes["height"].data, data.corner_normals
        reach = max(v.co.y for v in data.vertices)
        span = max(66 * K, reach - min(v.co.y for v in data.vertices))
        for f in data.polygons:
            row = f.material_index
            for i in f.loop_indices:
                v = data.loops[i].vertex_index
                t = 0.5 * (1 - normals[i].vector.z) / 2 + 0.5 * min(max(height[v].value, 0), 1)
                along = (reach - data.vertices[v].co.y) / span
                uv[i].uv = (min(max(along, 0.005), 0.995), 1 - (row * ROW + 2 + t * (ROW - 4)) / SIZE)
            f.material_index = 0
        data.attributes.remove(data.attributes["height"])
        ob = bpy.data.objects.new(name, data)
        data.materials.append(material)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# Each gun as traced, in inches from the butt and down from the top of the barrel.
GUNS = {
    # India Pattern "Brown Bess" (39 in barrel)
    "wpn_musket_line": dict(
        length=55.25, barrel=(15.2, 0.62, 0.42), wood="wood", trim="brass", metal="steel",
        butt=[(1.9, 0.25), (2.3, 0.1), (6.4, 0.3)],
        top=[(0.25, 1.9), (0.9, 1.6), (2, 1.45), (6, 1.55), (8.3, 1.85), (9, 2.0), (10, 1.7), (12, 0.95), (13.5, 0.35), (14.7, 0.02), (15.4, 0.1), (15.9, 0.55), (49.7, 0.42)],
        bottom=[(0.25, 6.45), (1, 6.25), (5, 5.0), (8, 3.9), (10, 3.15), (11.5, 2.75), (13, 2.4), (15, 2.15), (20, 2.0), (26, 1.95), (28.2, 1.85), (28.9, 1.6), (36, 1.4), (48, 1.1), (49.7, 0.85)],
        xs=(0.25, 0.9, 5, 8.3, 9, 10.2, 12, 13.5, 14.7, 15.9, 20, 28.2, 28.9, 49, 49.7),
        lock=[(12.4, 1.7), (13.2, 1.0), (14.5, 0.4), (15.6, 0.35), (17.6, 0.5), (18.4, 0.85), (19.6, 0.95), (19.95, 1.25), (19.5, 1.6), (16, 1.68), (13.5, 1.8)],
        cock=(15.0, 1.15, 15.55, -0.25, 15.6, -1.6, 16.35, -0.95), frizzen=[(17.75, 0.5), (17.45, -0.25), (17.5, -0.65), (18.6, -1.65)], pan=(16.6, 18.1, 0.35, 0.8),
        guard=[(9.5, 3.42), (12.6, 2.62), (13.1, 2.6), (13.35, 3.2), (14.2, 3.55), (15.2, 3.2), (15.8, 2.3), (18, 2.14)], trigger=(14.15, 2.3, 14.3, 3.2),
        pipes=[(28.3, 30.3, 1.72), (35.9, 37.7, 1.5), (44.5, 47.2, 1.28)], rod=(29, 1.68, 54.9, 1.08)),
    # Pattern 1796 heavy dragoon carbine (26 in barrel)
    "wpn_musket_short": dict(
        length=41, barrel=(14.2, 0.66, 0.44), wood="dark", trim="brass", metal="steel",
        butt=[(1.9, 0.25), (2.3, 0.08), (5.9, 0.25)],
        top=[(0.25, 1.85), (1.2, 1.58), (5, 1.4), (8.3, 1.22), (9, 1.3), (9.6, 1.45), (11, 0.9), (12.5, 0.3), (13.7, 0.0), (14.4, 0.1), (15, 0.6), (37.8, 0.6)],
        bottom=[(0.25, 6.0), (1.2, 5.85), (5, 4.55), (8, 3.5), (10, 2.95), (11.8, 2.5), (13, 2.15), (15.5, 1.95), (18, 1.85), (24, 1.75), (30, 1.75), (36.7, 1.5)],
        xs=(0.25, 1.2, 5, 8.3, 9, 9.6, 11, 12.5, 13.7, 15, 18, 30, 36.7),
        lock=[(12.2, 1.55), (12.8, 0.9), (13.7, 0.5), (15, 0.5), (16.3, 0.8), (17.4, 0.95), (17.9, 1.25), (17.6, 1.6), (14, 1.7)],
        cock=(13.9, 1.05, 14.35, -0.05, 14.65, -1.25, 15.05, -0.25), frizzen=[(16.45, 0.85), (16.2, 0.2), (16.05, -0.1), (17.2, -1.15)], pan=(15.1, 16.6, 0.3, 0.8),
        guard=[(9.6, 3.1), (12.0, 2.42), (12.5, 2.5), (12.8, 3.05), (13.6, 3.35), (14.4, 3.15), (14.8, 2.5), (14.85, 2.08), (15.6, 2.0)], trigger=(13.35, 2.1, 13.45, 2.95),
        pipes=[(30.8, 35.1, 1.72)], rod=(31, 1.75, 40.8, 1.6), nose=(36.7, 37.8, 0.6, 1.5, 0.95),
        loops=[[(21.9, 1.15), (21.95, 2.1), (21.6, 2.45), (21.2, 2.2), (20.75, 1.75)]]),
    # French 1777 corrected An IX, infantry (44.7 in barrel): all iron, three bands
    "wpn_musket_long": dict(
        length=59.6, barrel=(14.9, 0.66, 0.42), wood="wood", trim="steel", metal="steel",
        butt=[(3.2, 0.15), (5, 0.1), (7.0, 0.4), (7.6, 0.8)],
        top=[(0.3, 3.05), (2, 2.7), (5, 2.5), (8.2, 2.25), (8.7, 2.35), (9.3, 2.75), (10, 2.55), (12, 1.55), (14, 0.6), (15, 0.12), (15.6, 0.6), (54.6, 0.5)],
        bottom=[(0.3, 7.6), (1.2, 7.55), (5, 6.2), (8, 5.2), (10, 4.4), (12, 3.4), (13.5, 2.8), (15, 2.6), (18, 2.4), (20, 2.2), (27, 1.95), (29, 1.85), (29.5, 1.65), (38, 1.45), (54.6, 1.35)],
        xs=(0.3, 1.2, 5, 8.2, 8.7, 9.3, 10.4, 12, 14, 15, 15.6, 20, 28.6, 29.5, 54.6),
        lock=[(12.6, 2.0), (13.4, 1.25), (14.5, 0.6), (16, 0.6), (17.5, 1.0), (19.4, 1.02), (19.8, 1.4), (19.3, 1.78), (16, 2.0), (13.5, 2.2)],
        cock=(15.0, 1.4, 15.4, 0.0, 15.9, -1.5, 16.7, -0.35), frizzen=[(18.2, 0.9), (18.1, 0.1), (17.95, -0.6), (19.35, -1.9)], pan=(16.7, 18.1, 0.3, 0.85), pan_colour="brass",
        guard=[(9, 4.85), (12.4, 3.35), (12.95, 3.4), (13.25, 4.0), (14.1, 4.4), (15.0, 4.15), (15.6, 3.45), (15.7, 2.6), (17.5, 2.45)], trigger=(14.35, 2.75, 14.5, 3.8),
        bands=[(28.2, 29.0, "steel"), (43.0, 43.6, "steel")], cap=(54.3, 56.9, "steel"), rod=(55, 1.25, 59.5, 1.22),
        loops=[[(43.3, 1.5), (43.0, 1.9), (43.6, 2.3), (44.1, 1.8), (43.5, 1.55)], [(15.9, 2.55), (15.9, 3.1), (16.35, 4.0)]]),
    # French 1777 corrected An IX, dragoons and light infantry (40.5 in barrel): brass bands
    "wpn_musket_light": dict(
        length=55.8, barrel=(14.2, 0.64, 0.42), wood="wood", trim="brass", metal="steel",
        butt=[(2.1, 0.15), (3.5, 0.15), (5.3, 0.5), (5.95, 1.0)],
        top=[(0.35, 2.05), (2, 1.75), (5, 1.6), (7.8, 1.48), (8.3, 1.6), (8.8, 1.92), (9.3, 1.95), (10, 1.6), (11.5, 0.9), (13, 0.35), (14, 0.03), (14.8, 0.55), (50.3, 0.45)],
        bottom=[(0.35, 5.95), (1.5, 5.95), (5, 5.1), (8, 4.0), (10, 3.1), (11.5, 2.6), (13, 2.3), (15, 2.2), (18, 2.0), (25, 1.65), (30, 1.5), (38, 1.4), (50.3, 1.32)],
        xs=(0.35, 1.5, 5, 7.8, 8.3, 8.8, 9.5, 11.5, 13, 14, 14.8, 18, 25, 38, 50.3),
        lock=[(11.5, 1.6), (12.2, 1.0), (13.3, 0.7), (15, 0.8), (16.5, 0.9), (17, 1.0), (17.7, 1.3), (17.6, 1.75), (14, 1.92), (12.2, 1.95)],
        cock=(13.2, 1.25, 13.75, 0.0, 13.95, -1.4, 14.9, -0.25), frizzen=[(16.2, 1.1), (16.1, 0.2), (16.05, -0.25), (17.6, -1.4)], pan=(14.6, 16.1, 0.4, 0.95), pan_colour="brass",
        guard=[(8.5, 3.85), (11.7, 2.62), (12.2, 2.7), (12.45, 3.4), (13.0, 3.65), (14.0, 3.4), (14.75, 2.7), (14.85, 2.22), (17, 2.1)], trigger=(13.35, 2.3, 13.5, 3.1),
        bands=[(25.5, 26.2, "brass"), (38.0, 38.6, "steel"), (41.2, 41.8, "steel")], cap=(50.1, 53.1, "brass"), rod=(51, 1.2, 54.3, 1.2)),
    # Pattern 1800 Baker rifle (30 in barrel)
    "wpn_rifle": dict(
        length=45.75, barrel=(15.0, 0.68, 0.5), wood="wood", trim="brass", metal="iron",
        butt=[(2.4, 0.2), (3, 0.05), (6.8, 0.35)],
        top=[(0.3, 2.3), (0.9, 2.1), (3, 1.95), (6, 1.8), (9, 1.7), (9.6, 1.85), (10.5, 1.72), (12, 1.05), (14, 0.3), (15, 0.05), (15.8, 0.6), (45.1, 0.65)],
        bottom=[(0.3, 6.85), (1, 6.6), (5, 5.25), (8, 4.2), (10, 3.45), (12, 2.8), (14, 2.35), (16, 2.15), (19, 2.0), (25.6, 1.9), (26.1, 1.6), (34, 1.5), (45.1, 1.35)],
        xs=(0.3, 1, 5, 9, 9.6, 10.5, 12, 14, 15, 15.8, 19, 25.6, 26.1, 45.1),
        lock=[(13, 1.7), (13.7, 1.05), (14.5, 0.62), (16, 0.45), (17.5, 1.0), (19, 1.1), (19.2, 1.5), (18.5, 1.8), (14, 1.95)],
        cock=(14.95, 1.1, 15.25, 0.0, 15.45, -1.3, 16.2, -0.3), frizzen=[(17.25, 0.8), (17.1, 0.2), (17.05, -0.1), (18.2, -1.25)], pan=(16.0, 17.4, 0.3, 0.9),
        guard=[(9.5, 3.72), (10.6, 3.55), (11.0, 4.0), (11.25, 4.6), (11.5, 3.9), (12.1, 3.25), (13.2, 3.1), (14.6, 3.45), (15.35, 3.1), (15.5, 2.3), (17.5, 2.15)], trigger=(14.15, 2.3, 14.2, 3.2),
        pipes=[(28.7, 30.0, 1.68), (38, 41.3, 1.55)], rod=(29, 1.62, 45.6, 1.42), sight=(23.1, 0.45),
        plate=[(0.4, 3.3), (5.2, 2.68), (5.3, 2.92), (5.9, 3.2), (5.9, 3.7), (5.45, 3.95), (5.5, 4.25), (0.45, 4.9)],
        nose=(44.0, 45.3, 0.6, 1.42, 1.38), loops=[[(41.7, 1.5), (41.5, 2.1), (42.0, 1.9), (42.1, 1.45)]], bar=(42.3, 45.5, 0.55)),
    # A Kentucky long rifle by John Spitzer, about 1810 (48.7 in eight-sided barrel)
    "wpn_rifle_long": dict(
        length=63.9, barrel=(15.2, 0.52, 0.5), eight=True, wood="dark", trim="brass", metal="iron",
        butt=[(4.8, 0.05), (5.1, 0.7), (5.7, 1.15), (6.7, 1.4), (9.1, 1.45)],
        top=[(1.0, 4.62), (2, 4.3), (5, 3.3), (8, 2.4), (8.8, 2.25), (9.4, 2.38), (10.2, 2.0), (12, 1.1), (14, 0.35), (15, 0.05), (15.8, 0.55), (62.4, 0.5)],
        bottom=[(1.0, 9.35), (1.5, 9.05), (5, 7.0), (8, 4.85), (10, 3.7), (12, 2.8), (13.5, 2.2), (15, 1.92), (20, 1.8), (26, 1.85), (40, 1.65), (58, 1.5), (59, 1.32), (62.4, 1.25)],
        xs=(1.0, 2.4, 5, 8, 8.8, 9.4, 10.4, 12, 14, 15, 15.8, 26, 58, 59, 62.4),
        lock=[(13.2, 1.5), (13.9, 0.8), (15, 0.5), (16.4, 0.6), (17.2, 0.95), (18.5, 1.15), (18.4, 1.45), (16, 1.6), (13.8, 1.7)],
        cock=(15.0, 1.0, 15.05, 0.0, 15.3, -0.95, 15.8, -0.1), frizzen=[(16.7, 0.85), (16.5, 0.2), (16.4, 0.0), (17.0, -1.05)], pan=(15.6, 16.9, 0.35, 0.85),
        guard=[(10.4, 3.4), (10.9, 3.85), (11.05, 3.3), (12.4, 2.88), (13.0, 3.1), (13.9, 3.2), (15.0, 2.9), (15.7, 2.15), (15.8, 1.86), (17.8, 1.86)], trigger=(14.45, 1.95, 14.6, 2.6),
        pipes=[(27.5, 29.5, 1.82), (36.6, 38.2, 1.7), (46.6, 48.1, 1.6), (56.6, 58.2, 1.52)], rod=(28, 1.72, 58.8, 1.5), sight=(25.4, 0.15), nose=(62.4, 63.8, 0.5, 1.28, 1.2),
        plate=[(1.7, 5.75), (4.7, 4.25), (6.6, 3.95), (8.1, 3.5), (7.6, 4.4), (6.3, 5.0), (5.6, 5.95), (4, 6.95), (1.75, 8.3)]),
}


GUNS |= catalog.GUNS
for _gun in (*catalog.GUNS.values(), *catalog.PISTOLS.values()):
    _gun.setdefault("neck", 0.76)


def flint_cock(m, g, s, z):
    """z: its size against a musket's."""
    # The cock: a goose neck up from its screw, the comb behind, and two jaws that hold the flint.
    bx, bd, nx, nd, tx, td, jx, jd = g["cock"]  # its screw, the neck, top of the jaw screw, tip of the lower jaw
    c = s + 0.27 * z if s > 0 else 0
    m.tube([(bx, c - 0.35 if s > 0 else 0, bd, 0.18 * z), (bx, c + 0.24 * z, bd, 0.16 * z)], "steel", 6)
    lean = Vector((jx - nx, jd - nd)).normalized()
    up = Vector((lean.y, -lean.x))
    if up.y > 0:
        up = -up
    seat = Vector((jx, jd)) - lean * z  # the back of the lower jaw
    mid = bd + (seat.y - bd) * g.get("neck", 0.5)  # how high the neck turns forward
    m.slab([(bx - 0.52 * z, bd + 0.05 * z), (bx - 0.6 * z, bd - 0.45 * z), (min(bx, seat.x) - 0.36 * z, mid - 0.1 * z), (seat.x - 0.2 * z, seat.y - 0.1 * z), (seat.x + 0.22 * z, seat.y - 0.08 * z),
            (seat.x + 0.2 * z, seat.y + 0.2 * z), (min(bx, seat.x) + 0.1 * z, mid + 0.05 * z), (bx + 0.22 * z, bd - 0.42 * z), (bx + 0.5 * z, bd - 0.1 * z), (bx + 0.42 * z, bd + 0.35 * z), (bx, bd + 0.52 * z), (bx - 0.4 * z, bd + 0.38 * z)],
           c, 0.34 * z, "iron", 0.08 * z)
    comb = Vector((tx - 0.22 * z, td + 0.18 * z))
    m.tube([(seat.x - 0.02 * z, c, seat.y, 0.16 * z), ((seat.x + comb.x) / 2 - 0.08, c, (seat.y + comb.y) / 2, 0.13 * z), (comb.x, c, comb.y, 0.11 * z)], "iron", 5)
    for lift, long, thick in ((-0.02, 1.0, 0.2), (0.42, 0.9, 0.18)):
        q = seat + up * lift * z
        m.slab([tuple(q), tuple(q + lean * long * z), tuple(q + lean * (long - 0.06) * z + up * thick * 0.7 * z), tuple(q + lean * 0.1 * z + up * thick * z)], c, 0.6 * z, "iron", 0.04)
    q = seat + up * 0.08 * z  # sunk a little into both jaws
    m.slab([tuple(q + lean * 0.35 * z), tuple(q + lean * 1.3 * z + up * 0.15 * z), tuple(q + lean * 1.25 * z + up * 0.27 * z), tuple(q + lean * 0.35 * z + up * 0.4 * z)], c, 0.46 * z, "black")
    q = seat + lean * 0.45 * z + up * 0.05 * z  # the screw, from the lower jaw up
    top = Vector((tx + 0.05 * z, td))
    m.tube([(q.x, c, q.y, 0.09 * z), (top.x, c, top.y + 0.3 * z, 0.09 * z), (top.x, c, top.y + 0.28 * z, 0.19 * z), (top.x, c, top.y, 0.17 * z)], "iron", 6)


def miquelet(m, g, s):
    """The square cock of a Spanish or North African lock: two flat jaws, a screw with a bar or a ring on top."""
    bx, bd, x0, x1, low, high, tx, td = g["jaws"]
    colour, c = g.get("jaws_colour", "iron"), s + 0.25
    m.tube([(bx, c - 0.4, bd, 0.24), (bx, c + 0.12, bd, 0.22)], "steel", 6)
    m.slab([(bx - 0.22, bd), (x0 - 0.02, low + 0.1), (x0 + 0.45, low + 0.1), (bx + 0.25, bd)], c, 0.3, colour, 0.05)
    m.slab([(x0, low - 0.18), (x1, low + 0.02), (x1 - 0.1, low + 0.2), (x0 + 0.1, low + 0.12)], c, 0.62, colour, 0.04)
    m.slab([(x0 + 0.05, high - 0.05), (tx, high - 0.22), (x1, high + 0.16), (x1, high + 0.28), (x0 + 0.05, high + 0.12)], c, 0.6, colour, 0.04)
    m.slab([(x0 + 0.7, high + 0.1), (x1 - 0.05, high + 0.22), (x1 - 0.02, low - 0.02), (x0 + 0.7, low - 0.1)], c, 0.4, "black")
    m.tube([(tx, c, low, 0.1), (tx, c, td, 0.12)], "iron", 5)
    if "ring" in g:
        r = g["ring"]
        m.tube([(tx + math.sin(t) * r, c, td - r + math.cos(t) * r, 0.08) for t in (2 * math.pi * k / 8 for k in range(9))], "iron", 4)
    else:
        m.tube([(tx - 0.85, c, td, 0.09), (tx - 0.3, c, td - 0.12, 0.1), (tx, c, td + 0.1, 0.16), (tx + 0.45, c, td - 0.02, 0.1), (tx + 0.8, c, td + 0.4, 0.08)], colour, 5)


def gun(name):
    g = GUNS[name]
    m = Mesh(12.3, 1.65)
    stock(m, g)
    fittings(m, g)
    return m


def pistol(name):
    """The hand goes round the grip's third station."""
    g = catalog.PISTOLS[name]
    x0, d0, x1, d1, _ = g["grip"][2]
    m = Mesh((x0 + x1) / 2, (d0 + d1) / 2)
    m.sweep(g["grip"], g["wood"])
    if "cap" in g:
        x0, d0, x1, d1, wide = g["cap"][0]  # its rim laps over the wood
        m.sweep([(x0 + 0.03, d0 - 0.14, x1 + 0.03, d1 - 0.14, wide)] + g["cap"], g.get("cap_colour", g["trim"]))
    if "saw" in g:
        m.slab(g["saw"], 0, 1.0, g["wood"], 0.2)
    if "box" in g:  # a lock inside the frame, the cock on top
        p0, p1, t, b, w = g["box"]
        m.loft((p0, p1), [(0, t)], [(0, b)], [(0, w)], g["metal"])
        m.slab(g["tang"], 0, 0.5, "iron")
    if "spike" in g:  # the spring bayonet, open
        m.slab([(10.1, 0.75), (11.5, 0.85), (11.5, 1.12), (10.8, 1.15), (10.4, 0.95)], 0, 0.4, "iron")
        m.slab([(10.75, 1.1), (12.6, 1.1), (12.65, 1.45), (10.85, 1.45)], 0, 0.45, "iron", 0.05)
        m.tube([(10.95, 0, 1.6, 0.13), (11.3, 0, 1.52, 0.08), (12.2, 0, 1.5, 0.08)], "iron", 5)
        m.tube([(12.35, 0, 1.35, 0.17), (12.8, 0, 1.64, 0.17), (14.5, 0, 1.66, 0.14), (15.8, 0, 1.68, 0.09), (16.8, 0, 1.75, 0.01)], "steel", 3, 0.25)
    fittings(m, g)
    return m


def stock(m, g):
    trim = g["trim"]
    fore = g["xs"][-1]
    # The stock, thickest at the lock, and the plate on its butt.
    lock_x = g["lock"][0][0]
    width = stock_width(g)
    m.loft(g["xs"], g["top"], g["bottom"], width, g["wood"], g["butt"])
    x = g["xs"][0]
    grown = [(d, at - 0.16) for d, at in g["butt"]]
    t, b = lerp(g["top"], x), lerp(g["bottom"], x)
    rings = []
    for curve, grow in ((grown, 0.0), ([(d, at + 0.05) for d, at in g["butt"]], 0.05), ([(d, at + 0.05) for d, at in g["butt"]], -0.06)):  # the last ring turns its rim into the wood
        c, w, ring = (b - t) * 0.27, 0.975 + grow, []
        q0, q1, q2 = (t + c + (b - t - 2 * c) * n / 4 for n in (1, 2, 3))
        for s, d in ((w, t + c), (w, q0), (w, q1), (w, q2), (w, b - c), (w * 0.52, b + grow), (-w * 0.52, b + grow), (-w, b - c), (-w, q2), (-w, q1),
                     (-w, q0), (-w, t + c), (-w * 0.5, t - grow), (w * 0.5, t - grow)):
            ring.append(m.vert(lerp(curve, d), s, d, (d - t) / (b - t)))
        rings.append(ring)
    m.skin(rings, trim, caps=False)
    for i, j in ((13, 12), (0, 11), (1, 10), (2, 9), (3, 8), (4, 7)):
        k = 0 if i == 13 else i + 1
        m.bm.faces.new((rings[0][i], rings[0][j], rings[0][j - 1], rings[0][k])).material_index = KEYS.index(trim)


def stock_width(g):
    lock_x, fore = g["lock"][0][0], g["xs"][-1]
    if fore < lock_x + 9:  # the double rifle's stock stops at its breech
        return [(0, 1.95), (6, 1.8), (9.8, 1.5), (lock_x, 1.75), (lock_x + 1.5, 2.0), (fore, 1.95)]
    return [(0, 1.95), (6, 1.8), (9.8, 1.5), (lock_x, 1.75), (lock_x + 1.5, 2.0), (lock_x + 6.5, 1.95), (lock_x + 8.5, 1.65), (fore, 1.3)]


def fittings(m, g):
    """Barrel, lock, guard and everything else on the stock."""
    trim, metal = g["trim"], g["metal"]
    rear, r0, r1 = g["barrel"]
    end = g["length"]
    lock_x = g["lock"][0][0] if "lock" in g else 0
    width = stock_width(g) if "xs" in g else [(0, 1.3)]
    sides = 8 if g.get("eight") else 10
    line = g.get("profile") or [(rear, 0, r0), (rear + (end - rear) * 0.3, 0, r0 * 0.4 + r1 * 0.6), (end, 0, r1)]
    m.tube([(x, 0, t + r, r) for x, t, r in line], metal, sides)
    mouth = line[-1][1] + line[-1][2]
    m.tube([(end - 0.02, 0, mouth, r1 * 0.68), (end + 0.02, 0, mouth, r1 * 0.68)], "black", 8)
    if "under" in g:  # a second barrel below, wood and brass between the two
        low = g["under"]
        m.tube([(rear, 0, low, r0), (end, 0, low, r1)], metal, sides)
        m.tube([(end - 0.02, 0, low, r1 * 0.68), (end + 0.02, 0, low, r1 * 0.68)], "black", 8)
        for p0, p1, wide, colour in ((rear, 18.4, 1.25, "iron"), (18.4, 24.5, 1.0, "brass"), (24.5, 52.6, 1.0, "wood"), (52.6, end - 0.15, 1.12, "brass")):
            m.loft((p0, p1), [(0, 0.42)], [(0, 1.25)], [(0, wide)], colour)
    if "rod" in g:
        a, da, z, dz = g["rod"]
        q = g.get("rod_size", 1)
        m.tube([(a, 0, da, 0.13 * q), (z - 0.5, 0, dz, 0.13 * q), (z - 0.35, 0, dz, 0.2 if q == 1 else 0.13 * q), (z, 0, dz, 0.22 if q == 1 else 0.13 * q)], g.get("rod_colour", "steel"), 6)
    for p0, p1, d in g.get("pipes", ()):
        m.tube([(p0, 0, d, 0.25), (p1, 0, d - 0.02, 0.25)], trim, 6)
    under = lambda x: lerp(g["bottom"], x)

    def band(p0, p1, colour, grow=0.09):
        r = r0 + (r1 - r0) * (p0 - rear) / (end - rear)
        m.loft((p0, p1), [(p0, -grow), (p1, -grow)], [(p0, under(p0) + grow), (p1, under(p1) + grow)],
               [(p0, max(lerp(width, p0), 2 * r) + 0.16), (p1, max(lerp(width, p1), 2 * r) + 0.12)], colour)

    for p0, p1, colour in g.get("bands", ()):
        band(p0, p1, colour)
    strap = g.get("strap") or ("xs" in g and g.get("cap"))
    if strap:  # two straps joined by a plate below the barrel
        p0, p1, colour = strap
        band(p0, p0 + 0.75, colour)
        band(p1 - 0.75, p1, colour, 0.06)
        m.loft((p0 + 0.7, p1 - 0.7), [(0, 0.3)], [(p0, under(p0) + 0.08), (p1, under(p1) - 0.02)], [(0, 1.36)], colour)
    if "nose" in g:
        p0, p1, t, b0, b1 = g["nose"]
        m.loft((p0, p1), [(0, t)], [(p0, b0 + 0.02), (p1, b1)], [(0, 1.34 if "xs" in g else 1.2)], trim)
    if "rib" in g:
        p0, p1, t, b = g["rib"]
        m.loft((p0, p1), [(0, t)], [(0, b)], [(0, 0.45)], metal)
    # The lock, on the right side; the plate that holds its screws on the left.
    s, z = g.get("half", 1.02), g.get("small", 1)

    def seat(x):
        """How far down a part on the lock must reach to be let into the plate: a little below its top edge."""
        plate = g.get("lock")
        if plate is None:
            return -9
        tops = [a[1] + (b[1] - a[1]) * (x - a[0]) / (b[0] - a[0]) for a, b in zip(plate, plate[1:] + plate[:1]) if min(a[0], b[0]) <= x <= max(a[0], b[0]) and a[0] != b[0]]
        return min(tops) + 0.12 if tops else -9

    if "lock" in g:
        m.slab(g["lock"], s, 0.22, g.get("lock_colour", "iron"), 0.07)
    if "xs" in g and "under" not in g:
        m.slab([(px, pd) for px, pd in ((lock_x + 1.4, 1.5), (lock_x + 2.4, 1.05), (lock_x + 5.6, 1.1), (lock_x + 5.2, 1.5))], -s, 0.12, trim, 0.03)
    if "pan" in g:
        p0, p1, d0, d1 = g["pan"]
        d1 = max(d1, seat((p0 + p1) / 2))
        m.slab([(p0, d0), (p1, d0), (p1 - 0.35, d1), (p0 + 0.35, d1)], s + 0.2 * z, 0.42 * z, g.get("pan_colour", "iron"), 0.05)
    if "jaws" in g:
        miquelet(m, g, s)
    else:
        flint_cock(m, g, s, z)
    for turned in (False, True) if "under" in g else (False,):  # the lower barrel has its own frizzen
        f = list(g["frizzen"])
        f[0] = (f[0][0], max(f[0][1], seat(f[0][0] + 0.17 * z)))  # its foot stands on the lock
        f = [(x, 2 * 0.835 - d) if turned else (x, d) for x, d in f]
        q = -1 if turned else 1
        m.slab([f[0], f[1], f[2], f[3], (f[3][0] - 0.02, f[3][1] + 0.3 * z * q), (f[2][0] + 0.3 * z, f[2][1] + 0.12 * z * q), (f[1][0] + 0.32 * z, f[1][1] + 0.1 * z * q), (f[0][0] + 0.35 * z, f[0][1])],
               s + 0.2 * z if s > 0 else 0, 0.5 * z, "iron", 0.05)
    if "pan" in g and "jaws" not in g:
        f = g["frizzen"]
        bend = (f[0][0] + 0.9 * z, s + 0.1, f[0][1] + 0.3, 0.08 * z)  # its spring, two leaves
        m.tube([(f[0][0] + 0.1, s + 0.12, f[0][1] + 0.12, 0.1 * z), bend], "steel", 4)
        m.tube([(bend[0] + 0.06, *bend[1:]), (p0 + 0.2, s + 0.1, d1 + 0.2, 0.07 * z)], "steel", 4)
    # Guard, trigger, and what else the piece carries.
    if "guard" in g:
        last = len(g["guard"]) - 1
        ends = list(g["guard"])
        if "xs" in g:
            ends[last] = (ends[last][0], min(ends[last][1], under(ends[last][0]) - 0.02))
        m.tube([(px, 0, pd - (0.1 if i in (0, 1, last) and "eight" not in g else 0), 0.15 if "xs" in g else 0.13) for i, (px, pd) in enumerate(ends)], trim, 5)
    tx0, td0, tx1, td1 = g["trigger"]
    td0 = min(td0, under(tx0)) - 0.3 if "xs" in g else td0 - 0.3  # its root is inside the stock
    m.tube([(tx0, 0, td0, 0.13), (tx1 - 0.08, 0, (td0 + 0.3 + td1) / 2, 0.11), (tx1, 0, td1, 0.08)], "iron", 5)
    for loop in g.get("loops", ()):
        if "xs" in g and len(loop) == 3:  # a sling loop the photo shows edge on: two legs and a bar
            top, mid, low = loop
            for side in (0.5, -0.5):
                m.tube([(top[0], side * 0.1, top[1] - 0.15, 0.1), (mid[0], side, mid[1], 0.1), (low[0], side, low[1] + 0.05, 0.1)], "steel", 4)
            m.tube([(low[0], 0.58, low[1], 0.1), (low[0], -0.58, low[1], 0.1)], "steel", 4)
            continue
        m.tube([(px, 0 if pd > 1.4 else 0.5, pd, 0.1) for px, pd in loop], "steel", 4)
    if "sight" in g:
        px, high = g["sight"]
        m.slab([(px - 0.2, 0.25), (px, -high), (px + 0.2, -high), (px + 0.3, 0.25)], 0, 0.5, "iron")
    if "bar" in g:
        p0, p1, d = g["bar"]
        m.slab([(p0, d - 0.16), (p1, d - 0.22), (p1, d + 0.2), (p0, d + 0.16)], 0.62, 0.34, "iron", 0.05)
    if "plate" in g:
        for side in (1, -1) if g.get("plate_colour") else (1,):
            m.slab(g["plate"], side * g.get("plate_at", 0.96), 0.1, g.get("plate_colour", "brass"), 0.03)
    for outline in g.get("inlays", ()):  # thin brass on both sides, following the stock's width
        for side in (1, -1):
            m.slab(outline, side * lerp(width, sum(p[0] for p in outline) / len(outline)) / 2, 0.12, "brass")
    bead = g.get("bead", end - 1.6)
    if "profile" not in g:
        m.slab([(bead - 0.3, 0.2), (bead - 0.15, -0.12), (bead + 0.1, -0.12), (bead + 0.2, 0.2)], 0, 0.14, metal)


def socket_bayonet():
    """The Brown Bess bayonet: 17 in three-edged blade."""
    m = Mesh(-1.9, 0)
    m.tube([(-3.95, 0, 0, 0.56), (-3.7, 0, 0, 0.56), (-3.65, 0, 0, 0.5), (-0.1, 0, 0, 0.55)], "steel", 10)
    m.tube([(-0.12, 0, 0, 0.42), (-0.08, 0, 0, 0.42)], "black", 8)
    m.tube([(-0.55, 0, -0.35, 0.36), (-0.6, 0, -0.9, 0.3), (-0.4, 0, -1.55, 0.24), (0.1, 0, -1.9, 0.25), (0.7, 0, -1.92, 0.3)], "steel", 6)
    m.tube([(0.5, 0, -1.95, 0.36), (1.2, 0, -1.95, 0.38), (12, 0, -1.93, 0.26), (16, 0, -1.93, 0.15), (17.3, 0, -1.93, 0.01)], "steel", 3, 0.25)
    return m


# Swords are drawn bolder than life (Jeremy, Dec 25: "too needly"): beside a fist one stud wide a true blade is a wire.
# The traced line keeps its length and curve; the blade grows about its own middle, the hilt out from the guard.
WIDE, THICK, HILT = 2.0, 3.6, 1.6


def blade(m, back, edge, thick, colour="steel", bold=False):
    """A blade between its traced back and edge: thick at the back, thin at the edge, with the hollow between."""
    rings = []
    grow, fat = (WIDE, THICK) if bold else (1, 1)
    thick *= fat
    first = len(m.bm.verts)
    for i, ((x, t), (x2, b)) in enumerate(zip(back, edge)):
        mid, h = (t + b) / 2, (b - t) * grow
        t, b = mid - h / 2, mid + h / 2
        w = thick * (min(1, (len(back) - 1 - i) / 3 + 0.25) if bold else 1)  # a heavy one thins toward the point
        rings.append([m.vert(x, w / 2, t, 0), m.vert(x + (x2 - x) * 0.4, w * (0.42 if bold else 0.28), t + h * 0.4, 0.62), m.vert(x2, 0.02 * fat, b, 0.1),
                      m.vert(x2, -0.02 * fat, b, 0.1), m.vert(x + (x2 - x) * 0.4, -w * (0.42 if bold else 0.28), t + h * 0.4, 0.62), m.vert(x, -w / 2, t, 0)])
    m.skin(rings, colour)
    m.bm.verts.index_update()
    m.blade = (first, len(m.bm.verts))


def hilt(m, guard, mid):
    """Grows all but the blade by HILT, out from the guard (x, d)."""
    at = Vector((0, (m.x0 - guard) * K, (m.d0 - mid) * K))
    m.bm.verts.index_update()
    for v in m.bm.verts:
        if not m.blade[0] <= v.index < m.blade[1]:
            v.co = at + (v.co - at) * HILT
    return m


def sword_bayonet():
    """The Baker rifle's sword bayonet, pattern 1800: brass hilt."""
    m = Mesh(-3.3, 0)
    blade(m, [(-0.3, -0.62), (8, -0.74), (16, -0.85), (19.5, -0.86), (20.6, -0.72), (21.3, -0.5)],
          [(-0.3, 0.6), (8, 0.42), (16, 0.2), (19.5, 0.02), (20.6, -0.18), (21.3, -0.46)], 0.3)
    m.loft((-5.95, -5.6, -5.0, -4.4, -2.6, -1.4), [(-5.95, -0.3), (-5.6, -0.45), (-1.4, -0.42)],
           [(-5.95, 0.45), (-5.6, 0.75), (-5.0, 0.62), (-4.4, 0.22), (-2.6, 0.55), (-1.4, 0.38)], [(-6, 0.7), (-3, 0.85), (-1.4, 0.8)], "brass")
    m.slab([(-1.45, -0.6), (-1.0, -0.75), (-0.4, -0.72), (0.0, -0.4), (0.12, 0.05), (0.0, 0.45), (-0.45, 0.82), (-1.1, 0.88), (-1.45, 0.6)], 0, 0.62, "brass", 0.1)
    m.tube([(-1.2, 0, -0.5, 0.16), (-1.32, 0, -1.2, 0.12), (-1.36, 0, -1.75, 0.13)], "brass", 5)
    m.tube([(-1.2, 0, 0.7, 0.18), (-1.3, 0, 1.6, 0.17), (-1.9, 0, 2.2, 0.17), (-3.0, 0, 2.45, 0.17), (-4.2, 0, 2.2, 0.17), (-5.0, 0, 1.6, 0.16), (-5.4, 0, 0.6, 0.15)], "brass", 5)
    return m


def light_sabre():
    """The British light cavalry sabre of 1796: 33 in blade, widest near the point."""
    m = Mesh(-3, 0.5)
    blade(m, [(0.6, 0.2), (5, 0.75), (10, 1.05), (15, 0.98), (20, 0.62), (25, 0.02), (28, -0.62), (31, -1.55), (32, -1.88), (32.7, -2.1), (33, -2.22)],
          [(0.6, 1.48), (5, 1.98), (10, 2.33), (15, 2.4), (20, 2.14), (25, 1.55), (28, 0.95), (31, -0.1), (32, -0.75), (32.7, -1.5), (33, -2.16)], 0.3, bold=True)
    m.loft((-5.3, -4.9, -4.2, -3, -1.6, -0.4), [(-5.3, 0.25), (-4.9, -0.1), (-4.2, -0.3), (-3, -0.2), (-0.4, 0.05)],
           [(-5.3, 1.1), (-4.9, 1.3), (-4.2, 1.05), (-3, 1.12), (-1.6, 1.25), (-0.4, 1.25)], [(-5.3, 0.8), (-3, 1.05), (-0.4, 0.95)], "leather")
    m.tube([(-0.4, 0, 0.0, 0.17), (-3, 0, -0.24, 0.17), (-4.3, 0, -0.32, 0.18), (-5.05, 0, -0.05, 0.2), (-5.35, 0, 0.6, 0.2), (-5.15, 0, 1.25, 0.18)], "steel", 5)
    m.slab([(-0.75, 0.05), (0.85, 0.1), (0.85, 1.58), (-0.1, 1.5), (-0.75, 1.15)], 0, 1.15, "steel", 0.12)
    m.tube([(-0.35, 0, 0.3, 0.24), (-0.1, 0, -0.7, 0.2), (0.35, 0, -1.25, 0.17), (0.75, 0, -1.4, 0.17)], "steel", 6)
    m.tube([(0.85, 0.2, -1.35, 0.28), (0.85, -0.2, -1.35, 0.28)], "steel", 8)
    m.tube([(-0.35, 0, 0.8, 0.22), (-0.75, 0, 2.0, 0.2), (-1.2, 0, 2.95, 0.2), (-2.6, 0, 3.0, 0.18), (-4.0, 0, 3.25, 0.18), (-5.0, 0, 3.05, 0.18), (-5.42, 0, 2.3, 0.18), (-5.2, 0, 1.55, 0.18), (-5.1, 0, 1.0, 0.17)], "steel", 5)
    return hilt(m, 0.1, 0.75)


def heavy_sword():
    """The British heavy cavalry sword of 1796: 35 in straight blade with its hatchet point, and the pierced disc guard."""
    m = Mesh(-3, 0.6)
    blade(m, [(-0.75, 0.02), (10, 0.02), (20, -0.06), (30, -0.24), (33.8, -0.3), (34.8, -0.3), (35.5, -0.3), (36, -0.3)],
          [(-0.75, 1.36), (10, 1.22), (20, 1.08), (30, 0.9), (33.8, 0.8), (34.8, 0.58), (35.5, 0.2), (36, -0.24)], 0.34, bold=True)
    m.loft((-5.4, -5.0, -4.2, -3, -1.6, -0.5), [(-5.4, 0.7), (-5.0, 0.15), (-4.2, 0.05), (-0.5, 0.1)],
           [(-5.4, 1.5), (-5.0, 1.55), (-4.2, 1.15), (-3, 1.1), (-1.6, 1.25), (-0.5, 1.25)], [(-5.4, 0.8), (-3, 1.05), (-0.5, 0.95)], "leather")
    m.tube([(-0.5, 0, 0.05, 0.16), (-4.2, 0, 0.02, 0.17), (-5.0, 0, 0.18, 0.19), (-5.4, 0, 0.75, 0.2), (-5.3, 0, 1.5, 0.18)], "steel", 5)
    m.slab([(-0.6, 0.55), (1.2, 0.6), (1.2, 0.95), (-0.6, 1.0)], 0, 0.62, "steel", 0.06)
    # The disc, seen edge on in the photo: 4.6 in high, 3.6 in wide.
    rings = []
    for x, grow in ((-0.62, 0.0), (-0.42, 0.0), (-0.42, -0.35), (-0.5, -0.45)):
        rings.append([m.vert(x, math.cos(t) * (1.8 + grow), 0.75 + math.sin(t) * (2.45 + grow), 0.5 + math.sin(t) * 0.5) for t in (2 * math.pi * k / 16 for k in range(16))])
    m.skin(rings, "steel")
    for k in range(8):
        t = 2 * math.pi * (k + 0.5) / 8
        s, d = math.cos(t) * 1.2, 0.75 + math.sin(t) * 1.65
        for x in (-0.5, -0.62):
            m.tube([(x - 0.035, s, d, 0.24), (x + 0.035, s, d, 0.24)], "black", 6)
    m.tube([(-0.45, 0, 3.05, 0.17), (-0.6, 0, 3.35, 0.16), (-2.6, 0, 3.55, 0.15), (-4.1, 0, 3.5, 0.15), (-4.8, 0, 3.05, 0.15), (-5.15, 0, 2.2, 0.15), (-5.3, 0, 1.45, 0.16)], "steel", 5)
    return hilt(m, -0.5, 0.68)


def plug_bayonet():
    """A plug bayonet, 18 in: its ivory grip goes into the barrel, up to the swell."""
    m = Mesh(5.0, 0.5)
    m.tube([(0.05, 0, 0.55, 0.08), (0.2, 0, 0.55, 0.12), (0.24, 0, 0.55, 0.27), (0.86, 0, 0.55, 0.28)], "steel", 10)
    m.tube([(0.7, 0, 0.55, 0.27), (2.5, 0, 0.55, 0.27), (3.5, 0, 0.5, 0.33), (4.1, 0, 0.48, 0.48), (4.6, 0, 0.48, 0.6), (4.95, 0, 0.5, 0.56), (5.12, 0, 0.5, 0.45)], "ivory", 12)
    m.tube([(4.98, 0, 0.5, 0.46), (5.3, 0, 0.5, 0.26), (5.65, 0, 0.5, 0.24), (5.9, 0, 0.45, 0.3), (6.2, 0, 0.45, 0.26)], "steel", 10)
    m.tube([(5.68, 0, -0.55, 0.12), (5.82, 0, -0.66, 0.21), (6.0, 0, -0.45, 0.15), (5.92, 0, 0.1, 0.17), (5.88, 0, 0.8, 0.18), (5.9, 0, 1.25, 0.14), (6.05, 0, 1.52, 0.2), (6.22, 0, 1.55, 0.13)], "steel", 7)
    m.loft((6.16, 6.5), [(0, -0.18)], [(0, 1.16)], [(0, 0.75)], "steel")
    blade(m, [(6.48, 0), (10, 0), (14, 0), (16, 0.02), (17.2, 0.17), (18, 0.4)], [(6.48, 1.06), (10, 0.92), (14.2, 0.76), (16, 0.56), (17.2, 0.48), (18, 0.42)], 0.26)
    return m


def pioneer_bayonet():
    """The pioneer musket's socket bayonet with a 23 in sword blade."""
    m = Mesh(-1.9, 0)
    m.tube([(-4.5, 0, 0, 0.66), (-4.35, 0, 0, 0.7), (-3.75, 0, 0, 0.7), (-3.7, 0, 0, 0.58), (-0.1, 0, 0, 0.6)], "steel", 10)
    m.tube([(-0.12, 0, 0, 0.44), (-0.08, 0, 0, 0.44)], "black", 8)
    m.tube([(-0.55, 0, 0.35, 0.36), (-0.6, 0, 0.9, 0.3), (-0.4, 0, 1.35, 0.27), (0.0, 0, 1.6, 0.27), (0.7, 0, 1.62, 0.25)], "steel", 6)
    blade(m, [(0.62, 1.0), (8, 0.97), (16, 0.95), (21, 0.98), (22.6, 1.05), (23.5, 1.14)], [(0.55, 2.15), (8, 1.85), (16, 1.58), (21, 1.36), (22.6, 1.24), (23.5, 1.16)], 0.3)
    return m


def french_sabre():
    """The French light cavalry sabre of year XI: three brass branches, 34.6 in blade."""
    m = Mesh(3, 0.7)
    blade(m, [(6, 0.05), (10, 0.4), (15, 0.55), (20, 0.35), (25, 0.12), (30, -0.55), (35, -1.65), (38, -2.45), (40, -3.05), (41.2, -3.45), (41.9, -3.65)],
          [(6, 1.65), (10, 1.9), (15, 1.95), (20, 1.75), (25, 1.4), (30, 0.85), (35, -0.2), (38, -1.12), (40, -1.95), (41.2, -2.75), (41.95, -3.58)], 0.32, bold=True)
    m.loft((0.95, 1.8, 3, 4.2, 5.45), [(0.95, 0.35), (2.5, 0.08), (5.45, 0.05)], [(0.95, 1.65), (2.5, 1.42), (4, 1.36), (5.45, 1.32)], [(0.95, 0.95), (3, 1.08), (5.45, 1.0)], "leather")
    m.loft((0.05, 0.25, 0.6, 1.05), [(0.05, 0.75), (0.25, 0.42), (0.6, 0.3), (1.05, 0.2)], [(0.05, 1.65), (0.25, 1.85), (0.6, 1.85), (1.05, 1.5)], [(0.05, 0.85), (0.3, 1.1), (1.05, 1.08)], "brass")
    m.tube([(0.9, 0, 0.26, 0.16), (2.5, 0, 0.04, 0.16), (5.5, 0, 0.0, 0.17)], "brass", 5)
    m.loft((5.4, 6.05), [(0, -0.12)], [(0, 1.55)], [(0, 1.15)], "brass")
    m.slab([(4.35, 0.55), (4.9, 0.4), (6.7, 0.5), (6.85, 0.72), (6.7, 0.95), (4.9, 0.98)], 0, 1.35, "brass", 0.12)
    m.tube([(5.75, 0, 0.0, 0.2), (6.0, 0, -0.6, 0.17), (6.4, 0, -1.2, 0.16), (6.85, 0, -1.48, 0.18), (7.25, 0, -1.4, 0.26), (7.42, 0, -1.36, 0.14)], "brass", 6)
    branches(m, [[(0.55, 0, 1.75), (0.58, 0, 2.6), (1.0, 0, 3.35), (1.9, 0, 3.82), (3.3, 0, 3.5), (4.7, 0, 2.7), (5.45, 0, 1.9), (5.7, 0, 1.3)],
                 [(1.15, 0.1, 3.4), (2.1, 0.75, 2.3), (3.4, 1.1, 0.75), (4.6, 1.0, -0.4), (5.3, 0.6, -0.45), (5.75, 0.3, 0.0)],
                 [(1.7, 0.1, 3.7), (2.8, 0.8, 2.85), (3.7, 1.15, 1.7), (4.8, 1.0, 1.05), (5.7, 0.5, 0.95)]])
    return hilt(m, 5.75, 0.75)


def branches(m, lines):
    for i, line in enumerate(lines):
        m.tube([(x, s, d, 0.18 if i == 0 else 0.15) for x, s, d in line], "brass", 6)


def cuirassier_sword():
    """The French heavy cavalry sword of year XIII, straight, with its brass shell and four branches."""
    m = Mesh(3.2, 0.5)
    blade(m, [(5.9, 0.02), (20, 0.02), (35, 0.0), (42, 0.0), (44, 0.04), (45, 0.1)], [(5.9, 1.12), (20, 1.0), (35, 0.8), (42, 0.66), (44, 0.42), (45, 0.14)], 0.36, bold=True)
    m.loft((1.2, 2.2, 3.4, 4.6, 5.5), [(1.2, 0.0), (5.5, 0.0)], [(1.2, 1.1), (3.4, 1.06), (5.5, 1.0)], [(1.2, 0.95), (3.4, 1.1), (5.5, 1.0)], "leather")
    m.loft((0.0, 0.2, 0.7, 1.4), [(0, 0.2), (0.2, 0.02), (1.4, -0.08)], [(0, 0.85), (0.3, 1.18), (1.4, 1.14)], [(0, 0.8), (0.2, 1.05), (1.4, 1.05)], "brass")
    m.tube([(1.3, 0, 0.02, 0.13), (5.5, 0, 0.0, 0.13)], "brass", 5)
    m.loft((5.4, 6.0), [(0, -0.1)], [(0, 1.15)], [(0, 1.1)], "brass")
    # The shell: a plate across the blade, turned up over the back
    rings = []
    for d, x, w in ((-1.5, 7.0, 0.35), (-1.2, 6.75, 0.6), (-0.6, 6.4, 0.9), (0.1, 6.2, 1.2), (0.9, 6.15, 1.4), (1.8, 6.15, 1.25), (2.5, 6.05, 0.8), (2.75, 5.95, 0.4)):
        rings.append([m.vert(x - 0.06, w, d, 0.4), m.vert(x - 0.06, -w, d, 0.4), m.vert(x + 0.06, -w, d, 0.6), m.vert(x + 0.06, w, d, 0.6)])
    m.skin(rings, "brass")
    branches(m, [[(1.1, 0, 1.1), (1.5, 0, 2.0), (2.2, 0, 3.1), (3.0, 0, 3.72), (3.9, 0, 3.45), (5.2, 0.2, 2.85), (6.05, 0.3, 2.45)],
                 [(2.25, 0.1, 3.2), (2.45, 0.7, 2.3), (3.3, 1.1, 1.45), (4.6, 1.2, 0.98), (5.5, 1.1, 0.88), (6.1, 1.0, 1.0)],
                 [(2.9, 0.1, 3.65), (3.8, 0.7, 2.9), (4.8, 1.0, 2.15), (5.5, 1.0, 1.85), (6.1, 0.9, 1.9)],
                 [(2.5, -0.1, 3.4), (3.3, -0.6, 2.5), (4.8, -0.9, 1.5), (6.1, -0.9, 1.2)]])
    return hilt(m, 6.0, 0.55)


def officer_sabre():
    """An American infantry officer's sabre, 1805 to 1815: eagle head, ivory grip, broad curved blade."""
    m = Mesh(2.4, 0.8)
    blade(m, [(4.6, 0.02), (9, 0.2), (13, 0.2), (16, 0.0), (20, -0.45), (25, -1.4), (30, -2.8), (33, -4.0), (35, -4.95), (36, -5.35), (36.6, -5.55)],
          [(4.6, 1.38), (9, 1.45), (13, 1.36), (16, 1.2), (20, 0.85), (25, -0.1), (30, -1.6), (33, -2.75), (35, -3.9), (36, -4.7), (36.62, -5.5)], 0.28, bold=True)
    rings = [0.8, 1.3, 1.75, 2.2, 2.65, 3.1, 3.55, 4.05]
    m.loft(rings, [(x, 0.7 - 0.6 * min((x - 0.8) / 2, 1) - 0.03 * (x > 2.8) + 0.05 * (i % 2)) for i, x in enumerate(rings)], [(x, 1.42 - 0.02 * i - 0.07 * (i % 2)) for i, x in enumerate(rings)], [(0.8, 0.8), (2.5, 0.95), (4.05, 0.85)], "ivory")
    m.sweep([(1.0, 0.4, 0.98, 1.5, 0.86), (0.5, 0.7, 0.98, 1.52, 0.92), (0.1, 1.25, 1.0, 1.62, 0.92), (0.0, 1.9, 0.98, 1.85, 0.8), (0.25, 2.4, 0.9, 2.3, 0.6), (0.62, 2.72, 0.88, 2.65, 0.32)], "steel")
    m.tube([(0.9, 0, 0.42, 0.13), (2.2, 0, 0.12, 0.13), (4.1, 0, 0.03, 0.13)], "steel", 5)
    m.loft((3.98, 4.45), [(0, -0.05)], [(0, 1.38)], [(0, 1.0)], "steel")
    m.slab([(4.35, 0.2), (5.2, 0.25), (5.7, 0.7), (5.2, 1.1), (4.35, 1.2)], 0, 0.8, "steel", 0.12)
    m.tube([(4.52, 0, 0.1, 0.14), (4.7, 0, -0.45, 0.13), (5.1, 0, -1.0, 0.13), (5.6, 0, -1.25, 0.16), (5.95, 0, -1.0, 0.1)], "steel", 6)
    m.tube([(4.45, 0, 1.3, 0.12), (4.6, 0, 2.0, 0.11), (4.75, 0, 2.7, 0.11), (4.68, 0, 3.2, 0.2), (4.45, 0, 3.35, 0.12)], "steel", 6)
    m.tube([(0.85, 0, 2.6, 0.1), (1.05, 0, 3.2, 0.1), (1.6, 0, 3.7, 0.12), (2.4, 0, 3.82, 0.22), (3.2, 0, 3.42, 0.27), (3.9, 0, 3.0, 0.22), (4.6, 0, 2.86, 0.12)], "steel", 6)
    return hilt(m, 4.4, 0.68)


def ink(points):
    """Places read off the briquet's photo enlarged six times (159.6 px an inch), in inches."""
    return [((x - 66) / 159.6, s, (y - 288) / 159.6, r) for x, y, s, r in points]


def briquet():
    """The French infantry sabre, year IX and XI, called the briquet: 23.2 in blade, brass hilt cast in one piece."""
    m = Mesh(3.0, 0.45)
    blade(m, [(5.5, 0.02), (7.2, 0.25), (9.5, 0.5), (12, 0.75), (15, 0.93), (18.5, 1.02), (21.9, 0.94), (24.1, 0.79), (26.4, 0.56), (27.7, 0.42), (28.62, 0.4)],
          [(5.5, 1.55), (7.2, 1.73), (9.5, 1.91), (12, 2.09), (15, 2.24), (18.5, 2.31), (21.9, 2.18), (24.1, 1.96), (26.4, 1.55), (27.7, 1.1), (28.66, 0.47)], 0.3, bold=True)
    # The grip: ribs round it (28 on the real one, 14 here), under a plain strap that runs from the pommel along its back.
    xs = [0.9 + 4.35 * i / 28 for i in range(29)]
    top = [(0.9, -0.05), (1.6, -0.26), (2.7, -0.27), (3.8, -0.16), (5.3, 0.06)]
    under = [(0.9, 0.7), (1.6, 0.6), (2.7, 0.75), (3.8, 1.02), (5.3, 1.38)]
    m.loft(xs, top, [(x, lerp(under, x) - 0.08 * (i % 2)) for i, x in enumerate(xs)], [(x, 0.96 - 0.17 * (i % 2)) for i, x in enumerate(xs)], "brass")
    m.tube([(0.7, 0, -0.06, 0.2), (1.6, 0, -0.2, 0.17), (2.7, 0, -0.21, 0.17), (3.8, 0, -0.1, 0.17), (5.3, 0, 0.1, 0.18)], "brass", 6)
    m.loft((0.08, 0.24, 0.55, 1.0), [(0.08, 0.1), (0.24, -0.04), (0.55, -0.2), (1.0, -0.28)], [(0.08, 0.62), (0.24, 0.78), (1.0, 0.78)], [(0.08, 0.6), (0.24, 0.85), (1.0, 0.95)], "brass")
    # One bar: from the pommel round the knuckles, across the blade, and on into the quillon with its ball.
    m.tube(ink([(150, 340, 0, 0.2), (152, 430, 0, 0.2), (152, 510, 0, 0.2), (188, 605, 0, 0.2), (268, 690, 0, 0.2), (400, 755, 0, 0.2), (560, 778, 0, 0.2), (720, 758, 0, 0.2),
                (830, 690, 0, 0.2), (890, 590, 0, 0.21), (922, 470, 0, 0.24), (936, 350, 0, 0.24), (956, 260, 0, 0.21), (1005, 172, 0, 0.19), (1070, 128, 0, 0.17), (1105, 122, 0, 0.17)]), "brass", 6)
    m.tube(ink([(1088, 134, 0, 0.12), (1108, 142, 0, 0.26), (1134, 157, 0, 0.3), (1160, 170, 0, 0.24), (1174, 178, 0, 0.1)]), "brass", 8)
    m.slab([(5.18, -0.12), (5.62, -0.1), (5.6, 0.75), (5.5, 1.6), (5.05, 1.6), (5.15, 0.75)], 0, 1.0, "brass", 0.12)
    return hilt(m, 5.4, 0.75)


def briquet_scabbard():
    """Its scabbard off the same photo, black leather with brass at both ends; it lies where the blade does."""
    m = Mesh(3.0, 0.45)
    top = [(5.45, 0.05), (7.4, 0.14), (8.4, 0.26), (10.2, 0.44), (12.1, 0.59), (14, 0.74), (17.7, 0.88), (21.5, 0.84), (23.4, 0.72), (25.6, 0.53), (26.8, 0.38), (28.3, 0.11), (29.2, -0.04), (29.65, -0.06)]
    low = [(5.45, 1.56), (7.4, 1.8), (8.4, 1.91), (10.2, 2.02), (12.1, 2.17), (14, 2.31), (17.7, 2.46), (21.5, 2.34), (23.4, 2.19), (25.6, 1.92), (26.8, 1.65), (28.3, 1.05), (29.2, 0.45), (29.65, 0.14)]
    wide = [(5.45, 0.6), (17, 0.56), (25, 0.48), (28.5, 0.34), (29.65, 0.12)]
    mid = [(x, (v + lerp(low, x)) / 2) for x, v in top]
    top = [(x, lerp(mid, x) + (v - lerp(mid, x)) * WIDE * 0.95) for x, v in top]
    low = [(x, lerp(mid, x) + (v - lerp(mid, x)) * WIDE * 0.95) for x, v in low]
    wide = [(x, v * 2.6) for x, v in wide]

    def over(line, by):
        return [(x, v + by) for x, v in line]
    m.loft((7.3, 9.5, 12, 14.5, 17.7, 21, 23.4, 25.8), top, low, wide, "leather")
    for xs in ((5.62, 7.45), (25.6, 26.8, 28.0, 28.9, 29.4, 29.65)):
        m.loft(xs, over(top, -0.08), over(low, 0.08), over(wide, 0.2), "brass")
    m.tube([(6.6, 0.75, 0.85, 0.45), (6.6, 1.1, 0.85, 0.34)], "brass", 8)  # the stud that holds it in the frog
    return m


def diamond(m, stations, colour="steel"):
    """A spear point of four faces: (x, half width, half thickness)."""
    m.skin([[m.vert(x, 0, -w, 0.1), m.vert(x, t, 0, 0.5), m.vert(x, 0, w, 0.9), m.vert(x, -t, 0, 0.5)] for x, w, t in stations], colour)


def french_lance():
    """The French ball lance of 1807: 2.51 m, 25 cm blade, iron straps down the shaft."""
    m = Mesh(42, 0)
    m.tube([(0, 0, 0, 0.1), (0.6, 0, 0, 0.26), (3.7, 0, 0, 0.57)], "iron", 8)
    m.tube([(3.6, 0, 0, 0.6), (30, 0, 0, 0.64), (60, 0, 0, 0.62), (84, 0, 0, 0.56)], "wood", 8)
    for d in (-1, 1):  # flush with the wood, a screw every few inches
        m.slab([(45.5, d * 0.58), (84, d * 0.52), (84, d * 0.62), (45.5, d * 0.68)], 0, 0.5, "steel")
    m.tube([(83.7, 0, 0, 0.62), (87.0, 0, 0, 0.36)], "steel", 8)
    m.tube([(86.95, 0, 0, 0.36), (87.1, 0, 0, 0.54), (87.3, 0, 0, 0.62), (87.5, 0, 0, 0.54), (87.65, 0, 0, 0.34)], "steel", 10)
    m.tube([(87.5, 0, 0, 0.34), (88.9, 0, 0, 0.3)], "steel", 8)
    diamond(m, [(88.5, 0.3, 0.3), (89.4, 0.62, 0.32), (93, 0.52, 0.29), (97.5, 0.32, 0.2), (98.4, 0.22, 0.15), (98.8, 0.05, 0.05)])
    pennon(m, 70, 83.5)
    return m


def british_lance():
    """The British lance of 1821: 2.75 m, a big ball, studs for the pennon, the white hand strap."""
    m = Mesh(47, 0)
    m.tube([(0, 0, 0, 0.3), (0.3, 0, 0, 0.42), (5.9, 0, 0, 0.56)], "iron", 8)
    m.tube([(5.8, 0, 0, 0.54), (40, 0, 0, 0.6), (70, 0, 0, 0.56), (96.3, 0, 0, 0.48)], "maple", 8)
    for d in (-1, 1):
        m.slab([(75, d * 0.5), (96.3, d * 0.42), (96.3, d * 0.52), (75, d * 0.6)], 0, 0.42, "steel")
    for x in (82, 88.4, 94.1):
        m.tube([(x, 0, -0.5, 0.09), (x, 0, -0.72, 0.09), (x, 0, -0.76, 0.17), (x, 0, -0.95, 0.12)], "iron", 5)
    m.tube([(96.1, 0, 0, 0.5), (96.3, 0, 0, 0.82), (96.7, 0, 0, 0.98), (97.1, 0, 0, 0.82), (97.3, 0, 0, 0.42)], "steel", 10)
    m.tube([(97.2, 0, 0, 0.32), (99.3, 0, 0, 0.24)], "steel", 8)
    diamond(m, [(98.6, 0.22, 0.24), (99.4, 0.44, 0.28), (104, 0.36, 0.24), (107, 0.24, 0.16), (108.3, 0.02, 0.02)])
    m.tube([(56.2, 0, 0, 0.7), (56.5, 0, 0, 0.78), (58.7, 0, 0, 0.78), (59.0, 0, 0, 0.68)], "white", 8)
    m.tube([(58.0, 0, -0.7, 0.14), (62, 0, -1.7, 0.14), (69, 0, -2.6, 0.14), (72.3, 0, -2.5, 0.16), (72.5, 0, -1.6, 0.14), (66, 0, -1.2, 0.14), (58.6, 0, -0.65, 0.14)], "white", 4)
    pennon(m, 81.5, 94.5)
    return m


def pennon(m, x0, x1):
    """The swallow-tailed flag, red over white, blown back along the shaft's foot side."""
    mid = (x0 + x1) / 2
    long = 27
    for colour, a, b in (("red", x1, mid), ("white", mid, x0)):
        rings = []
        for k in range(8):
            t = k / 7
            d = 0.5 + long * t
            tail = max(t - 0.55, 0) / 0.45  # the notch between the tails
            edge, inner = a, b
            if colour == "red":
                inner = b + (a - b) * 0.55 * tail
                edge = a - (a - b) * 0.25 * tail
            else:
                edge = a - (a - b) * 0.55 * tail
                inner = b + (a - b) * 0.25 * tail
            s = math.sin(t * 5.2) * 1.3 * t ** 0.5
            rings.append([m.vert(edge, s + 0.06, d, 0.45), m.vert(inner, s + 0.06, d, 0.55), m.vert(inner, s - 0.06, d, 0.55), m.vert(edge, s - 0.06, d, 0.45)])
        m.skin(rings, colour)


def boots():
    """Hessian boots, knee high, the top cut to a V in front with a tassel."""
    m = Mesh(0, 8)
    for s, x in ((-2.5, 0), (2.5, 1.4)):
        rings = []
        for d, back, front, w in ((0, -2.3, 2.3, 2.15), (3.5, -2.45, 2.2, 2.2), (8, -1.9, 1.8, 1.75), (11, -1.65, 1.9, 1.6), (12.6, -1.9, 3.2, 1.65), (13.9, -2.0, 6.2, 1.7), (14.9, -2.0, 7.6, 1.6)):
            ring = []
            for k in range(12):
                t = 2 * math.pi * k / 12
                lean = math.cos(t)
                px = x + (back + front) / 2 + lean * (front - back) / 2
                dip = -1.5 * max(lean, 0) ** 4 - 0.8 * max(-lean, 0) ** 2 + 0.6 if d == 0 else (0.7 * max(lean, 0) ** 2 if d == 12.6 else 0)
                notch = 1.6 if d == 0 and k == 0 else 0
                ring.append(m.vert(px, s + math.sin(t) * w * (1 - 0.12 * max(lean, 0) ** 2 * (d > 13)), d + dip + notch, d / 15))
            rings.append(ring)
        m.skin(rings, "leather")
        m.loft((x - 2.1, x - 1, x + 0.6, x + 0.9, x + 4, x + 6.5, x + 7.7), [(0, 14.75)], [(x + 0.6, 16.1), (x + 0.9, 15.4)],
               [(x - 2.1, 1.9), (x - 1, 2.9), (x + 0.9, 2.8), (x + 4, 3.5), (x + 6.5, 2.7), (x + 7.7, 1.2)], "black", side=s)
        m.tube([(x + 2.35, s, 1.0, 0.24), (x + 2.6, s, 1.7, 0.2), (x + 2.7, s, 3.0, 0.42)], "brass", 6)
    return m


def cartridge_box():
    """The British 60 round pouch of 1804: plain black leather, the flap open on its tin tray."""
    m = Mesh(0, 0)
    # (x runs front to back here, s across)
    m.slab([(-1.6, -2.9), (1.6, -2.9), (1.6, 3.6), (1.1, 3.9), (-1.2, 3.9), (-1.6, 3.4)], 0, 7.4, "leather", 0.15)
    m.slab([(-1.25, -3.05), (1.25, -3.05), (1.25, -2.6), (-1.25, -2.6)], 0, 6.8, "steel")
    for k in range(10):
        for x in (-0.6, 0.6):
            s = -2.95 + k * 0.655
            m.tube([(x, s, -2.8, 0.29), (x, s, -3.5, 0.29)], "paper", 6)
    rings = []
    for d, x, w in (  # the flap, thrown back
        (-2.7, 1.5, 3.65), (-4.4, 1.95, 3.75), (-6.6, 2.5, 4.0), (-8.3, 3.2, 4.7), (-8.9, 3.5, 4.6), (-9.3, 3.7, 4.0)):
        rings.append([m.vert(-x - 0.1, -w, d, 0.3), m.vert(-x - 0.1, w, d, 0.3), m.vert(-x + 0.1, w, d, 0.6), m.vert(-x + 0.1, -w, d, 0.6)])
    m.skin(rings, "leather")
    m.slab([(-2.1, -5.6), (-2.7, -7.9), (-2.95, -7.9), (-2.3, -5.6)], 0, 1.9, "black")
    m.slab([(1.75, -1.4), (1.55, -1.4), (1.55, 3.2), (1.75, 3.2)], 0, 5.0, "black", 0.05)
    m.tube([(-0.2, 0, 3.85, 0.18), (-0.2, 0, 4.35, 0.18), (-0.2, 0, 4.4, 0.38), (-0.2, 0, 4.65, 0.3)], "black", 6)
    return m


def drill_book():
    """An officer's drill book of the time: calf binding, raised bands on the spine."""
    m = Mesh(0, 0)
    m.slab([(-0.55, -4.0), (0.55, -4.0), (0.55, 4.0), (-0.55, 4.0)], 0.1, 4.9, "paper")
    for x in (-0.68, 0.68):
        m.slab([(x - 0.12, -4.25), (x + 0.12, -4.25), (x + 0.12, 4.25), (x - 0.12, 4.25)], 0.15, 5.3, "wood", 0.05)
    m.tube([(0, -2.45, -4.25, 0.8), (0, -2.45, 4.25, 0.8)], "wood", 10)
    for d in (-2.7, -0.9, 0.9, 2.7):
        m.tube([(0, -2.5, d - 0.12, 0.88), (0, -2.5, d + 0.12, 0.88)], "wood", 10)
    m.tube([(0, -2.47, -2.3, 0.84), (0, -2.47, -1.3, 0.84)], "red", 10)
    return m


ITEMS = {name: (lambda name=name: gun(name)) for name in GUNS} | {name: (lambda name=name: pistol(name)) for name in catalog.PISTOLS} | {
    "side_bayonet": socket_bayonet,
    "side_sword_bayonet": sword_bayonet,
    "side_sabre": light_sabre,
    "side_heavy_sword": heavy_sword,
    "side_plug_bayonet": plug_bayonet,
    "side_pioneer_bayonet": pioneer_bayonet,
    "side_sabre_french": french_sabre,
    "side_sabre_officer": officer_sabre,
    "side_cuirassier": cuirassier_sword,
    "side_briquet": briquet,
    "lance_french": french_lance,
    "lance_british": british_lance,
    "eq_boots": boots,
    "eq_cartridge_box": cartridge_box,
    "eq_drill_book": drill_book,
    "eq_briquet_scabbard": briquet_scabbard,
}


def paint(finish):
    """The picture: each colour's row runs from lit (top) to shaded (bottom), with grain in the wood, a sheen on
    the metal and a little wear."""
    colours = PALETTE | FINISHES[finish]
    rng = np.random.default_rng(1796)
    img = np.zeros((SIZE, SIZE, 3))

    def streaks(rows, stretch):
        n = rng.normal(size=(rows, SIZE // stretch + 2))
        x = np.linspace(0, n.shape[1] - 2, SIZE)
        i = x.astype(int)
        f = x - i
        f = f * f * (3 - 2 * f)
        return n[:, i] * (1 - f) + n[:, i + 1] * f

    t = np.clip((np.arange(ROW) - 2 + 0.5) / (ROW - 4), 0, 1)[:, None]
    for k, key in enumerate(KEYS):
        light = 1.16 - 0.42 * t
        if key in ("steel", "iron", "brass"):
            light = 1.0 - 0.34 * t + 0.42 * np.exp(-((t - 0.24) / 0.1) ** 2) - 0.12 * np.exp(-((t - 0.6) / 0.12) ** 2)
            grain = 0.022 * streaks(ROW, 6)
        elif key in ("wood", "dark"):
            grain = 0.085 * streaks(ROW, 30) + 0.04 * streaks(ROW, 9)
        else:
            grain = 0.02 * streaks(ROW, 5)
        img[k * ROW:(k + 1) * ROW] = np.array(colours[key])[None, None] / 255 * (light + grain)[..., None]
    return np.clip(img, 0, 1)


def save_paint(finish):
    img = bpy.data.images.new(finish, SIZE, SIZE)
    rgba = np.ones((SIZE, SIZE, 4), np.float32)
    rgba[..., :3] = paint(finish)[::-1]
    img.pixels = rgba.ravel()
    img.filepath_raw, img.file_format = str(OUT / f"{finish}.png"), "PNG"
    img.save()
    return img


def material(finish="fin_plain"):
    img = save_paint(finish)
    mat = bpy.data.materials.new("arms")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image = img
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    bsdf.inputs["Specular IOR Level"].default_value = 0.2
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build(name, mat):
    return ITEMS[name]().object(name, mat)


def picture(ob, finish="fin_plain", side=False):
    s = bpy.context.scene
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 24, True
    s.view_settings.view_transform = "Standard"
    s.render.film_transparent = True
    s.world = s.world or bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.92, 0.95, 1, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    extra = ob.name.startswith("eq_")
    # seen from its right side (the lock side), muzzle to the right; extras a little from the front
    view = Vector((-0.55, -1, 0.35)) if extra else Vector((-1, 0.0, 0.18))
    s.render.resolution_x, s.render.resolution_y = (360, 300) if extra else (900, 200)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    cam.rotation_euler = (-view).to_track_quat("-Z", "Y").to_euler()
    s.collection.objects.link(cam)
    s.camera = cam
    bpy.context.view_layer.update()
    inv = cam.rotation_euler.to_matrix().inverted()
    pts = [inv @ v.co for v in ob.data.vertices]
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    cam.location = cam.rotation_euler.to_matrix() @ ((lo + hi) / 2) + view.normalized() * 30
    if side:  # 24 px an inch, the whole piece and an inch round it
        view = Vector((-1, 0, 0))
        cam.rotation_euler = (-view).to_track_quat("-Z", "Y").to_euler()
        inv = cam.rotation_euler.to_matrix().inverted()
        pts = [inv @ v.co for v in ob.data.vertices]
        lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max))
        cam.location = cam.rotation_euler.to_matrix() @ ((lo + hi) / 2) + view * 30
        s.render.resolution_x, s.render.resolution_y = (round(((hi - lo)[i] / K + 2) * 24) for i in range(2))
    aspect = s.render.resolution_x / s.render.resolution_y
    longest = 6.7 if ob.name.startswith("wpn_") else 0  # guns keep their true sizes beside each other
    cam.data.ortho_scale = max(hi.x - lo.x, (hi.y - lo.y) * aspect, longest) * 1.04
    if side:
        cam.data.ortho_scale = s.render.resolution_x / 24 * K
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 1.9, 0.1
    sun.rotation_euler = Vector((-0.8, -0.5, 1.0)).to_track_quat("Z", "Y").to_euler()
    s.collection.objects.link(sun)
    s.render.filepath = str(OUT / (f"{ob.name}.png" if finish == "fin_plain" else f"{ob.name}@{finish}.png"))
    if side:
        s.render.filepath = str(OUT / f"side_{ob.name}.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for finish in FINISHES:
        save_paint(finish)
    wanted = [a for a in sys.argv[2:] if a in ITEMS] or list(ITEMS)
    for name in wanted:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ob = build(name, material())
        print(name, "triangles", sum(len(p.vertices) - 2 for p in ob.data.polygons))
        bpy.ops.export_scene.fbx(filepath=str(OUT / f"{name}.fbx"), object_types={"MESH"}, add_leaf_bones=False)
        if "side" in sys.argv[2:]:
            picture(ob, side=True)
        if "pictures" in sys.argv[2:]:
            if "side" in sys.argv[2:]:
                bpy.ops.wm.read_factory_settings(use_empty=True)
                ob = build(name, material())
            picture(ob)
            for finish in FINISHES:
                if finish != "fin_plain" and not name.startswith("eq_"):
                    bpy.ops.wm.read_factory_settings(use_empty=True)
                    picture(build(name, material(finish)), finish)
