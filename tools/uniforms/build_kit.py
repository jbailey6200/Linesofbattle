"""
Hat and musket for the preview renders (Blender, Z up, the man faces -Y, in studs).

STAND-INS ONLY: in the game the men wear the shako and carry the musket that are already in
Assets/Hats and Assets/Weapons, whose meshes live on Roblox and cannot be loaded here.
"""

import math

import bpy  # noqa: I001 (bpy must load before bmesh)
import bmesh
from mathutils import Matrix, Vector


def srgb(c):
    def f(x):
        x /= 255
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return tuple(f(v) for v in c)


PALETTE = {
    "felt": ((22, 22, 24), 0.8, 0.0),
    "leather": ((14, 14, 14), 0.35, 0.0),
    "brass": ((214, 168, 64), 0.3, 1.0),
    "cord": ((236, 234, 226), 0.9, 0.0),
    "plume": ((30, 70, 46), 0.9, 0.0),
    "pom": ((236, 234, 226), 0.9, 0.0),
    "facing": ((28, 64, 44), 0.9, 0.0),
    "fringe": ((236, 232, 220), 0.9, 0.0),
    "wood": ((92, 52, 28), 0.5, 0.0),
    "steel": ((170, 172, 178), 0.25, 1.0),
    "sling": ((230, 226, 214), 0.85, 0.0),
}


def mats():
    out = {}
    for k, (c, r, m) in PALETTE.items():
        mat = bpy.data.materials.get("kit_" + k) or bpy.data.materials.new("kit_" + k)
        mat.use_nodes = True
        b = mat.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (*srgb(c), 1)
        b.inputs["Roughness"].default_value = r
        b.inputs["Metallic"].default_value = m
        out[k] = mat
    return out


class Builder:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.slots = []

    def slot(self, key):
        if key not in self.slots:
            self.slots.append(key)
        return self.slots.index(key)

    def add(self, key, make, matrix=Matrix.Identity(4), **kw):
        tmp = bmesh.new()
        make(tmp, **kw)
        bmesh.ops.transform(tmp, matrix=matrix, verts=tmp.verts)
        idx = self.slot(key)
        for f in tmp.faces:
            f.material_index = idx
        me = bpy.data.meshes.new("tmp")
        tmp.to_mesh(me)
        tmp.free()
        self.bm.from_mesh(me)
        bpy.data.meshes.remove(me)
        # from_mesh keeps material_index per face

    def finish(self, m):
        me = bpy.data.meshes.new(self.name)
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces)
        tris = len(self.bm.faces)
        self.bm.to_mesh(me)
        self.bm.free()
        for k in self.slots:
            me.materials.append(m[k])
        for p in me.polygons:
            p.use_smooth = True
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob, tris


def cyl(bm, r1, r2, h, seg=16):
    bmesh.ops.create_cone(bm, cap_ends=True, segments=seg, radius1=r1, radius2=r2, depth=h)


def sphere(bm, r, u=10, v=6):
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)


def box(bm, sx, sy, sz):
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(sx, sy, sz), verts=bm.verts)


def T(x=0, y=0, z=0):
    return Matrix.Translation((x, y, z))


def R(axis, deg):
    return Matrix.Rotation(math.radians(deg), 4, axis)


def S(x, y, z):
    return Matrix.Diagonal((x, y, z, 1))


def tube(bm, pts, r, seg=6):
    """A thin tube through points (cords, chinscales)."""
    for a, b in zip(pts, pts[1:]):
        a, b = Vector(a), Vector(b)
        d = b - a
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=False, segments=seg, radius1=r, radius2=r, depth=d.length + r)
        q = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        bmesh.ops.transform(tmp, matrix=Matrix.Translation((a + b) / 2) @ q, verts=tmp.verts)
        me = bpy.data.meshes.new("t")
        tmp.to_mesh(me)
        tmp.free()
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)


def loft(bm, rings, seg=28, n=6):
    """A hat shell that hugs the square head: rings of (z, half width, y shift), rounded-square."""
    prev = None
    for z, r, dy in rings:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            c, s = math.cos(a), math.sin(a)
            k = r / (abs(c) ** n + abs(s) ** n) ** (1 / n)
            ring.append(bm.verts.new((k * c, k * s + dy, z)))
        if prev:
            for i in range(seg):
                bm.faces.new((prev[i], prev[(i + 1) % seg], ring[(i + 1) % seg], ring[i]))
        prev = ring
    bm.faces.new(prev)


def shako(m):
    """Render stand-in for the shako the game already has (Assets/Hats/hat_shako_stovepipe)."""
    b = Builder("Shako")
    b.add("felt", loft, rings=[(-0.3, 0.65, 0), (0.3, 0.68, 0.01), (0.82, 0.78, 0.02), (0.84, 0.74, 0.02)])
    b.add("leather", loft, rings=[(-0.3, 0.67, 0), (-0.16, 0.675, 0), (-0.159, 0.6, 0)])
    b.add("leather", loft, rings=[(0.72, 0.785, 0.02), (0.86, 0.80, 0.02), (0.861, 0.72, 0.02)])

    def peak(bm):  # a solid curved peak, sloping down in front of the brow
        rows = []
        for t in (0, 0.5, 1):
            for dz in (0, -0.05):
                rows.append([bm.verts.new((0.66 * math.sin(a) * (1 + 0.04 * t),
                                           -0.60 - 0.34 * t * math.cos(a) ** 0.8, -0.27 - 0.13 * t + dz))
                             for a in [math.radians(-88 + 176 * i / 14) for i in range(15)]])
        for lo, hi in ((0, 2), (2, 4), (4, 5), (5, 3), (3, 1)):
            for i in range(14):
                bm.faces.new((rows[lo][i], rows[lo][i + 1], rows[hi][i + 1], rows[hi][i]))
    b.add("leather", peak)
    diamond = [(0, 0.27), (0.21, 0), (0, -0.27), (-0.21, 0)]

    def plate(bm):
        f = bm.faces.new([bm.verts.new((x, 0, z)) for x, z in diamond])
        e = bmesh.ops.extrude_face_region(bm, geom=[f])
        bmesh.ops.translate(bm, vec=(0, -0.05, 0), verts=[v for v in e["geom"] if isinstance(v, bmesh.types.BMVert)])
    b.add("brass", plate, T(0, -0.67, 0.13) @ R("X", 5))
    b.add("pom", cyl, T(0, -0.77, 0.62) @ R("X", 90), r1=0.13, r2=0.13, h=0.05, seg=14)
    b.add("facing", cyl, T(0, -0.79, 0.62) @ R("X", 90), r1=0.075, r2=0.075, h=0.05, seg=12)
    b.add("plume", sphere, T(0, -0.70, 1.0) @ S(0.15, 0.15, 0.2), r=1.0)

    def ring_at(a, r, n=6):
        c, s = math.cos(a), math.sin(a)
        k = r / (abs(c) ** n + abs(s) ** n) ** (1 / n)
        return k * c, k * s
    swag = []
    for i in range(17):  # hung from both sides, dipping under the plate
        t = i / 16
        z = 0.62 - 0.72 * math.sin(math.pi * t)
        x, y = ring_at(math.radians(-180 + 180 * t), 0.72 + 0.08 * (z + 0.1))
        swag.append((x, y, z))
    b.add("cord", tube, pts=swag, r=0.04)
    for dy in (0.0, 0.13):
        b.add("cord", tube, pts=[(0.80, dy, 0.62), (0.82, dy, 0.1 - dy)], r=0.03)
        b.add("cord", cyl, T(0.82, dy, 0.0 - dy), r1=0.075, r2=0.035, h=0.2, seg=8)
    return b.finish(m)


def musket(m):
    b = Builder("Musket")
    # vertical at the man's right side, butt on the ground (origin at the hand)
    b.add("wood", box, T(0, 0, -1.45), sx=0.16, sy=0.36, sz=0.9)
    b.add("wood", box, T(0, 0.02, 0.05), sx=0.13, sy=0.16, sz=2.2)
    b.add("steel", cyl, T(0, -0.02, 0.45), r1=0.045, r2=0.045, h=3.4, seg=8)
    for z in (-0.65, 0.15, 0.95):
        b.add("steel", cyl, T(0, 0.0, z), r1=0.08, r2=0.08, h=0.05, seg=8)
    b.add("steel", box, T(0.08, 0.04, -0.8), sx=0.04, sy=0.28, sz=0.12)
    # bayonet: socket, offset arm, blade
    b.add("steel", cyl, T(0, -0.02, 2.2), r1=0.06, r2=0.06, h=0.2, seg=8)
    b.add("steel", cyl, T(0, -0.1, 3.0), r1=0.035, r2=0.004, h=1.5, seg=4)
    b.add("sling", box, T(0, 0.12, -0.15), sx=0.03, sy=0.02, sz=1.6)
    return b.finish(m)


def build_all():
    m = mats()
    hat, _ = shako(m)
    gun, _ = musket(m)
    return hat, gun
