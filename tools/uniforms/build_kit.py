"""
The 3D kit for the flat-uniform soldier, each piece built as ONE mesh (Blender, our own models).

- shako: felt body, top band, peak, brass plate, chinscales, cords with tassels, pompom, plume
- shoulder tufts (wings): one mesh per shoulder
- musket (render stand-in only: the game keeps its own 2-piece musket)

Coordinates are Blender's (Z up, the man faces -Y), in studs. Each piece's origin is where it is
welded: the shako at the top of the head, a tuft at the top of the upper arm.

Colours are material slots here. For Roblox the mesh is exported with a small palette texture
(each slot's faces UV'd onto one colour swatch), so one MeshPart carries every colour.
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

    def add(self, key, fn, matrix=Matrix.Identity(4), **kw):
        tmp = bmesh.new()
        fn(tmp, **kw)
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


def shako(m):
    b = Builder("Shako")
    H = 1.1
    base = -0.2  # sits down over the crown of the head
    # felt body, wider at the top (a stovepipe)
    b.add("felt", cyl, T(0, 0, base + H / 2), r1=0.88, r2=0.92, h=H, seg=24)
    # leather top band and bottom band
    b.add("leather", cyl, T(0, 0, base + H - 0.06), r1=0.935, r2=0.935, h=0.12, seg=24)
    b.add("leather", cyl, T(0, 0, base + 0.05), r1=0.895, r2=0.895, h=0.1, seg=24)
    # peak: a flattened half disc at the front, tipped down
    def peak(bm):
        bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.9, radius2=0.9, depth=0.04)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y > 0.05], context="VERTS")
        bmesh.ops.scale(bm, vec=(1.0, 0.75, 1), verts=bm.verts)
    b.add("leather", peak, T(0, -0.16, base - 0.01) @ R("X", 16))
    # brass plate: a sunburst star on the front, slightly proud of the felt
    def star(bm):
        pts = []
        for i in range(16):
            r = 0.2 if i % 2 == 0 else 0.11
            a = math.pi * 2 * i / 16
            pts.append(bm.verts.new((r * math.cos(a), 0, r * math.sin(a))))
        f = bm.faces.new(pts)
        ext = bmesh.ops.extrude_face_region(bm, geom=[f])
        bmesh.ops.translate(bm, vec=(0, 0.025, 0), verts=[e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)])
    b.add("brass", star, T(0, -0.9, base + 0.5) @ R("X", -3))
    # cockade disc under the pompom
    b.add("facing", cyl, T(0, -0.93, base + H - 0.16) @ R("X", 90), r1=0.1, r2=0.1, h=0.03, seg=12)
    # pompom and plume (a tall tapering stack, slight lean back)
    b.add("pom", sphere, T(0, -0.7, base + H + 0.08), r=0.13)
    # plume: a fan of thin feather blades leaning back a little, fuller at the middle
    for i in range(9):
        a = math.radians(i * 40)
        lean = 6 + (i % 3) * 3
        b.add("plume", sphere, T(0.05 * math.cos(a), -0.7 + 0.05 * math.sin(a), base + H + 0.75)
              @ R("X", lean) @ R("Z", i * 40) @ S(0.07, 0.03, 0.62), r=1.0, u=8, v=6)
    b.add("plume", sphere, T(0, -0.68, base + H + 0.55) @ S(0.11, 0.11, 0.4), r=1.0, u=8, v=6)
    # chinscales down the sides of the face (tied under the chin, out of sight)
    side = [(0.66, -0.1, base + 0.02), (0.63, -0.25, base - 0.4), (0.62, -0.34, base - 0.8)]
    b.add("brass", tube, pts=side, r=0.04)
    b.add("brass", tube, pts=[(-x, y, z) for x, y, z in side], r=0.04)
    # cords: a swag across the front and two tassels on the man's right
    swag = []
    for i in range(13):
        t = i / 12
        a = math.radians(-150 + 120 * t)  # from the right side across the front to the left
        swag.append((0.92 * math.cos(a), 0.92 * math.sin(a), base + 0.72 - 0.25 * math.sin(math.pi * t)))
    b.add("cord", tube, pts=[(-x, y, z) for x, y, z in swag], r=0.025)
    for dx in (0.0, 0.1):
        b.add("cord", tube, pts=[(0.92, 0.1 + dx, base + 0.75), (0.95, 0.12 + dx, base + 0.35)], r=0.022)
        b.add("cord", cyl, T(0.96, 0.12 + dx, base + 0.27), r1=0.06, r2=0.03, h=0.16, seg=8)
    return b.finish(m)


def tuft(m, sign):
    """A shoulder wing: a rounded facings pad over the top of the arm with a fringe hanging off."""
    b = Builder("TuftL" if sign < 0 else "TuftR")
    b.add("facing", sphere, T(0, 0, 0.04) @ S(0.52, 0.5, 0.16), r=1.0)
    b.add("cord", tube, pts=[(0.52 * math.cos(math.radians(a)) * sign, 0.48 * math.sin(math.radians(a)), 0.0)
                             for a in range(-90, 91, 20)], r=0.025)
    for i in range(22):
        a = math.radians(-88 + 176 * i / 21)
        x, y = 0.5 * math.cos(a), 0.47 * math.sin(a)
        b.add("fringe", cyl, T(x * sign, y, -0.14), r1=0.022, r2=0.032, h=0.28, seg=4)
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
    s, ts = shako(m)
    tl, tl_n = tuft(m, -1)
    tr, tr_n = tuft(m, 1)
    mu, mu_n = musket(m)
    return s, tl, tr, mu, {"shako": ts, "tuft": tl_n, "musket_standin": mu_n}
