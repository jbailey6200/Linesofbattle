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

OUT = Path(sys.argv[1])
K = 5.6 / 55.25  # studs an inch: the line musket (55.25 in) is 5.6 studs long
PALETTE = {"wood": (88, 53, 35), "dark": (60, 40, 30), "steel": (146, 147, 148), "iron": (88, 87, 86), "brass": (158, 126, 66),
           "leather": (44, 36, 32), "paper": (214, 202, 174), "red": (122, 34, 34), "white": (214, 210, 198), "black": (24, 24, 26)}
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
        for f in data.polygons:
            row = f.material_index
            for i in f.loop_indices:
                v = data.loops[i].vertex_index
                t = 0.5 * (1 - normals[i].vector.z) / 2 + 0.5 * min(max(height[v].value, 0), 1)
                along = (reach - data.vertices[v].co.y) / (66 * K)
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


def gun(name):
    g = GUNS[name]
    m = Mesh(12.3, 1.65)
    trim, metal = g["trim"], g["metal"]
    rear, r0, r1 = g["barrel"]
    end = g["length"]
    fore = g["xs"][-1]
    # The stock, thickest at the lock, and the plate on its butt.
    lock_x = g["lock"][0][0]
    width = [(0, 1.95), (6, 1.8), (9.8, 1.5), (lock_x, 1.75), (lock_x + 1.5, 2.0), (lock_x + 6.5, 1.95), (lock_x + 8.5, 1.65), (fore, 1.3)]
    m.loft(g["xs"], g["top"], g["bottom"], width, g["wood"], g["butt"])
    x = g["xs"][0]
    grown = [(d, at - 0.16) for d, at in g["butt"]]
    t, b = lerp(g["top"], x), lerp(g["bottom"], x)
    rings = []
    for curve, grow in ((grown, 0.0), ([(d, at + 0.05) for d, at in g["butt"]], 0.05)):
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
    # Barrel, bore and ramrod.
    sides = 8 if g.get("eight") else 10
    m.tube([(rear, 0, r0, r0), (rear + (end - rear) * 0.3, 0, (r0 * 0.4 + r1 * 0.6), r0 * 0.4 + r1 * 0.6), (end, 0, r1, r1)], metal, sides)
    m.tube([(end - 0.02, 0, r1, r1 * 0.68), (end + 0.02, 0, r1, r1 * 0.68)], "black", 8)
    a, da, z, dz = g["rod"]
    m.tube([(a, 0, da, 0.13), (z - 0.5, 0, dz, 0.13), (z - 0.35, 0, dz, 0.2), (z, 0, dz, 0.22)], "steel", 6)
    for p0, p1, d in g.get("pipes", ()):
        m.tube([(p0, 0, d, 0.25), (p1, 0, d - 0.02, 0.25)], trim, 6)
    under = lambda x: lerp(g["bottom"], x)

    def band(p0, p1, colour, grow=0.09):
        r = r0 + (r1 - r0) * (p0 - rear) / (end - rear)
        m.loft((p0, p1), [(p0, -grow), (p1, -grow)], [(p0, under(p0) + grow), (p1, under(p1) + grow)],
               [(p0, max(lerp(width, p0), 2 * r) + 0.16), (p1, max(lerp(width, p1), 2 * r) + 0.12)], colour)

    for p0, p1, colour in g.get("bands", ()):
        band(p0, p1, colour)
    if "cap" in g:  # two straps joined by a plate below the barrel
        p0, p1, colour = g["cap"]
        band(p0, p0 + 0.75, colour)
        band(p1 - 0.75, p1, colour, 0.06)
        m.loft((p0 + 0.7, p1 - 0.7), [(0, 0.3)], [(p0, under(p0) + 0.08), (p1, under(p1) - 0.02)], [(0, 1.36)], colour)
    if "nose" in g:
        p0, p1, t, b0, b1 = g["nose"]
        m.loft((p0, p1), [(0, t)], [(p0, b0 + 0.02), (p1, b1)], [(0, 1.34)], trim)
    # The lock, on the right side; the plate that holds its screws on the left.
    s = 1.02
    m.slab(g["lock"], s, 0.22, "iron", 0.07)
    m.slab([(px, pd) for px, pd in ((lock_x + 1.4, 1.5), (lock_x + 2.4, 1.05), (lock_x + 5.6, 1.1), (lock_x + 5.2, 1.5))], -s, 0.12, trim, 0.03)
    p0, p1, d0, d1 = g["pan"]
    m.slab([(p0, d0), (p1, d0), (p1 - 0.35, d1), (p0 + 0.35, d1)], s + 0.2, 0.42, g.get("pan_colour", "iron"), 0.05)
    # The cock: a goose neck up from its screw, the comb behind, and two jaws that hold the flint.
    bx, bd, nx, nd, tx, td, jx, jd = g["cock"]  # its screw, the neck, top of the jaw screw, tip of the lower jaw
    c = s + 0.27
    m.tube([(bx, c + 0.14, bd, 0.18), (bx, c + 0.24, bd, 0.16)], "steel", 6)
    lean = Vector((jx - nx, jd - nd)).normalized()
    up = Vector((lean.y, -lean.x))
    if up.y > 0:
        up = -up
    seat = Vector((jx, jd)) - lean * 1.0  # the back of the lower jaw
    mid = (bd + seat.y) / 2
    m.slab([(bx - 0.52, bd + 0.05), (bx - 0.6, bd - 0.45), (min(bx, seat.x) - 0.36, mid - 0.1), (seat.x - 0.2, seat.y - 0.1), (seat.x + 0.22, seat.y - 0.08),
            (seat.x + 0.2, seat.y + 0.2), (min(bx, seat.x) + 0.1, mid + 0.05), (bx + 0.22, bd - 0.42), (bx + 0.5, bd - 0.1), (bx + 0.42, bd + 0.35), (bx, bd + 0.52), (bx - 0.4, bd + 0.38)],
           c, 0.34, "iron", 0.08)
    comb = Vector((tx - 0.22, td + 0.18))
    m.tube([(seat.x - 0.02, c, seat.y, 0.16), ((seat.x + comb.x) / 2 - 0.08, c, (seat.y + comb.y) / 2, 0.13), (comb.x, c, comb.y, 0.11)], "iron", 5)
    for lift, long, thick in ((-0.02, 1.0, 0.2), (0.42, 0.9, 0.18)):
        q = seat + up * lift
        m.slab([tuple(q), tuple(q + lean * long), tuple(q + lean * (long - 0.06) + up * thick * 0.7), tuple(q + lean * 0.1 + up * thick)], c, 0.6, "iron", 0.04)
    q = seat + up * 0.17
    m.slab([tuple(q + lean * 0.35), tuple(q + lean * 1.3 + up * 0.08), tuple(q + lean * 1.25 + up * 0.18), tuple(q + lean * 0.35 + up * 0.24)], c, 0.46, "black")
    q = seat + lean * 0.45 + up * 0.5
    top = Vector((tx + 0.05, td))
    m.tube([(q.x, c, q.y, 0.09), (top.x, c, top.y + 0.3, 0.09), (top.x, c, top.y + 0.28, 0.19), (top.x, c, top.y, 0.17)], "iron", 6)
    f = g["frizzen"]
    m.slab([f[0], f[1], f[2], f[3], (f[3][0] - 0.02, f[3][1] + 0.3), (f[2][0] + 0.3, f[2][1] + 0.12), (f[1][0] + 0.32, f[1][1] + 0.1), (f[0][0] + 0.35, f[0][1])], s + 0.2, 0.5, "iron", 0.05)
    m.tube([(f[0][0] + 0.1, s + 0.16, f[0][1] + 0.12, 0.1), (f[0][0] + 0.9, s + 0.14, f[0][1] + 0.3, 0.08), (p0 + 0.2, s + 0.14, d1 + 0.2, 0.07)], "steel", 4)
    # Guard, trigger, and what else the piece carries.
    last = len(g["guard"]) - 1
    m.tube([(px, 0, pd - (0.1 if i in (0, 1, last) and "eight" not in g else 0), 0.15) for i, (px, pd) in enumerate(g["guard"])], trim, 5)
    tx0, td0, tx1, td1 = g["trigger"]
    m.tube([(tx0, 0, td0, 0.13), (tx1 - 0.08, 0, (td0 + td1) / 2, 0.11), (tx1, 0, td1, 0.08)], "iron", 5)
    for loop in g.get("loops", ()):
        m.tube([(px, 0 if pd > 1.4 else 0.5, pd, 0.1) for px, pd in loop], "steel", 4)
    if "sight" in g:
        px, high = g["sight"]
        m.slab([(px - 0.2, 0.1), (px, -high), (px + 0.2, -high), (px + 0.3, 0.1)], 0, 0.5, "iron")
    if "bar" in g:
        p0, p1, d = g["bar"]
        m.slab([(p0, d - 0.16), (p1, d - 0.22), (p1, d + 0.2), (p0, d + 0.16)], 0.72, 0.34, "iron", 0.05)
    if "plate" in g:
        m.slab(g["plate"], 0.96, 0.1, "brass", 0.03)
    m.slab([(end - 1.9, 0.05), (end - 1.75, -0.12), (end - 1.5, -0.12), (end - 1.4, 0.05)], 0, 0.14, metal)
    return m


def socket_bayonet():
    """The Brown Bess bayonet: 17 in three-edged blade."""
    m = Mesh(-1.9, 0)
    m.tube([(-3.95, 0, 0, 0.56), (-3.7, 0, 0, 0.56), (-3.65, 0, 0, 0.5), (-0.1, 0, 0, 0.55)], "steel", 10)
    m.tube([(-0.12, 0, 0, 0.42), (-0.08, 0, 0, 0.42)], "black", 8)
    m.tube([(-0.55, 0, -0.35, 0.36), (-0.6, 0, -0.9, 0.3), (-0.4, 0, -1.55, 0.24), (0.1, 0, -1.9, 0.25), (0.7, 0, -1.92, 0.3)], "steel", 6)
    m.tube([(0.5, 0, -1.95, 0.36), (1.2, 0, -1.95, 0.38), (12, 0, -1.93, 0.26), (16, 0, -1.93, 0.15), (17.3, 0, -1.93, 0.01)], "steel", 3, 0.25)
    return m


def blade(m, back, edge, thick, colour="steel"):
    """A blade between its traced back and edge: thick at the back, thin at the edge, with the hollow between."""
    rings = []
    for (x, t), (x2, b) in zip(back, edge):
        h = b - t
        rings.append([m.vert(x, thick / 2, t, 0), m.vert(x + (x2 - x) * 0.4, thick * 0.28, t + h * 0.4, 0.62), m.vert(x2, 0.02, b, 0.1),
                      m.vert(x2, -0.02, b, 0.1), m.vert(x + (x2 - x) * 0.4, -thick * 0.28, t + h * 0.4, 0.62), m.vert(x, -thick / 2, t, 0)])
    m.skin(rings, colour)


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
          [(0.6, 1.48), (5, 1.98), (10, 2.33), (15, 2.4), (20, 2.14), (25, 1.55), (28, 0.95), (31, -0.1), (32, -0.75), (32.7, -1.5), (33, -2.16)], 0.3)
    m.loft((-5.3, -4.9, -4.2, -3, -1.6, -0.4), [(-5.3, 0.25), (-4.9, -0.1), (-4.2, -0.3), (-3, -0.2), (-0.4, 0.05)],
           [(-5.3, 1.1), (-4.9, 1.3), (-4.2, 1.05), (-3, 1.12), (-1.6, 1.25), (-0.4, 1.25)], [(-5.3, 0.8), (-3, 1.05), (-0.4, 0.95)], "leather")
    m.tube([(-0.4, 0, 0.0, 0.17), (-3, 0, -0.24, 0.17), (-4.3, 0, -0.32, 0.18), (-5.05, 0, -0.05, 0.2), (-5.35, 0, 0.6, 0.2), (-5.15, 0, 1.25, 0.18)], "steel", 5)
    m.slab([(-0.75, 0.05), (0.75, 0.1), (0.65, 1.0), (-0.75, 1.0)], 0, 1.15, "steel", 0.12)
    m.tube([(-0.35, 0, 0.3, 0.24), (-0.1, 0, -0.7, 0.2), (0.35, 0, -1.25, 0.17), (0.75, 0, -1.4, 0.17)], "steel", 6)
    m.tube([(0.85, 0.2, -1.35, 0.28), (0.85, -0.2, -1.35, 0.28)], "steel", 8)
    m.tube([(-0.35, 0, 0.8, 0.22), (-0.75, 0, 2.0, 0.2), (-1.2, 0, 2.95, 0.2), (-2.6, 0, 3.0, 0.18), (-4.0, 0, 3.25, 0.18), (-5.0, 0, 3.05, 0.18), (-5.42, 0, 2.3, 0.18), (-5.2, 0, 1.55, 0.18), (-5.1, 0, 1.0, 0.17)], "steel", 5)
    return m


def heavy_sword():
    """The British heavy cavalry sword of 1796: 35 in straight blade with its hatchet point, and the pierced disc guard."""
    m = Mesh(-3, 0.6)
    blade(m, [(-0.45, 0.02), (10, 0.02), (20, -0.06), (30, -0.24), (33.8, -0.3), (34.8, -0.3), (35.5, -0.3), (36, -0.3)],
          [(-0.45, 1.36), (10, 1.22), (20, 1.08), (30, 0.9), (33.8, 0.8), (34.8, 0.58), (35.5, 0.2), (36, -0.24)], 0.34)
    m.loft((-5.4, -5.0, -4.2, -3, -1.6, -0.5), [(-5.4, 0.7), (-5.0, 0.15), (-4.2, 0.05), (-0.5, 0.1)],
           [(-5.4, 1.5), (-5.0, 1.55), (-4.2, 1.15), (-3, 1.1), (-1.6, 1.25), (-0.5, 1.25)], [(-5.4, 0.8), (-3, 1.05), (-0.5, 0.95)], "leather")
    m.tube([(-0.5, 0, 0.05, 0.16), (-4.2, 0, 0.02, 0.17), (-5.0, 0, 0.18, 0.19), (-5.4, 0, 0.75, 0.2), (-5.3, 0, 1.5, 0.18)], "steel", 5)
    m.slab([(-0.4, 0.55), (1.2, 0.6), (1.2, 0.95), (-0.4, 1.0)], 0, 0.62, "steel", 0.06)
    # The disc, seen edge on in the photo: 4.6 in high, 3.6 in wide.
    rings = []
    for x, grow in ((-0.62, 0.0), (-0.42, 0.0), (-0.42, -0.35), (-0.5, -0.45)):
        rings.append([m.vert(x, math.cos(t) * (1.8 + grow), 0.75 + math.sin(t) * (2.45 + grow), 0.5 + math.sin(t) * 0.5) for t in (2 * math.pi * k / 16 for k in range(16))])
    m.skin(rings, "steel")
    for k in range(8):
        t = 2 * math.pi * (k + 0.5) / 8
        s, d = math.cos(t) * 1.2, 0.75 + math.sin(t) * 1.65
        for x in (-0.41, -0.63):
            m.tube([(x - 0.02, s, d, 0.24), (x + 0.02, s, d, 0.24)], "black", 6)
    m.tube([(-0.45, 0, 3.05, 0.17), (-0.6, 0, 3.35, 0.16), (-2.6, 0, 3.55, 0.15), (-4.1, 0, 3.5, 0.15), (-4.8, 0, 3.05, 0.15), (-5.15, 0, 2.2, 0.15), (-5.3, 0, 1.45, 0.16)], "steel", 5)
    return m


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
        (-2.7, 1.7, 3.7), (-4.4, 1.95, 3.75), (-6.6, 2.5, 4.0), (-8.3, 3.2, 4.7), (-8.9, 3.5, 4.6), (-9.3, 3.7, 4.0)):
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


ITEMS = {name: (lambda name=name: gun(name)) for name in GUNS} | {
    "side_bayonet": socket_bayonet,
    "side_sword_bayonet": sword_bayonet,
    "side_sabre": light_sabre,
    "side_heavy_sword": heavy_sword,
    "eq_boots": boots,
    "eq_cartridge_box": cartridge_box,
    "eq_drill_book": drill_book,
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
