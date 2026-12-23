"""
Hat models for the dyeable soldier (Blender, Z up, the man faces -Y, in studs). Our own designs.

Origin: the top of the head, which is a rounded block about 1.2 studs wide; the brow is at z = -0.3.
Each hat is built from pieces keyed by what colours them, so each piece can be its own MeshPart and
take its own dye in the game: felt (the hat itself), cord (cords and lace), plume, facing, coat. Brass,
leather, fur and white stay as they are.

    from hats import HATS, build_hat      # HATS: name -> (label, function)
"""

import math
import random

import bpy  # noqa: I001 (bpy must load before bmesh)
import bmesh
import build_kit
from build_kit import Builder, R, S, T, box, srgb
from mathutils import Matrix, Vector

FRONT = -math.pi / 2
# Every model is built twice from the same code: in full, and (LOW) as the light mesh the game uses.
# build_game.py paints what the light one leaves out onto its texture.
LOW = False
COLOURS = {  # colour, roughness, metal, bump strength, bump scale
    "felt": ((34, 34, 37), 0.85, 0, 0.12, 60),
    "leather": ((16, 16, 17), 0.32, 0, 0.05, 40),
    "brass": ((212, 160, 62), 0.3, 1, 0.05, 25),
    "cord": ((236, 234, 226), 0.9, 0, 0.0, 1),
    "plume": ((38, 88, 56), 0.95, 0, 0.5, 40),
    "facing": ((38, 88, 60), 0.9, 0, 0.12, 60),
    "coat": ((176, 34, 38), 0.9, 0, 0.12, 60),
    "white": ((232, 230, 222), 0.9, 0, 0.0, 1),
    "fur": ((26, 23, 22), 0.8, 0, 0.8, 28),
    "steel": ((186, 190, 198), 0.24, 1, 0.03, 30),
    "hide": ((74, 44, 28), 0.75, 0, 0.5, 45),
    "blanket": ((92, 84, 88), 0.95, 0, 0.5, 35),
    "tartan": ((168, 34, 36), 0.9, 0, 0.1, 60),
    "tartan_2": ((36, 84, 56), 0.9, 0, 0.1, 60),
    "strap": ((236, 234, 226), 0.7, 0, 0.05, 60),
    "sash_under": ((38, 88, 60), 0.8, 0, 0.1, 60),
    "coat_left": ((176, 34, 38), 0.9, 0, 0.12, 60),
    "coat_right": ((176, 34, 38), 0.9, 0, 0.12, 60),
    "sash": ((222, 176, 58), 0.8, 0, 0.1, 60),
}


def materials():
    out = {}
    for k, (c, rough, metal, bump, scale) in COLOURS.items():
        m = bpy.data.materials.new("hat_" + k)
        m.use_nodes = True
        nt = m.node_tree
        b = nt.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*srgb(c), 1)
        b.inputs["Roughness"].default_value = rough
        b.inputs["Metallic"].default_value = metal
        if bump:
            n, h = nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeBump")
            n.inputs["Scale"].default_value = scale
            h.inputs["Strength"].default_value = bump
            h.inputs["Distance"].default_value = 0.02
            tc = nt.nodes.new("ShaderNodeTexCoord")
            nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
            nt.links.new(n.outputs["Fac"], h.inputs["Height"])
            nt.links.new(h.outputs["Normal"], b.inputs["Normal"])
        out[k] = m
    return out


# ---- shapes
def few(n, least, share=0.45):
    return max(least, round(n * share)) if LOW else n


def cyl(bm, r1, r2, h, seg=16):
    build_kit.cyl(bm, r1, r2, h, few(seg, 5, 0.5))


def sphere(bm, r, u=10, v=6):
    build_kit.sphere(bm, r, few(u, 6, 0.55), few(v, 4, 0.55))


def tube(bm, pts, r, seg=6):
    pts = [Vector(p) for p in pts]
    if not LOW:
        return build_kit.tube(bm, pts, r, seg)
    if r < 0.016:
        return None  # painted on
    # drop points where the line is nearly straight, then sweep one joined tube, three or four sided
    keep, turn = [0], 0.0
    for i in range(1, len(pts) - 1):
        a, b = pts[i] - pts[i - 1], pts[i + 1] - pts[i]
        turn += a.angle(b, 0.0)
        if turn > 0.3:
            keep.append(i)
            turn = 0.0
    P = [pts[i] for i in keep + [len(pts) - 1]]
    n = 4 if r > 0.034 else 3
    shut = (P[0] - P[-1]).length < 1e-3 and len(P) > 3
    if shut:
        P.pop()
    rows = []
    for i, p in enumerate(P):
        d = (P[(i + 1) % len(P)] - P[i - 1]) if shut else (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)])
        d.normalize()
        ref = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        x = d.cross(ref).normalized()
        y = d.cross(x)
        rows.append([bm.verts.new(p + (x * math.cos(2 * math.pi * k / n + 0.78) + y * math.sin(2 * math.pi * k / n + 0.78)) * r * 1.12) for k in range(n)])
    pairs = list(zip(rows, rows[1:])) + ([(rows[-1], rows[0])] if shut else [])
    for lo, hi in pairs:
        for k in range(n):
            bm.faces.new((lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]))
    return None


def on_ring(a, rx, ry=None, n=5.0, dy=0.0):
    """The point at angle a on a rounded square (n = 2 is an oval, 6 nearly the block head)."""
    ry = ry or rx
    c, s = math.cos(a), math.sin(a)
    k = 1 / (abs(c / rx) ** n + abs(s / ry) ** n) ** (1 / n)
    return k * c, k * s + dy


def surface(bm, fn, nu, nv, closed=False):
    """A sheet through fn(u, v) for u, v in 0..1; closed joins the two u ends."""
    if LOW:
        nu, nv = (nu if nu <= 4 else few(nu, 4)), (nv if nv <= 2 else few(nv, 2, 0.4))
    rows = [[bm.verts.new(fn(i / nu, j / nv)) for i in range(nu if closed else nu + 1)] for j in range(nv + 1)]
    for lo, hi in zip(rows, rows[1:]):
        for i in range(nu):
            q = (lo[i], lo[(i + 1) % len(lo)], hi[(i + 1) % len(lo)], hi[i])
            bm.faces.new(q)
    return rows


def solid(bm, fn, nu, nv, thick, closed=False):
    """surface() given a thickness along its normals."""
    surface(bm, fn, nu, nv, closed)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.solidify(bm, geom=list(bm.faces), thickness=thick)


def body(bm, rings, seg=36, cap=True):
    """A closed hat body: rings of (z, rx, ry, dy, n)."""
    if LOW:
        seg = few(seg, 8)
        if len(rings) > 5:
            rings = rings[:1] + rings[1:-1:2] + rings[-1:]
        # fewer sides cut the corners, where the block head would poke through
        rings = [(z, rx + 0.022 * (rx > 0.6 and z < 0.2), ry + 0.022 * (ry > 0.6 and z < 0.2), dy, n) for z, rx, ry, dy, n in rings]
    prev = None
    for z, rx, ry, dy, n in rings:
        ring = [bm.verts.new((*on_ring(2 * math.pi * i / seg, rx, ry, n, dy), z)) for i in range(seg)]
        if prev:
            for i in range(seg):
                bm.faces.new((prev[i], prev[(i + 1) % seg], ring[(i + 1) % seg], ring[i]))
        prev = ring
    if cap:
        bm.faces.new(prev)


def band(bm, z0, z1, rx, ry=None, dy=0.0, n=5.0, out=0.03, seg=36):
    ry = ry or rx
    body(bm, [(z0, rx, ry, dy, n), (z0, rx + out, ry + out, dy, n), (z1, rx + out, ry + out, dy, n), (z1, rx, ry, dy, n)], seg, cap=False)


def peak(bm, rx=0.68, length=0.36, drop=0.11, z=-0.23, y0=-0.52, thick=0.045):
    """A curved peak sloping down over the brow."""
    def fn(u, v):
        a = math.radians(-86 + 172 * u)
        reach = math.cos(a) ** 0.75
        return (rx * math.sin(a) * (1 + 0.05 * v), y0 - 0.14 * reach - length * v * reach,
                z - drop * v ** 1.3 - 0.05 * (1 - reach) * v)
    solid(bm, fn, 18, 5, thick)


def braid(b, key, pts, r):
    """Two strands twisted round each other along pts."""
    if LOW:
        b.add(key, tube, pts=pts, r=max(r * 0.95, 0.035))
        return
    P = [Vector(p) for p in pts]
    for phase in (0, math.pi):
        out, run = [], 0.0
        for i, (p, q) in enumerate(zip(P, P[1:])):
            d = q - p
            steps = max(2, int(d.length / (r * 1.1)))
            side = d.normalized().cross(Vector((0, 0.3, 1))).normalized()
            up = d.normalized().cross(side)
            for k in range(steps + (i == len(P) - 2)):
                t = run + d.length * k / steps
                w = phase + t / (r * 1.5)
                out.append(p + d * k / steps + (side * math.cos(w) + up * math.sin(w)) * r * 0.55)
            run += d.length
        b.add(key, tube, pts=out, r=r * 0.62, seg=5)


def tassel(b, key, at, length=0.26, r=0.075):
    x, y, z = at
    b.add(key, sphere, T(x, y, z), r=r * 0.85, u=8, v=6)
    b.add(key, cyl, T(x, y, z - r - length / 2), r1=r * 1.15, r2=r * 0.6, h=length, seg=9)
    b.add(key, cyl, T(x, y, z - r), r1=r * 0.8, r2=r * 0.8, h=0.03, seg=9)


def cockade(b, at, m=Matrix.Identity(4), r=0.15):
    """White, facings, brass button: turned to face the front."""
    base = T(*at) @ m @ R("X", 90)
    b.add("white", cyl, base, r1=r, r2=r * 0.92, h=0.05, seg=20)
    b.add("facing", cyl, base @ T(0, 0, 0.02), r1=r * 0.68, r2=r * 0.6, h=0.05, seg=18)
    b.add("brass", sphere, base @ T(0, 0, 0.045) @ S(1, 1, 0.5), r=r * 0.26, u=10, v=6)


TUFTS = []  # (corner, outward) of every tuft on the light model: build_game.py turns them to face out


def tuft(bm, corners, outward):
    """One small flat face of fur, feather or hair."""
    bm.faces.new([bm.verts.new(c) for c in corners])
    if LOW:
        TUFTS.extend((Vector(c), Vector(outward).normalized()) for c in corners)


def feather(b, base, height, width, lean=(0, 0, 0), seed=1, key="plume", barbs=170):
    """An upright plume: a soft core and many barbs combed upwards."""
    rnd = random.Random(seed)
    if LOW:
        barbs = barbs // 3
    else:
        barbs *= 5
    x, y, z = base
    lx, ly, _ = lean

    def spine(t):
        return Vector((x + lx * t * t, y + ly * t * t, z + height * t))

    def wide(t):
        return width * (0.45 + 0.75 * math.sin(math.pi * min(1, t * 0.8 + 0.12))) * (1 if t < 0.85 else 1 - (t - 0.85) * 3.2)

    def core(bm):
        def fn(u, v):
            a = 2 * math.pi * u
            w = wide(v) * ((0.98 + 0.07 * math.sin(3 * a + 11 * v)) if LOW else 0.78)
            p = spine(v)
            return (p.x + w * math.cos(a), p.y + w * math.sin(a), p.z)
        surface(bm, fn, 12 if LOW else 16, 10 if LOW else 14, closed=True)
        bmesh.ops.holes_fill(bm, edges=bm.edges)
    b.add(key, core)

    def fluff(bm):
        for _ in range(barbs):
            t, a = rnd.random() ** 0.9 * 0.97, rnd.random() * 2 * math.pi
            p, w = spine(t), wide(t)
            o = Vector((math.cos(a), math.sin(a), 0))
            if LOW:  # small and lying close, so the outline is feathery, not spiked
                root = p + o * w * 0.88
                tip = p + o * w * rnd.uniform(1.12, 1.30) + Vector((lx, ly, height)) * rnd.uniform(0.07, 0.11)
                s = o.cross(Vector((0, 0, 1))) * width * 0.26
                tuft(bm, (root - s, root + s, tip), o)
                continue
            root = p + o * w * 0.70
            tip = p + o * w * rnd.uniform(0.92, 1.15) + Vector((lx, ly, height)) * rnd.uniform(0.05, 0.11)
            s = o.cross(Vector((0, 0, 1))) * width * 0.07
            mid = (root + tip) / 2 + o * width * 0.08
            r1, r2, m1, m2, e = (bm.verts.new(v) for v in (root - s * 0.6, root + s * 0.6, mid - s, mid + s, tip))
            bm.faces.new((r1, r2, m2, m1))
            bm.faces.new((m1, m2, e))
    b.add(key, fluff)


def hairs(b, key, points, seed, length, width, down=0.8, spread=0.35):
    """Tufts of fur at (position, outward) points, lying down the way fur does."""
    rnd = random.Random(seed)
    if LOW:  # fewer, broader tufts: enough to break the outline
        points, width, spread = points[::4], width * 1.9, spread * 0.6

    def fn(bm):
        for p, o in points:
            p, o = Vector(p), Vector(o).normalized()
            side = o.cross(Vector((0, 0, 1)))
            side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
            hang = (o * o.z - Vector((0, 0, 1))).normalized()  # down the slope of the hide
            d = (o * rnd.uniform(0.35, 0.6) * (0.55 if LOW else 1) + hang * down + side * rnd.uniform(-spread, spread)).normalized()
            L, w = length * rnd.uniform(0.7, 1.3), width * rnd.uniform(0.7, 1.2)
            s = d.cross(o).normalized() * w
            a, c = p - s - o * 0.03, p + s - o * 0.03
            m = p + d * L * 0.5 + o * L * 0.16
            e = p + d * L
            if LOW:
                tuft(bm, (a + o * 0.03, c + o * 0.03, e + o * 0.05), o)
                continue
            v = [bm.verts.new(q) for q in (a, c, m, e)]
            bm.faces.new((v[0], v[1], v[2]))
            bm.faces.new((v[0], v[2], v[3]))
            bm.faces.new((v[2], v[1], v[3]))
    b.add(key, fn)


def plate_shape(bm, outline, thick=0.05):
    """A flat plate in the XZ plane, front towards -Y, with a bevelled edge."""
    c = Vector((sum(x for x, _ in outline) / len(outline), 0, sum(z for _, z in outline) / len(outline)))
    back = [bm.verts.new((x, 0, z)) for x, z in outline]
    front = [bm.verts.new(c + (Vector((x, 0, z)) - c) * 0.9 + Vector((0, -thick, 0))) for x, z in outline]
    n = len(outline)
    for i in range(n):
        bm.faces.new((back[i], back[(i + 1) % n], front[(i + 1) % n], front[i]))
    bm.faces.new(front)


def star(rays, r1, r2):
    return [((r1 if i % 2 == 0 else r2) * math.sin(math.pi * i / rays), (r1 if i % 2 == 0 else r2) * math.cos(math.pi * i / rays))
            for i in range(rays * 2)]


def grenade(b, m, size=1.0, key="brass"):
    """Our regiment badge: a flaming grenade in relief."""
    if LOW:  # its outline as one raised plate; the relief is painted on
        out = [(0, -0.19), (0.085, -0.155), (0.11, -0.08), (0.05, 0.02), (0.135, 0.10), (0.175, 0.15), (0.085, 0.15), (0.115, 0.235),
               (0.035, 0.19), (0, 0.29), (-0.035, 0.19), (-0.115, 0.235), (-0.085, 0.15), (-0.175, 0.15), (-0.135, 0.10), (-0.05, 0.02), (-0.11, -0.08), (-0.085, -0.155)]
        b.add(key, plate_shape, m, outline=[(x * size, z * size) for x, z in out], thick=0.055 * size)
        return
    b.add(key, sphere, m @ T(0, -0.02, -0.08 * size) @ S(1, 0.55, 1), r=0.11 * size, u=14, v=8)
    b.add(key, cyl, m @ T(0, -0.02, 0.04 * size), r1=0.05 * size, r2=0.06 * size, h=0.05 * size, seg=10)
    for x, h, tilt in ((0, 0.24, 0), (-0.05, 0.19, -20), (0.05, 0.19, 20), (-0.085, 0.13, -42), (0.085, 0.13, 42)):
        b.add(key, sphere, m @ T(x * size, -0.02, 0.05 * size) @ R("Y", tilt) @ T(0, 0, h * size / 2) @ S(0.032 * size, 0.03 * size, h * size / 2), r=1, u=8, v=6)


def scales(b, x=0.655, z=-0.2, y=-0.1, z1=-1.08, y1=-0.5, xin=0.42):
    """Brass chin scales down both cheeks to a strap under the chin."""
    if LOW:
        for d in (-1, 1):  # one strip a side, the scales painted on
            b.add("brass", solid, fn=lambda u, v, d=d: (d * (x + 0.03 - (x - 0.63) * v), y + (y1 - y) * v + (u - 0.5) * (0.19 - 0.05 * v), z + (z1 - z) * v - (u - 0.5) * 0.07), nu=1, nv=2, thick=0.03)
            b.add("brass", cyl, T(d * (x + 0.02), y, z + 0.03) @ R("Y", 90), r1=0.12, r2=0.1, h=0.08, seg=16)
        b.add("leather", tube, pts=[(-0.62, y1, z1), (-0.45, -0.52, -1.24), (0.45, -0.52, -1.24), (0.62, y1, z1)], r=0.025)
        return
    for d in (-1, 1):
        n = 9
        for i in range(n):
            t = i / (n - 1)
            px = d * (x - (x - 0.63) * t)
            b.add("brass", cyl, T(px, y + (y1 - y) * t, z + (z1 - z) * t) @ R("X", -24) @ R("Y", 90) @ S(1, 1.1 - 0.35 * t, 1),
                  r1=0.095, r2=0.08, h=0.04, seg=12)
        b.add("brass", cyl, T(d * (x + 0.01), y, z + 0.03) @ R("Y", 90), r1=0.12, r2=0.1, h=0.07, seg=16)
    b.add("leather", tube, pts=[(-0.62, y1, z1), (-0.45, -0.52, -1.24), (0.45, -0.52, -1.24), (0.62, y1, z1)], r=0.025)


def swag(b, r_at, z0, dip, key="cord", r=0.036):
    """Cords hung in a curve across the front, tassels on the man's right (the viewer's left)."""
    pts = []
    for i in range(23):
        t = i / 22
        z = z0 - dip * math.sin(math.pi * t) ** 0.9
        rx, ry, dy, n = r_at(z)
        pts.append((*on_ring(math.pi + math.pi * t, rx + 0.035, ry + 0.035, n, dy), z))
    braid(b, key, pts, r)
    pts = []
    for i in range(15):  # and a shallow one behind
        t = i / 14
        z = z0 - 0.35 * dip * math.sin(math.pi * t)
        rx, ry, dy, n = r_at(z)
        pts.append((*on_ring(math.pi * t, rx + 0.035, ry + 0.035, n, dy), z))
    braid(b, key, pts, r)
    rx, ry, dy, n = r_at(z0)
    for k, y in enumerate((-0.06, 0.12)):
        x = -(rx + 0.07)
        b.add(key, tube, pts=[(x, y, z0), (x - 0.02, y, z0 - 0.4 - 0.14 * k)], r=0.022)
        tassel(b, key, (x - 0.02, y, z0 - 0.42 - 0.14 * k))


# ---- the hats
def shako_flared(b):
    top = 0.86

    def at(z):
        t = max(0, min(1, (z + 0.3) / (top + 0.3)))
        r = 0.655 + 0.15 * t ** 1.6
        return r, r, 0.02 * t, 5.5 - 2 * t
    zs = [-0.3 + (top + 0.3) * i / 8 for i in range(9)]
    b.add("felt", body, rings=[(z, *at(z)) for z in zs] + [(top - 0.03, at(top)[0] - 0.05, at(top)[1] - 0.05, 0.02, 3.5)])
    b.add("leather", band, z0=-0.3, z1=-0.17, rx=0.655, n=5.5)
    b.add("leather", band, z0=top - 0.13, z1=top + 0.01, rx=0.795, dy=0.02, n=3.5)
    b.add("leather", peak)
    b.add("brass", plate_shape, T(0, -0.70, 0.13) @ R("X", 5), outline=[(0, 0.29), (0.23, 0), (0, -0.29), (-0.23, 0)])
    grenade(b, T(0, -0.75, 0.10) @ R("X", 5), 0.85)
    cockade(b, (0, -0.815, 0.66), r=0.14)
    b.add("plume", sphere, T(0, -0.72, 1.03) @ S(0.16, 0.16, 0.2), r=1.0, u=14, v=10)
    swag(b, at, 0.62, 0.72)


def shako_straight(b):
    top = 1.12

    def at(z):
        t = max(0, min(1, (z + 0.3) / (top + 0.3)))
        r = 0.655 + 0.01 * t
        return r, r, 0.03 * t, 5.5 - 2.6 * t
    b.add("felt", body, rings=[(-0.3 + (top + 0.3) * i / 8, *at(-0.3 + (top + 0.3) * i / 8)) for i in range(9)]
          + [(top - 0.03, 0.60, 0.60, 0.03, 2.9)])
    b.add("leather", band, z0=-0.3, z1=-0.18, rx=0.655, n=5.5)
    b.add("leather", band, z0=top - 0.07, z1=top + 0.01, rx=0.665, dy=0.03, n=2.9)
    b.add("leather", peak, length=0.32, drop=0.09)
    b.add("brass", plate_shape, T(0, -0.665, 0.22), outline=star(16, 0.33, 0.24))
    grenade(b, T(0, -0.71, 0.19), 1.0)
    cockade(b, (0, -0.665, 0.86), r=0.16)
    b.add("cord", tube, pts=[(-0.03, -0.70, 0.84), (-0.03, -0.70, 0.55), (0.03, -0.70, 0.55), (0.03, -0.70, 0.84)], r=0.022)
    feather(b, (0, -0.58, 1.08), 0.62, 0.115, seed=4)


def shako_scooped(b):
    def top(a):
        return 0.84 + 0.2 * abs(math.cos(a)) ** 1.5 + 0.03 * math.sin(a)

    def at(z):
        t = max(0, min(1, (z + 0.3) / 1.2))
        r = 0.655 + 0.2 * t ** 1.4 + (0.03 * (1 - t) if LOW else 0)
        return r, r * (1 - 0.05 * t), 0.03 * t, 5.5 - 2.4 * t

    def wall(u, v):
        a = 2 * math.pi * u
        z = -0.3 + (top(a) + 0.3) * v
        return (*on_ring(a, *(at(z)[i] for i in (0, 1, 3)), at(z)[2]), z)
    b.add("felt", surface, fn=wall, nu=54 if LOW else 40, nv=8, closed=True)

    def crown(u, v):  # sinks towards the middle
        a = 2 * math.pi * u
        rx, ry, dy, n = at(top(a))
        x, y = on_ring(a, rx, ry, n, dy)
        k = 1 - v * 0.98
        return x * k, y * k, 0.70 + (top(a) - 0.70) * k ** 2
    b.add("leather", surface, fn=crown, nu=40, nv=5, closed=True)

    def rim(u, v):
        a = 2 * math.pi * u
        z = top(a) - 0.09 + 0.10 * v
        rx, ry, dy, n = at(z)
        return (*on_ring(a, rx + 0.02, ry + 0.02, n, dy), z)
    b.add("leather", solid, fn=rim, nu=40, nv=1, thick=0.02, closed=True)
    b.add("leather", band, z0=-0.3, z1=-0.17, rx=0.655, n=5.5)
    b.add("leather", peak)
    shield = [(-0.21, 0.23), (0, 0.28), (0.21, 0.23), (0.2, -0.02), (0.12, -0.19), (0, -0.28), (-0.12, -0.19), (-0.2, -0.02)]
    b.add("brass", plate_shape, T(0, -0.715, 0.17) @ R("X", 7), outline=shield)
    grenade(b, T(0, -0.765, 0.15) @ R("X", 7), 0.95)
    b.add("plume", sphere, T(0, -0.78, 0.80) @ S(0.12, 0.09, 0.15), r=1, u=12, v=8)
    feather(b, (0, -0.72, 0.9), 1.25, 0.085, seed=8, barbs=210)
    swag(b, at, 0.66, 0.66)
    scales(b)


def fur_body(b, prof, seed, n_tufts, length=0.26, key="fur", hang=0.8, bald=None):
    """prof: rings (z, rx, ry, dy, n) of a furry shape, core and tufts."""
    if key == "fur":
        b.add(key, body, rings=prof)
    rnd = random.Random(seed)
    pts = []
    zs = [p[0] for p in prof]
    for _ in range(n_tufts):
        z = zs[0] + (zs[-1] - zs[0]) * (rnd.random() ** 0.85 if rnd.random() < 0.72 else rnd.uniform(0.86, 1))
        i = max(j for j in range(len(zs) - 1) if zs[j] <= z + 1e-9)
        t = (z - zs[i]) / (zs[i + 1] - zs[i])
        rx, ry, dy, n = (prof[i][k] * (1 - t) + prof[i + 1][k] * t for k in (1, 2, 3, 4))
        a = rnd.random() * 2 * math.pi
        x, y = on_ring(a, rx, ry, n, dy)
        if bald and abs(x) < bald[0] and y < 0 and z < bald[1] or (y < 0 and abs(x) < 0.62 and z < -0.12):
            continue
        up = 3.0 * max(0, (z - zs[-4]) / (zs[-1] - zs[-4])) ** 1.5
        pts.append(((x, y, z), (x, y - dy, up)))
    hairs(b, key, pts, seed, length, 0.032, down=hang)


def bearskin(b):
    prof = [(-0.32, 0.69, 0.69, 0, 5), (-0.1, 0.76, 0.75, 0, 4), (0.4, 0.84, 0.81, 0.01, 3.2), (0.9, 0.84, 0.80, 0.03, 2.8),
            (1.2, 0.74, 0.70, 0.04, 2.5), (1.36, 0.54, 0.50, 0.05, 2.3), (1.43, 0.25, 0.22, 0.05, 2)]
    fur_body(b, prof, 3, 2900, bald=(0.40, 0.42))
    b.add("facing", cyl, T(0, 0.10, 1.45) @ R("X", -6), r1=0.36, r2=0.33, h=0.07, seg=28)
    b.add("cord", tube, pts=[(0.35 * math.cos(math.pi * i / 16), 0.10 + 0.35 * math.sin(math.pi * i / 16), 1.47 - 0.035 * math.sin(math.pi * i / 16)) for i in range(33)], r=0.024)
    grenade(b, T(0, 0.08, 1.49) @ R("X", -96), 1.3, "cord")
    outline = [(-0.36, -0.2), (0.36, -0.2), (0.40, 0.0), (0.30, 0.16), (0.23, 0.36), (0.09, 0.46), (0, 0.55), (-0.09, 0.46), (-0.23, 0.36), (-0.30, 0.16), (-0.40, 0.0)]
    b.add("brass", plate_shape, T(0, -0.85, 0.02) @ R("X", 5), outline=outline, thick=0.06)
    grenade(b, T(0, -0.915, 0.13) @ R("X", 5), 1.5)
    # cord from high on his right to low on his left, tassels on the right
    pts = []
    for i in range(19):
        t = i / 18
        x, y = on_ring(math.pi + math.pi * t, 0.93, 0.92, 3)
        pts.append((x, y, 0.95 - 1.0 * t + 0.02 * math.sin(math.pi * t)))
    braid(b, "cord", pts, 0.045)
    for k, y in enumerate((-0.1, 0.1)):
        b.add("cord", tube, pts=[(-0.94, y, 0.95), (-0.98, y, 0.4 - 0.18 * k)], r=0.025)
        tassel(b, "cord", (-0.98, y, 0.38 - 0.18 * k), 0.28, 0.085)
    feather(b, (0.88, -0.1, 0.45), 1.45, 0.17, lean=(-0.12, 0.05, 0), seed=5, barbs=260)
    cockade(b, (0.93, -0.12, 0.42), R("Z", 80), r=0.16)


def grenadier(b):
    H = 1.62

    def height(x):  # the plate's outline: straight sides, shoulders, then a point
        t = abs(x)
        return -0.3 + (H + 0.3) * (1 - t ** 2.3) ** 0.62

    def front(u, v):
        s = -1 + 2 * u
        a = FRONT + s * math.radians(88)
        z = -0.3 + (height(s) + 0.3) * v
        t = (z + 0.3) / (H + 0.3)
        r = 0.67 - 0.02 * t
        x, y = on_ring(a, r, r, 5 - 2.4 * t)
        lean = 0.36 * t ** 1.8  # leans back towards the tip
        return x * (1 - 0.35 * t ** 2.4), y + lean, z
    b.add("brass", solid, fn=front, nu=30, nv=16, thick=0.04)

    def back(u, v):  # the cloth bag, rising to the tip
        a = -math.radians(4) + math.radians(188) * u
        t = v
        x, y = on_ring(a, 0.65 * (1 - t ** 2.1) + 0.02, 0.65 * (1 - t ** 2.1) + 0.02, 5 - 3 * t)
        return x, y + 0.02 - 0.24 * t ** 3, -0.3 + (H + 0.27) * t
    b.add("coat", surface, fn=back, nu=24, nv=14)
    b.add("facing", solid, fn=lambda u, v: (*on_ring(math.radians(-6 + 192 * u), 0.725, 0.725, 5), -0.3 + 0.36 * v), nu=24, nv=1, thick=0.03)
    for v0 in (0.06,):
        braid(b, "cord", [(*on_ring(math.radians(-4 + 188 * i / 20), 0.735, 0.735, 5), v0) for i in range(21)], 0.026)
    for deg in (22, 90, 158):
        x, y = on_ring(math.radians(deg), 0.75, 0.75, 5)
        grenade(b, T(x, y, -0.13) @ R("Z", deg + 90), 0.85)
    for a0 in (45, 90, 135):  # piped seams up the bag
        u = (a0 + 4) / 188
        b.add("cord", tube, pts=[Vector(back(u, 0.2 + 0.78 * i / 12)) * 1.012 for i in range(13)], r=0.018)
    # the plate's raised rim and relief
    rim = [Vector(front(i / 40, 0.985)) + Vector((0, -0.03, 0)) for i in range(41)]
    b.add("brass", tube, pts=rim, r=0.035)
    fz = [Vector(front(u / 24, 0)) for u in range(25)]
    b.add("brass", tube, pts=[p * 1.02 + Vector((0, 0, 0.03)) for p in fz], r=0.03)
    b.add("brass", tube, pts=[(*on_ring(math.radians(-178 + 176 * i / 20), 0.70, 0.70, 4.8), 0.0) for i in range(21)], r=0.022)

    def at(z):  # just in front of the middle of the plate at height z
        v = (z + 0.3) / (H + 0.3)
        return front(0.5, v)[1] - 0.045
    grenade(b, T(0, at(0.48), 0.45) @ R("X", -8), 2.3)
    for d in (-1, 1):  # laurel branches either side
        for i in range(0 if LOW else 8):
            t = i / 7
            ang = math.radians(-80 + 118 * t)
            x, z = 0.40 * math.cos(ang), 0.52 + 0.42 * math.sin(ang)
            y = min(at(z), front(0.5 + 0.5 * min(0.95, abs(x) / 0.62), (z + 0.3) / (height(min(0.95, abs(x) / 0.62)) + 0.3))[1] - 0.04)
            b.add("brass", sphere, T(d * x, y, z) @ R("Y", d * (-60 + 100 * t)) @ S(0.04, 0.03, 0.095), r=1, u=8, v=6)
    for i in range(0 if LOW else 9):  # studs along the lower band
        x, y = on_ring(math.radians(-162 + 144 * i / 8), 0.70, 0.70, 4.9)
        b.add("brass", sphere, T(x, y, -0.13), r=0.04, u=8, v=6)
    tip = Vector(front(0.5, 1))
    b.add("plume", sphere, T(tip.x, tip.y - 0.02, tip.z + 0.12), r=0.17, u=14, v=10)
    rnd = random.Random(2)
    pts = []
    for _ in range(130):
        o = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 1))).normalized()
        pts.append((tip + Vector((0, -0.02, 0.12)) + o * 0.155, o))
    hairs(b, "plume", pts, 2, 0.08, 0.02, down=0.1, spread=0.5)


def lace_edge(b, pts, w=0.05, key="cord"):
    b.add(key, tube, pts=pts, r=w)


def bicorne(b):
    b.add("felt", body, rings=[(-0.3, 0.66, 0.66, 0, 5), (0.1, 0.66, 0.62, 0, 4), (0.42, 0.55, 0.42, 0, 2.6), (0.56, 0.2, 0.15, 0, 2)])
    W2, H2 = 1.55, 0.92

    def top(s):
        return -0.22 + (H2 + 0.22) * (1 - abs(s) ** 2.1) ** 0.62 * (1 - 0.10 * abs(s)) - 0.10 * abs(s) ** 6

    def leaf(d):
        def fn(u, v):
            s = -1 + 2 * u
            low = -0.32 + 0.02 * abs(s) - 0.02 * abs(s) ** 3
            z = low + (top(s) - low) * v
            pinch = max(0, 1 - abs(s) ** 2.4)  # the two leaves meet at the points
            bow = 0.71 * pinch ** 0.55 * (1 - 0.42 * v ** 1.6)
            return W2 * s, d * (bow + 0.035), z
        return fn
    for d in (-1, 1):
        f = leaf(d)
        b.add("felt", solid, fn=f, nu=36, nv=10, thick=0.04)
        lace_edge(b, [Vector(f(i / 48, 1)) for i in range(49)], 0.045)
        b.add("cord", tube, pts=[Vector(f(i / 48, 0.9)) + Vector((0, d * 0.03, 0)) for i in range(4, 45)], r=0.014)
    f = leaf(-1)
    x = 0.3
    y = f(0.5 + x / W2 / 2, 0.6)[1]
    cockade(b, (x, y - 0.04, 0.60), R("X", 12), r=0.19)
    lo = Vector(f(0.5 + 0.36 / W2 / 2, 0.22))
    for dx in (-0.035, 0.035):
        b.add("cord", tube, pts=[(x + dx, y - 0.09, 0.56), (lo.x + dx, lo.y - 0.05, lo.z)], r=0.03)
    b.add("brass", sphere, T(lo.x, lo.y - 0.06, lo.z) @ S(1, 0.6, 1), r=0.07, u=12, v=8)
    for d in (-1, 1):
        for a in (-18, 8):
            b.add("cord", cyl, T(d * (W2 + 0.06), 0, -0.25) @ R("Y", d * (105 + a)) @ T(0, 0, 0.08), r1=0.035, r2=0.06, h=0.2, seg=8)
    feather(b, (x, y + 0.1, 0.78), 1.15, 0.14, lean=(0.1, 0.1, 0), seed=6, barbs=220)


def tricorne(b):
    b.add("felt", body, rings=[(-0.3, 0.655, 0.655, 0, 5), (0.05, 0.66, 0.66, 0, 4), (0.3, 0.6, 0.6, 0, 3), (0.42, 0.42, 0.42, 0, 2.4), (0.46, 0.15, 0.15, 0, 2)])

    def corner(a):  # 1 at the three points (front, back left, back right), 0 between them
        return (0.5 + 0.5 * math.cos(3 * (a - FRONT))) ** 1.7

    def brim(u, v):
        a = 2 * math.pi * u
        c = corner(a)
        reach, rise = 0.80 + 0.62 * c, 0.76 - 0.60 * c
        x0, y0 = on_ring(a, 0.66, 0.66, 5)
        x1, y1 = reach * math.cos(a), reach * math.sin(a)
        if math.hypot(x1, y1) < math.hypot(x0, y0) + 0.09:
            k = (math.hypot(x0, y0) + 0.09) / math.hypot(x0, y0)
            x1, y1 = x0 * k, y0 * k
        t = min(1, v / 0.35)
        out = math.sin(t * math.pi / 2)
        w = max(0, (v - 0.12) / 0.88)
        z = -0.29 + 0.05 * c * v + rise * w ** 1.15
        flare = 1 + 0.05 * w * (1 - c)
        return (x0 + (x1 - x0) * out) * flare, (y0 + (y1 - y0) * out) * flare, z
    b.add("felt", solid, fn=brim, nu=72, nv=12, thick=0.035, closed=True)
    lace_edge(b, [Vector(brim(i / 96, 1)) for i in range(97)], 0.042)
    # cockade and loop on his left front, plume behind it
    u = ((math.radians(-38)) / (2 * math.pi)) % 1
    p, q = Vector(brim(u, 0.86)), Vector(brim(u, 0.4))
    o = Vector((math.cos(math.radians(-38)), math.sin(math.radians(-38)), 0))
    cockade(b, p + o * 0.05, R("Z", 52), r=0.17)
    b.add("cord", tube, pts=[p + o * 0.09, q + o * 0.07], r=0.035)
    b.add("brass", sphere, T(*(q + o * 0.08)), r=0.06, u=10, v=8)
    feather(b, tuple(p - o * 0.12), 0.85, 0.12, lean=(0.05, 0.12, 0), seed=9, barbs=170)


def dome(top=0.52, r=0.69, dy=0.02):
    out = [(-0.3, r, r, 0, 5)]
    for i in range(1, 9):
        a = math.pi / 2 * i / 8.4
        out.append((-0.1 + (top + 0.1) * math.sin(a), r * math.cos(a) ** 0.75, r * math.cos(a) ** 0.75, dy, 5 - 2.8 * i / 8))
    return out


def along(points, t):
    """A smooth curve through points at t in 0..1."""
    k = min(len(points) - 2, int(t * (len(points) - 1)))
    w = t * (len(points) - 1) - k
    p0, p1, p2, p3 = (Vector(points[max(0, min(len(points) - 1, k + j))]) for j in (-1, 0, 1, 2))
    return 0.5 * (2 * p1 + (p2 - p0) * w + (2 * p0 - 5 * p1 + 4 * p2 - p3) * w * w + (3 * p1 - p0 - 3 * p2 + p3) * w ** 3)


def dragoon_helmet(b):
    """Brass skull and tall forward comb, black fur turban running into the peak, brush, plume and mane."""
    rnd = random.Random(12)
    b.add("brass", body, rings=[(z, rx - 0.01, ry - 0.01, dy, n) for z, rx, ry, dy, n in dome(0.66, 0.69)], seg=44 if LOW else 40)

    # turban and peak in one sweep
    def turban(u, v):
        a = 2 * math.pi * u
        f = max(0, -math.sin(a)) ** 0.9  # 1 in front
        x0, y0 = on_ring(a, 0.70, 0.70, 4.4)
        x1, y1 = on_ring(a, 0.745, 0.745, 4.6)
        z0, z1 = 0.05 + 0.10 * f, -0.30 - 0.02 * f
        reach = 0.46 * f ** 1.9
        w = v ** (1 + 0.9 * f)
        bulge = 0.035 * math.sin(math.pi * v)
        return (x0 + (x1 - x0) * v) * (1 + bulge), (y0 + (y1 - y0) * v) * (1 + bulge) - reach * w, z0 + (z1 - z0) * (v ** (1 - 0.35 * f))
    b.add("fur", solid, fn=turban, nu=58 if LOW else 64, nv=10 if LOW else 14, thick=0.035, closed=True)
    b.add("brass", tube, pts=[Vector(turban(0.5 + 0.5 * i / 40, 1)) for i in range(41)], r=0.032)  # the peak's rim
    b.add("brass", tube, pts=[Vector(turban(i / 60, 0)) + Vector((0, 0, 0.012)) for i in range(61)], r=0.026)

    # the comb, seen from the side: outer and inner edge from front to nape (y, z)
    outer = [(0, -0.66, 1.33), (0, -0.40, 1.36), (0, -0.08, 1.26), (0, 0.24, 1.06), (0, 0.50, 0.76), (0, 0.68, 0.38), (0, 0.735, 0.06)]
    inner = [(0, -0.50, 0.44), (0, -0.30, 0.58), (0, -0.04, 0.64), (0, 0.22, 0.60), (0, 0.44, 0.46), (0, 0.60, 0.26), (0, 0.69, 0.04)]

    def comb(d):
        def fn(u, v):
            p = along(inner, u) * (1 - v) + along(outer, u) * v
            front = max(0, 1 - u / 0.16)
            p.y += 0.15 * front * math.sin(math.pi * v) ** 1.2  # the hollow front edge
            wide = 0.15 - 0.07 * u
            return Vector((d * wide * (1 - 0.18 * v + 0.10 * max(0, v - 0.85) / 0.15), p.y, p.z))
        return fn
    for d in (-1, 1):
        f = comb(d)
        b.add("brass", surface, fn=f, nu=30, nv=8 if LOW else 12)
        b.add("brass", tube, pts=[f(i / 40, 1) for i in range(41)], r=0.03)
        if LOW:
            continue
        for e in (0.86, 0.13):  # beaded borders
            for i in range(44):
                b.add("brass", sphere, T(*(f(0.05 + 0.93 * i / 43, e) + Vector((d * 0.004, 0, 0)))), r=0.017, u=6, v=4)
        for i in range(9):  # raised drops, each over a spray of leaves
            u = 0.13 + 0.80 * i / 8
            lo, hi = f(u - 0.015, 0.28), f(u + 0.01, 0.78)
            axis = (hi - lo).normalized()
            q = axis.to_track_quat("Z", "X").to_matrix().to_4x4()
            L = (hi - lo).length
            b.add("brass", sphere, Matrix.Translation(lo + axis * L * 0.70) @ q @ S(0.030, 0.030, L * 0.26), r=1, u=12, v=8)
            for k in range(4):
                for side in (-1, 1):
                    c = lo + axis * L * (0.02 + 0.13 * k)
                    b.add("brass", sphere, Matrix.Translation(c) @ q @ R("X", side * 38) @ T(0, 0, 0.032) @ S(0.012, 0.016, 0.042), r=1, u=6, v=4)

    def ridge(v0, v1):
        def fn(u, v):
            lo, hi = comb(-1)(u, 1), comb(1)(u, 1)
            return lo + (hi - lo) * v
        return fn
    b.add("brass", surface, fn=ridge(0, 1), nu=30, nv=2)

    def brow(u, v):  # closes the front, scooped like a prow
        q, p = comb(-1)(0, v), comb(1)(0, v)
        return p + (q - p) * u + Vector((0, -0.05 * math.sin(math.pi * u), 0))
    b.add("brass", solid, fn=brow, nu=6, nv=12 if LOW else 14, thick=0.03)
    if not LOW:  # overlapping leaves up the prow
        for k in range(7):
            v = 0.08 + 0.12 * k
            c = Vector(brow(0.5, v))
            for side in (-1, 0, 1):
                b.add("brass", sphere, T(c.x + side * 0.055, c.y - 0.01 + 0.012 * abs(side), c.z) @ R("Y", side * 24) @ S(0.030, 0.022, 0.075), r=1, u=8, v=6)

    # socket and upright brush
    x, y, z = 0, -0.45, 1.34
    for r1, r2, h, at in ((0.085, 0.075, 0.20, 0.10), (0.17, 0.17, 0.045, 0.225), (0.10, 0.14, 0.04, 0.185), (0.14, 0.09, 0.04, 0.265), (0.075, 0.09, 0.24, 0.39)):
        b.add("brass", cyl, T(x, y, z + at), r1=r1, r2=r2, h=h, seg=16)

    def brush(u, v):
        a = 2 * math.pi * u
        w = 0.07 + 0.15 * v ** 1.2
        jag = 0.05 * math.sin(9 * a) * v ** 6
        return x + w * math.cos(a), y + w * math.sin(a), z + 0.50 + 0.80 * v + jag
    b.add("plume", surface, fn=brush, nu=26, nv=6, closed=True)
    b.add("plume", surface, fn=lambda u, v: Vector(brush(u, 1)) * (1 - v) + Vector((x, y, z + 1.33)) * v, nu=26, nv=2, closed=True)

    def bristles(bm):
        for _ in range(60 if LOW else 900):
            a, w = rnd.random() * 2 * math.pi, rnd.uniform(0.2 if not LOW else 0.7, 1.04)
            o = Vector((math.cos(a), math.sin(a), 0))
            lo, hi = Vector((x, y, z + 0.50)) + o * 0.07 * w, Vector((x, y, z + 1.30 + rnd.uniform(-0.06, 0.08))) + o * 0.225 * w
            if LOW:
                lo = lo + (hi - lo) * 0.86
            s = o.cross(Vector((0, 0, 1))) * (0.045 if LOW else 0.010)
            tuft(bm, (lo - s, lo + s, hi), o)
    b.add("plume", bristles)

    # rosette on his left with the big plume raked back, plain boss on his right
    for d in (-1, 1):
        m = T(d * 0.775, -0.06, -0.10) @ R("Y", d * 90)
        b.add("brass", cyl, m, r1=0.19, r2=0.17, h=0.06, seg=22)
        if not LOW:
            for i in range(12):
                b.add("brass", sphere, m @ R("Z", i * 30) @ T(0.10, 0, 0.035) @ S(0.055, 0.018, 0.018), r=1, u=8, v=5)
            b.add("brass", sphere, m @ T(0, 0, 0.035), r=0.045, u=10, v=6)
    b.add("brass", cyl, T(0.86, -0.01, -0.09) @ R("X", -24) @ R("Y", 14), r1=0.045, r2=0.085, h=0.26, seg=12)
    feather(b, (0.89, 0.02, -0.04), 1.20, 0.24, lean=(0.18, 0.66, 0), seed=3, barbs=360)

    # corded chin straps on black leather
    for d in (-1, 1):
        def strap(u, v, d=d, grow=0.0):
            return (d * (0.70 + grow - 0.05 * v), -0.10 - 0.42 * v + (u - 0.5) * (0.17 - 0.03 * v), -0.24 - 0.86 * v - (u - 0.5) * 0.09)
        b.add("leather", solid, fn=strap, nu=2, nv=2 if LOW else 8, thick=0.03)
        if LOW:
            b.add("brass", solid, fn=lambda u, v, f=strap: f(0.12 + 0.76 * u, v * 0.92, grow=0.035), nu=2, nv=2, thick=0.03)
        else:
            for i in range(17):  # loops of cord
                v = 0.92 * i / 16
                p, q = Vector(strap(0.12, v, grow=0.03)), Vector(strap(0.88, v + 0.03, grow=0.03))
                b.add("brass", tube, pts=[p, (p + q) / 2 + Vector((d * 0.03, 0, 0)), q], r=0.022)
            for e in (0.1, 0.9):
                b.add("brass", tube, pts=[Vector(strap(e, 0.92 * i / 12, grow=0.045)) for i in range(13)], r=0.018)
    b.add("leather", tube, pts=[(-0.65, -0.52, -1.10), (-0.45, -0.64, -1.23), (0.45, -0.64, -1.23), (0.65, -0.52, -1.10)], r=0.035)

    # the mane: long black horsehair from the end of the comb down the back
    def mane(u, v):
        a = 2 * math.pi * u
        w = 0.10 + 0.20 * math.sin(math.pi * min(1, 0.15 + 0.62 * v)) - 0.10 * max(0, v - 0.75) * 2
        deep = 0.07 + 0.07 * math.sin(math.pi * min(1, 0.2 + 0.6 * v))
        lock = 1 + 0.10 * math.sin(7 * a) * v
        return w * lock * math.cos(a) + 0.03 * v * v, 0.80 + 0.13 * math.sin(math.pi * 0.5 * min(1, v * 2.2)) - 0.04 * v + deep * lock * math.sin(a), 0.16 - 1.72 * v
    b.add("felt", surface, fn=mane, nu=28, nv=16, closed=True)

    def strands(bm):
        for _ in range(70 if LOW else 1100):
            a, v0 = rnd.random() * 2 * math.pi, rnd.uniform(0.55, 0.92) if LOW else rnd.uniform(0, 0.8)
            u = a / (2 * math.pi)
            p, q = Vector(mane(u, v0)), Vector(mane(u, min(1.0, v0 + 0.3)))
            c = Vector((0, 0.86, 0))
            o = Vector((p.x - c.x, p.y - c.y, 0)).normalized()
            q = q + o * rnd.uniform(0.0, 0.05) + Vector((rnd.uniform(-0.03, 0.03), 0, -rnd.uniform(0.0, 0.18)))
            s = o.cross(Vector((0, 0, 1))) * (0.045 if LOW else 0.012)
            p = p + o * 0.008
            m = (p + q) / 2 + o * 0.015
            tuft(bm, (p, m - s, q, m + s), o)
    b.add("felt", strands)


def fur_crested_helmet(b):
    b.add("felt", body, rings=dome(0.62))
    b.add("leather", band, z0=-0.3, z1=-0.17, rx=0.665, n=5)
    b.add("leather", peak, length=0.36, z=-0.24)
    # brass front plate with a scroll, and side bands up to the crest
    outline = [(-0.44, -0.16), (0.44, -0.16), (0.42, 0.0), (0.26, 0.04), (0.17, 0.22), (0, 0.32), (-0.17, 0.22), (-0.26, 0.04), (-0.42, 0.0)]
    b.add("brass", plate_shape, T(0, -0.675, 0.0) @ R("X", -6), outline=outline)
    grenade(b, T(0, -0.72, 0.05) @ R("X", -6), 1.0)
    for d in (-1, 1):
        b.add("brass", tube, pts=[(d * 0.69, 0, -0.18), (d * 0.68, 0, 0.1), (d * 0.60, 0, 0.35), (d * 0.42, 0, 0.55)], r=0.03)
    # the crest: a thick caterpillar of fur from brow to nape
    rnd = random.Random(21)

    def spine(t):
        a = math.radians(158 - 162 * t)
        return Vector((0, 0.04 + 0.80 * math.cos(a), 0.16 + 0.70 * math.sin(a)))

    def fat(t):
        return 0.27 * math.sin(math.pi * (0.1 + 0.8 * t)) ** 0.45

    def ring(u, v):
        p = spine(v)
        o = (p - Vector((0, 0.04, 0.0))).normalized()
        a = 2 * math.pi * u
        return p + (Vector((1, 0, 0)) * math.cos(a) * 0.85 + o * math.sin(a)) * fat(v)
    b.add("fur", surface, fn=ring, nu=16, nv=18, closed=True)
    pts = []
    for _ in range(1500):
        u, v = rnd.random(), rnd.random()
        p = Vector(ring(u, v))
        pts.append((p, p - spine(v) + Vector((0, 0, 0.02))))
    hairs(b, "fur", pts, 22, 0.15, 0.028, down=0.45, spread=0.5)
    scales(b)
    feather(b, (0.76, -0.12, 0.0), 1.25, 0.13, lean=(0.05, 0.05, 0), seed=13, barbs=210)
    cockade(b, (0.74, -0.14, 0.02), R("Z", 80), r=0.14)


def highland_bonnet(b):
    # the diced band: three rows of squares in three dyes, tartan, tartan_2 and (between them) the cord's
    n = 32
    for row in range(3):
        for i in range(n):
            key = "tartan_2" if row == 1 and i % 2 == 0 else ("tartan" if (row + i) % 2 == 0 else "cord")
            a0, a1 = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n

            def fn(u, v, a0=a0, a1=a1, row=row):
                return (*on_ring(a0 + (a1 - a0) * u, 0.685, 0.685, 5), -0.3 + 0.12 * (row + v))
            b.add(key, surface, fn=fn, nu=1 if LOW else 2, nv=1)
    b.add("leather", band, z0=-0.33, z1=-0.29, rx=0.67, n=5)
    # ostrich feathers: a mass that rises and droops over his right side
    prof = [(0.05, 0.69, 0.69, 0, 4.5), (0.3, 0.86, 0.84, 0, 3.2), (0.65, 0.92, 0.88, 0.01, 2.6), (1.0, 0.84, 0.80, 0.02, 2.3), (1.24, 0.6, 0.56, 0.02, 2.1), (1.36, 0.25, 0.22, 0.02, 2)]
    if LOW:  # out to where the curls end, which are painted on, with tufts to break the outline
        prof = [(z, rx + 0.09, ry + 0.09, dy, n) for z, rx, ry, dy, n in prof]
    b.add("felt", body, rings=prof)
    rnd = random.Random(31)

    def curls(bm):  # broad curling plumes, tips turned out and down
        for _ in range(0 if LOW else 1250):
            a, h = rnd.random() * 2 * math.pi, rnd.random()
            i = min(len(prof) - 2, int(h * (len(prof) - 1)))
            t = h * (len(prof) - 1) - i
            z, rx, ry, dy, k = (prof[i][j] * (1 - t) + prof[i + 1][j] * t for j in range(5))
            x, y = on_ring(a, rx, ry, k, dy)
            o = Vector((x, y, 0.9 * max(0, h - 0.45))).normalized()
            side = o.cross(Vector((0, 0, 1))).normalized() * (0.085 if LOW else 0.036)
            p = Vector((x, y, z)) - o * 0.05
            q = [p, p + o * 0.12 + Vector((0, 0, 0.13)), p + o * 0.23 + Vector((0, 0, 0.10)), p + o * 0.28 - Vector((0, 0, 0.05)), p + o * 0.22 - Vector((0, 0, 0.13))]
            w = (0.6, 1, 1, 0.8, 0.1)
            if LOW:
                q, w = [q[0], q[2], q[4]], (0.8, 1.1, 0.25)
            rows = [(bm.verts.new(c - side * s), bm.verts.new(c + side * s)) for c, s in zip(q, w)]
            for r0, r1 in zip(rows, rows[1:]):
                bm.faces.new((r0[0], r0[1], r1[1], r1[0]))
    b.add("felt", curls)
    if LOW:
        fur_body(b, prof, 31, 700, length=0.2, key="felt", hang=0.9)
    for k in range(3):  # tails hanging on his right
        x, y = -0.92, -0.22 + 0.2 * k
        b.add("felt", body, T(x, y, 0), rings=[(-0.55 - 0.1 * k, 0.03, 0.03, 0, 2), (-0.4 - 0.1 * k, 0.10, 0.085, 0, 2), (0.1, 0.11, 0.1, 0, 2), (0.5, 0.09, 0.08, 0, 2)])
    feather(b, (0.93, -0.18, 0.12), 1.15, 0.13, lean=(0.04, 0.03, 0), seed=17, barbs=210)
    cockade(b, (0.80, -0.32, 0.08), R("Z", 62), r=0.17)
    for d in (-1, 1):
        b.add("leather", sphere, T(d * 0.15, 0.76, -0.2) @ R("Y", d * 14) @ S(0.15, 0.05, 0.09), r=1, u=14, v=8)
    b.add("leather", sphere, T(0, 0.79, -0.2) @ S(0.05, 0.05, 0.06), r=1, u=10, v=6)
    for x in (-0.08, 0.08):  # ribbons at the nape
        b.add("leather", solid, fn=lambda u, v, x=x: (x + 0.09 * (u - 0.5) + x * v, 0.72 + 0.06 * v, -0.28 - 0.5 * v), nu=1, nv=5, thick=0.015)


def round_hat(b):
    def at(z):
        t = max(0, min(1, (z + 0.26) / 1.24))
        r = 0.685 - 0.06 * math.sin(math.pi * t ** 1.6) + 0.01 * t
        return r, r, 0, 5 - 2.6 * t
    zs = [-0.28 + 1.26 * i / 9 for i in range(10)]
    b.add("felt", body, rings=[(z, *at(z)) for z in zs] + [(1.0, 0.62, 0.62, 0, 2.4)])

    def brim(u, v):
        a = 2 * math.pi * u
        x0, y0 = on_ring(a, 0.65, 0.65, 5)
        x1, y1 = on_ring(a, 1.08, 1.0, 2.2)
        k = v
        curl = 0.24 * abs(math.cos(a)) ** 2 * k ** 2.2  # rolled up at the sides
        return x0 + (x1 - x0) * k * (1 - 0.08 * abs(math.cos(a)) * k), y0 + (y1 - y0) * k, -0.28 - 0.05 * abs(math.sin(a)) * k + curl
    b.add("felt", solid, fn=brim, nu=48, nv=6, thick=0.035, closed=True)
    lace_edge(b, [Vector(brim(i / 64, 1)) for i in range(65)], 0.028, "leather")
    b.add("cord", band, z0=-0.25, z1=-0.10, rx=0.685, n=4.8, out=0.03)
    x, y = on_ring(math.radians(-32), 0.66, 0.66, 3.2)
    cockade(b, (x + 0.03, y - 0.02, 0.52), R("Z", 50), r=0.16)
    b.add("cord", tube, pts=[(x + 0.08, y - 0.06, 0.5), (x + 0.09, y - 0.07, 0.0)], r=0.03)
    b.add("brass", sphere, T(x + 0.1, y - 0.08, 0.0), r=0.055, u=10, v=8)
    feather(b, (x + 0.02, y + 0.04, 0.6), 1.05, 0.12, lean=(0.05, 0.06, 0), seed=19, barbs=200)


def field_cap(b):
    b.add("facing", body, rings=[(-0.3, 0.665, 0.665, 0, 5), (0.02, 0.675, 0.675, 0, 4.6)])
    b.add("felt", body, rings=[(0.02, 0.675, 0.675, 0, 4.6), (0.12, 0.74, 0.74, 0.01, 4), (0.26, 0.83, 0.83, 0.02, 3.2), (0.36, 0.86, 0.86, 0.02, 2.8),
                               (0.41, 0.82, 0.82, 0.02, 2.7), (0.43, 0.5, 0.5, 0.02, 2.4), (0.42, 0.1, 0.1, 0.02, 2)])
    for z, r, n in ((-0.29, 0.695, 5), (0.03, 0.70, 4.6), (0.385, 0.85, 2.75)):
        dy = 0.02 if z > 0.2 else 0
        b.add("cord", tube, pts=[(*on_ring(2 * math.pi * i / 56, r, r, n, dy), z) for i in range(57)], r=0.02)
    for i in range(0 if LOW else 10):  # soft pleats round the crown
        a = 2 * math.pi * (i + 0.5) / 10
        b.add("felt", tube, pts=[(*on_ring(a, 0.69, 0.69, 4.5), 0.06), (*on_ring(a + 0.04, 0.77, 0.77, 3.8, 0.01), 0.17), (*on_ring(a + 0.07, 0.835, 0.835, 3.2, 0.02), 0.28)], r=0.016)
    b.add("leather", peak, length=0.3, drop=0.1, z=-0.23)
    cockade(b, (0, -0.70, -0.13), r=0.12)
    grenade(b, T(0, -0.80, 0.19) @ R("X", 34), 0.75)
    b.add("leather", tube, pts=[(*on_ring(math.radians(-180 + 180 * i / 20), 0.69, 0.69, 4.8), -0.22 - 0.04 * math.sin(math.pi * i / 20)) for i in range(21)], r=0.022)


HATS = {
    "shako-flared": ("Flared shako", shako_flared),
    "shako-straight": ("Straight shako", shako_straight),
    "shako-scooped": ("Scooped shako", shako_scooped),
    "bearskin": ("Bearskin", bearskin),
    "grenadier": ("Grenadier cap", grenadier),
    "bicorne": ("Bicorne", bicorne),
    "tricorne": ("Tricorne", tricorne),
    "dragoon-helmet": ("Dragoon helmet", dragoon_helmet),
    "fur-crested-helmet": ("Fur-crested helmet", fur_crested_helmet),
    "highland-bonnet": ("Highland bonnet", highland_bonnet),
    "round-hat": ("Round hat", round_hat),
    "field-cap": ("Peaked cap", field_cap),
}


def build_hat(name, mats):
    return build(HATS[name][1], mats)


def build(make, mats):
    b = Builder(make.__name__)
    TUFTS.clear()
    make(b)
    bmesh.ops.recalc_face_normals(b.bm, faces=b.bm.faces)
    return b.finish(mats)


# ---- worn on the body (origin: the middle of the man, as in render_sample's rig)
def knapsack(b):
    """Hide pack, rolled blanket, cartridge box: three pieces, straps in the cross straps' colour."""
    def puffed(bm, sx, sy, sz, n=7.0, seg=26 if LOW else 36, rows=10, puff=0.05):
        rings = []
        for j in range(rows + 1):
            t = j / rows
            k = min(1, (1 - abs(2 * t - 1) ** 6) ** 0.5 + 0.86) if 0 < t < 1 else 0.86
            rings.append((sz * (t - 0.5), sx / 2 * k + puff * math.sin(math.pi * t), sy / 2 * k + puff * math.sin(math.pi * t), 0, n))
        body(bm, rings, seg)
        bmesh.ops.holes_fill(bm, edges=bm.edges)
    y = 0.80
    b.add("hide", puffed, T(0, y, 0.12), sx=1.32, sy=0.50, sz=0.98)
    # the flap over the top and down the back
    def flap(u, v):
        x = -0.70 + 1.40 * u
        t = v * 1.75
        if t < 0.55:
            return x, y - 0.27 + t, 0.655 + 0.02 * math.sin(math.pi * t / 0.55)
        w = t - 0.55
        return x, y + 0.31 + 0.035 * math.sin(math.pi * w / 1.2), 0.63 - w * 0.5
    b.add("hide", solid, fn=flap, nu=12, nv=18, thick=0.035)
    for x in (-0.45, 0, 0.45):  # straps, buckles, holes
        b.add("strap", solid, fn=lambda u, v, x=x: (x - 0.05 + 0.10 * u, y + 0.365 + 0.012 * math.sin(math.pi * v), 0.30 - 0.52 * v), nu=2, nv=8, thick=0.025)
        if LOW:
            b.add("brass", box, T(x, y + 0.405, -0.02), sx=0.17, sy=0.03, sz=0.14)
        for dx, dz, w, h in () if LOW else ((0, 0.055, 0.17, 0.03), (0, -0.055, 0.17, 0.03), (-0.07, 0, 0.03, 0.14), (0.07, 0, 0.03, 0.14)):
            b.add("brass", box, T(x + dx, y + 0.41, -0.02 + dz), sx=w, sy=0.03, sz=h)
        for k in range(0 if LOW else 3):
            b.add("leather", cyl, T(x, y + 0.40, -0.12 - 0.035 * k) @ R("X", 90), r1=0.010, r2=0.010, h=0.02, seg=6)
    # the blanket: two soft rolls, spiral at the ends
    for z, dy, r in ((0.88, 0.0, 0.235), (0.735, 0.17, 0.15)):
        def roll(u, v, z=z, dy=dy, r=r):
            a = 2 * math.pi * u
            x = -0.82 + 1.64 * v
            end = min(1, ((1 - abs(2 * v - 1)) * 9) ** 0.5)
            sag = 0.018 * math.sin(v * 17) + 0.012 * math.sin(v * 31 + 1)
            pinch = 1 - 0.10 * sum(math.exp(-((x - s) / 0.07) ** 2) for s in (-0.45, 0.45))
            q = r * (0.80 + 0.20 * end) * pinch * (1 + 0.02 * math.sin(5 * a + 9 * v))
            return x, y + dy + q * math.cos(a), z + sag + q * math.sin(a)
        b.add("blanket", surface, fn=roll, nu=22, nv=26 if LOW else 44, closed=True)
        for d in (-1, 1):
            b.add("blanket", cyl, T(d * 0.80, y + dy, z + 0.018 * math.sin(17 * (d + 1) / 2)) @ R("Y", 90), r1=r * 0.80, r2=r * 0.80, h=0.04, seg=20)
            if LOW:
                continue
            pts = [(d * 0.825, y + dy + r * 0.76 * (1 - i / 44) * math.cos(i * 0.45), z + r * 0.76 * (1 - i / 44) * math.sin(i * 0.45)) for i in range(42)]
            b.add("blanket", tube, pts=pts, r=0.018)
    for x in (-0.45, 0.45):  # straps round the blanket
        def loop(u, v, x=x):
            a = math.radians(-150 + 330 * u)
            return x - 0.055 + 0.11 * v, y + 0.05 + 0.29 * math.cos(a), 0.86 + 0.245 * math.sin(a)
        b.add("strap", solid, fn=loop, nu=17 if LOW else 28, nv=1, thick=0.022)
        if LOW:
            b.add("brass", box, T(x, y + 0.35, 0.86), sx=0.18, sy=0.035, sz=0.14)
            continue
        for dz in (-0.055, 0.055):
            b.add("brass", box, T(x, y + 0.355, 0.86 + dz), sx=0.18, sy=0.035, sz=0.03)
        for dx in (-0.075, 0.075):
            b.add("brass", box, T(x + dx, y + 0.355, 0.86), sx=0.03, sy=0.035, sz=0.13)
    # cartridge box under the pack
    b.add("leather", puffed, T(-0.62, 0.66, -0.62), sx=0.60, sy=0.26, sz=0.40, puff=0.01)
    b.add("leather", solid, fn=lambda u, v: (-0.95 + 0.66 * u, 0.80 + 0.03 * math.sin(math.pi * v), -0.42 - (0.31 + 0.05 * math.sin(math.pi * u)) * v), nu=10, nv=6, thick=0.03)
    grenade(b, T(-0.62, 0.84, -0.58) @ R("Z", 180), 0.9)


def cuirass(b):
    """Breast and back plate over the coat: polished steel, brass edge and rivets, cloth lining."""
    top, low = 1.02, -0.62

    def neck(s):  # s: -1..1 across the front; the plate dips at the throat and is cut in at the arms
        return top - 0.17 * max(0, 1 - (s / 0.42) ** 2) - 0.55 * max(0, (abs(s) - 0.72) / 0.28) ** 1.5

    def plate(d, grow=0.0, extra=0.0):
        def fn(u, v):
            s = -1 + 2 * u
            hi, lo = neck(s) + extra, low - 0.05 * (1 - s * s) * (1 if d < 0 else 0.3) - extra
            z = lo + (hi - lo) * v
            t = (z - low) / (top - low)
            a = s * math.radians(88)
            x, y = on_ring(FRONT + a, 1.015 + grow, 0.60 + grow, 4.2)
            swell = 0.17 * math.sin(math.pi * min(1, max(0, t * 0.92 + 0.04))) ** 1.2 * math.cos(a) ** 1.3
            ridge = 0.035 * math.exp(-(s / 0.10) ** 2) * math.sin(math.pi * min(1, max(0, t))) if d < 0 else 0
            waist = 0.035 * math.exp(-((t - 0.10) / 0.10) ** 2)
            return x * (1 - waist), d * (-y + (swell + ridge) * (1 if d < 0 else 0.7) - waist) if d > 0 else y - swell - ridge + waist, z
        return fn
    for d in (-1, 1):
        f = plate(d)
        if not LOW:  # only its rolled edge shows
            b.add("facing", solid, fn=plate(d, -0.03, 0.055), nu=30, nv=16, thick=0.03)
        b.add("steel", solid, fn=f, nu=34 if LOW else 40, nv=20 if LOW else 22, thick=0.045)
        n = 26 if LOW else 60
        edge = [f(i / n, 1) for i in range(n + 1)] + [f(1, 1 - i / 20) for i in range(1, 21)] + [f(1 - i / n, 0) for i in range(1, n + 1)] + [f(0, i / 20) for i in range(1, 21)]
        b.add("brass", tube, pts=edge, r=0.026)
        for i in range(0 if LOW else 34):  # rivets just inside the edge
            t = i / 33
            for p in ((0.03 + 0.94 * t, 0.94), (0.03 + 0.94 * t, 0.06)):
                q = Vector(f(*p))
                o = Vector((q.x, q.y * 2, 0)).normalized()
                b.add("brass", sphere, T(*(q + o * 0.045)), r=0.028, u=8, v=5)
        b.add("facing", tube, pts=[Vector(plate(d, 0.0, 0.06)(i / n, 1)) for i in range(n + 1)], r=0.035)
    f = plate(-1)
    y = f(0.5, 0.62)[1]
    b.add("brass", plate_shape, T(0, y - 0.035, 0.32), outline=star(20, 0.33, 0.25))
    grenade(b, T(0, y - 0.09, 0.29), 1.15)
    for d in (-1, 1):  # scaled shoulder straps, back to front
        n = 13

        def strap(u, v, d=d):
            a = math.pi * (0.04 + 0.92 * u)
            return d * 0.66 + (v - 0.5) * 0.25, 0.69 * math.cos(a), 0.97 + 0.30 * math.sin(a) - 0.12 * abs(math.cos(a)) ** 3
        if LOW:
            b.add("brass", solid, fn=strap, nu=18, nv=1, thick=0.045)
        for i in range(0 if LOW else n):
            a = math.pi * (0.06 + 0.88 * i / (n - 1))
            yy, zz = 0.66 * math.cos(a), 0.95 + 0.30 * math.sin(a) - 0.12 * abs(math.cos(a)) ** 3
            b.add("brass", cyl, T(d * 0.66, yy, zz) @ R("X", 90 - math.degrees(a) - 0) @ S(1.25, 0.8, 1), r1=0.105, r2=0.09, h=0.045, seg=14)
        b.add("brass", sphere, T(d * 0.66, -0.70, 0.76) @ S(1, 0.6, 1), r=0.07, u=12, v=8)
    b.add("leather", band, z0=-0.52, z1=-0.41, rx=1.0, ry=0.60, n=4.2, out=0.03)
    b.add("brass", box, T(0, f(0.5, 0.1)[1] - 0.06, -0.465), sx=0.2, sy=0.05, sz=0.17)


def over_shoulder(width, relief):
    """A band from the left hip across the chest, over the right shoulder and down the back; relief(v) is its surface."""
    def fn(u, v):
        path = [(1.04, -0.02, -0.80), (0.86, -0.60, -0.62), (0.0, -0.615, 0.10), (-0.62, -0.60, 0.66), (-0.74, -0.40, 1.03), (-0.76, 0.0, 1.075),
                (-0.74, 0.40, 1.03), (-0.62, 0.60, 0.66), (0.0, 0.615, 0.10), (0.86, 0.60, -0.62), (1.04, 0.02, -0.80)]
        t = u * (len(path) - 1)
        i = min(len(path) - 2, int(t))
        p = [Vector(path[max(0, min(len(path) - 1, i + k))]) for k in (-1, 0, 1, 2)]
        w = t - i
        q = p[1] + (p[2] - p[0]) * 0.35 * (w - 2 * w * w + w ** 3) + (p[2] - p[1]) * (3 * w * w - 2 * w ** 3) + (p[3] - p[1]) * 0.35 * (w ** 3 - w * w)
        top = max(0, (q.z - 0.95) / 0.12)  # lies flat over the shoulder
        across = Vector((0.62, 0, 0.78)) * (1 - min(1, top)) + Vector((1, 0, 0)) * min(1, top)
        side = min(1, max(0, (q.x - 0.80) / 0.2))
        across = (across * (1 - side) + Vector((0, 0, 1)) * side).normalized()
        q = q + across * (v - 0.5) * width
        q.x = max(-1.045, min(1.045, q.x))
        out = Vector((0, 0, 1)) if top > 0.4 else (Vector((1, 0, 0)) if side > 0.6 else Vector((0, -1 if q.y < 0 else 1, 0)))
        return q + out * relief(v)
    return fn


def cross_belts(b):
    """Two leather cross straps, one piece with its own dye, and the brass plate where they meet."""
    for m in (S(1, 0.955, 0.985), S(-1, 0.905, 0.965)):
        f = over_shoulder(0.20, lambda v: 0.0)
        b.add("strap", solid, m, fn=f, nu=70, nv=2, thick=0.03)
        for e in () if LOW else (0.12, 0.88):  # the pressed line along each edge, painted on the light one
            b.add("strap", tube, m, pts=[Vector(f(i / 120, e)) + Vector((0, (-1 if f(i / 120, e)[1] < 0 else 1) * 0.004, 0)) for i in range(121)], r=0.009)
    b.add("brass", box, T(0, -0.62, 0.10), sx=0.27, sy=0.045, sz=0.34)
    if not LOW:
        for x, z, w, h in ((0, 0.155, 0.27, 0.03), (0, -0.155, 0.27, 0.03), (-0.12, 0, 0.03, 0.34), (0.12, 0, 0.03, 0.34)):
            b.add("brass", box, T(x, -0.645, 0.10 + z), sx=w, sy=0.02, sz=h)
        b.add("brass", sphere, T(0, -0.64, 0.10) @ S(0.075, 0.03, 0.10), r=1, u=16, v=10)


def sash(b, key="sash", m=Matrix.Identity(4)):
    """A silk sash from the right shoulder to the left hip, knotted in front of it, with two fringed ends."""
    fn = over_shoulder(0.36, lambda v: 0.022 * abs(math.sin(math.pi * 4 * v)) + 0.03 * math.sin(math.pi * v))
    b.add(key, solid, m, fn=fn, nu=70, nv=17 if not LOW else 6, thick=0.03)
    kx, ky, kz = 0.74, -0.70, -0.60  # the knot sits on the front of the left hip, clear of the arm
    for d, dz, tilt in ((-1, 0.03, 18), (1, -0.02, 14)):  # the bow
        b.add(key, sphere, m @ T(kx + d * 0.13, ky, kz + dz) @ R("Y", d * tilt) @ S(0.17, 0.075, 0.12), r=1, u=16, v=10)
    b.add(key, sphere, m @ T(kx, ky - 0.04, kz) @ S(0.075, 0.08, 0.10), r=1, u=14, v=8)
    for d, length in ((-0.09, 0.62), (0.08, 0.80)):  # the ends, then their fringe
        def end(u, v, d=d, L=length):
            return (kx + d * (1 + 0.8 * v) + (u - 0.5) * (0.13 + 0.11 * v), ky + 0.02 - 0.03 * math.sin(3 * math.pi * u) - 0.02 * v, kz - 0.04 - L * v)
        b.add(key, solid, m, fn=end, nu=9, nv=8, thick=0.025)

        def fringe(u, v, d=d, L=length):
            return (kx + d * 1.8 + (u - 0.5) * (0.26 + 0.03 * v), ky - 0.005 - 0.025 * math.sin(3 * math.pi * u), kz - 0.04 - L - 0.17 * v)
        b.add("brass", solid, m, fn=fringe, nu=9, nv=2, thick=0.035)
        for i in range(0 if LOW else 13):
            x = kx + d * 1.8 + (i / 12 - 0.5) * 0.26
            b.add("brass", tube, m, pts=[(x, ky - 0.03, kz - 0.04 - length), (x, ky - 0.035, kz - 0.21 - length)], r=0.013)


def double_sash(b):
    """Two sashes crossing on the chest, each with its own dye; the second goes under the first."""
    sash(b)
    sash(b, "sash_under", S(-1, 0.955, 0.985))


def greatcoat(b):
    """What the greatcoat adds to its painted body: a fold-over collar, a fixed hip and two long skirts.

    Each skirt is its own piece, welded to that side's UpperLeg, so the coat parts and swings as he
    walks. Their tops sit at the hip joint, where a turning leg hardly moves them.
    """
    def skirt(d):
        def fn(u, v):
            # u from the front edge round the outside to the back edge; the left one laps over in front
            a = FRONT + d * math.radians(-7 + 194 * u) if d > 0 else FRONT + d * math.radians(-1 + 188 * u)
            z = -0.93 - 1.48 * v
            grow = 0.012 * d
            x, y = on_ring(a, 1.045 + 0.20 * v + grow, 0.545 + 0.26 * v + grow, 5 - 1.6 * v)
            folds = 0.060 * v ** 0.8 * math.sin(6.5 * a + 0.6 * math.sin(3 * a)) + 0.014 * v * math.sin(15 * a + 1)
            k = 1 + folds / math.hypot(x, y)
            return x * k, y * k, z - 0.05 * v * abs(math.cos(a))
        return fn
    for d, key in ((1, "coat_left"), (-1, "coat_right")):
        f = skirt(d)
        b.add(key, solid, fn=f, nu=40, nv=13 if LOW else 26, thick=0.035)
        if not LOW:  # turned hem, front edge, pocket flap: painted on the light one
            for w in (0.94, 0.96):
                b.add(key, tube, pts=[Vector(f(i / 60, w)) * 1.006 for i in range(61)], r=0.008)
            b.add(key, tube, pts=[Vector(f(0.05, i / 30)) * 1.004 for i in range(31)], r=0.010)

            def flap(u, v, f=f):
                p = Vector(f(0.40 + 0.20 * u, 0.16 + 0.15 * v + 0.03 * math.sin(math.pi * u) * v))
                return p + Vector((p.x, p.y, 0)).normalized() * 0.03
            b.add(key, solid, fn=flap, nu=12, nv=4, thick=0.03)

    def hip(u, v):  # a short fixed skirt below the waist, over the tops of the two that swing
        a = 2 * math.pi * u
        x, y = on_ring(a, 1.03 + 0.14 * v, 0.53 + 0.195 * v, 5 - 0.6 * v)
        k = 1 + 0.018 * v * math.sin(6.5 * a + 0.6 * math.sin(3 * a))
        return x * k, y * k, -0.80 - 0.42 * v
    b.add("coat", solid, fn=hip, nu=54 if LOW else 64, nv=2 if LOW else 6, thick=0.03, closed=True)

    def collar(u, v):  # stands up round the neck, then folds over and down
        a = FRONT + math.radians(14 + 332 * u)
        t = v * 2
        if t < 1:
            r, z = 0.665 + 0.03 * t, 0.98 + 0.20 * t
        else:
            r, z = 0.695 + 0.10 * (t - 1) + 0.03 * math.sin(math.pi * (t - 1)), 1.18 + 0.03 * math.sin(math.pi * (t - 1)) - 0.17 * (t - 1)
        point = 0.09 * max(0, 1 - min(u, 1 - u) / 0.07) * max(0, t - 1)  # the two points in front
        x, y = on_ring(a, r, r * 0.94, 4)
        return x, y - point * 0.5, z - point
    b.add("facing", solid, fn=collar, nu=40, nv=8 if LOW else 12, thick=0.03)


WORN = {"cross-belts": cross_belts, "knapsack": knapsack, "cuirass": cuirass, "sash": sash, "double-sash": double_sash, "greatcoat": greatcoat}
