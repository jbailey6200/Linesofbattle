"""
The weapons and extras of the Arms tab (Dec 23), modelled here from nothing: one mesh each, coloured by one
small palette picture they all share, so a weapon is one part on a man. Lengths are in studs before the
game's own musket scale (KeyClips.MUSKET_SCALE). Muzzle or point at -Y (Roblox -Z), up is +Z, the grip at 0.

    python tools/arms/build_arms.py <out_dir> [pictures]

Writes <out_dir>/<id>.fbx and a palette picture per finish, fin_*.png; with "pictures" also <id>.png, rendered from those same meshes.
"""

import math
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Matrix, Vector

OUT = Path(sys.argv[1])
PALETTE = {"wood": (104, 62, 36), "dark": (66, 40, 26), "steel": (176, 182, 190), "iron": (92, 96, 104), "brass": (206, 160, 70),
           "leather": (52, 42, 38), "paper": (226, 214, 186), "red": (150, 34, 36), "white": (232, 228, 214), "black": (30, 30, 34)}
KEYS = list(PALETTE)
# A finish is the same mesh with another palette picture.
FINISHES = {
    "fin_plain": {},
    "fin_black": {"wood": (40, 34, 32), "dark": (34, 30, 30), "steel": (64, 68, 76), "iron": (46, 50, 58), "brass": (88, 92, 100)},
    "fin_white": {"wood": (222, 216, 202), "dark": (222, 216, 202), "steel": (196, 202, 210), "iron": (150, 156, 166), "brass": (206, 160, 70)},
    "fin_red": {"wood": (132, 22, 28), "dark": (132, 22, 28), "steel": (186, 192, 200), "iron": (92, 96, 104), "brass": (214, 170, 78)},
    "fin_gilt": {"wood": (196, 138, 40), "dark": (196, 138, 40), "steel": (240, 200, 104), "iron": (150, 100, 34), "brass": (252, 232, 170)},
    "fin_veteran": {"wood": (74, 46, 30), "dark": (74, 46, 30), "steel": (176, 128, 62), "iron": (112, 84, 50), "brass": (206, 160, 80)},
    "fin_elite": {"wood": (28, 48, 104), "dark": (28, 48, 104), "steel": (200, 208, 220), "iron": (120, 128, 146), "brass": (232, 188, 88)},
}


class Mesh:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def paint(self, faces, colour):
        u = (KEYS.index(colour) + 0.5) / 16
        for f in faces:
            for loop in f.loops:
                loop[self.uv].uv = (u, 0.5)

    def slab(self, outline, thick, colour, x=0.0, taper=0.0):
        """A side outline [(y, z)...] given thickness across x, its edges cut back by taper."""
        rings = []
        for px, inset in ((-thick / 2, taper), (-thick / 2 + taper, 0), (thick / 2 - taper, 0), (thick / 2, taper)) if taper else ((-thick / 2, 0), (thick / 2, 0)):
            n = len(outline)
            ring = []
            for i, (y, z) in enumerate(outline):
                a, b = Vector(outline[i - 1]), Vector(outline[(i + 1) % n])
                p = Vector((y, z))
                e = ((p - a).normalized() + (b - p).normalized())
                inward = Vector((-e.y, e.x)).normalized() if e.length > 1e-6 else Vector((0, 0))
                q = p + inward * inset
                ring.append(self.bm.verts.new((x + px, q.x, q.y)))
            rings.append(ring)
        faces = [self.bm.faces.new(rings[0]), self.bm.faces.new(rings[-1][::-1])]
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(len(r0)):
                j = (i + 1) % len(r0)
                faces.append(self.bm.faces.new((r0[i], r1[i], r1[j], r0[j])))
        self.paint(faces, colour)

    def tube(self, points, colour, sides=8, squash=1.0):
        """A round bar through [(x, y, z, radius)...]."""
        rings = []
        for i, (x, y, z, r) in enumerate(points):
            a, b = Vector(points[max(i - 1, 0)][:3]), Vector(points[min(i + 1, len(points) - 1)][:3])
            q = (b - a).to_track_quat("Z", "X").to_matrix()
            rings.append([self.bm.verts.new(Vector((x, y, z)) + q @ Vector((math.cos(t) * r, math.sin(t) * r * squash, 0)))
                          for t in (2 * math.pi * (k + 0.5) / sides for k in range(sides))])
        faces = [self.bm.faces.new(rings[0][::-1]), self.bm.faces.new(rings[-1])]
        for r0, r1 in zip(rings, rings[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                faces.append(self.bm.faces.new((r0[i], r0[j], r1[j], r1[i])))
        self.paint(faces, colour)

    def box(self, x, y, z, sx, sy, sz, colour):
        self.slab([(y - sy / 2, z - sz / 2), (y + sy / 2, z - sz / 2), (y + sy / 2, z + sz / 2), (y - sy / 2, z + sz / 2)], sx, colour, x)

    def object(self, name, material):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        data = bpy.data.meshes.new(name)
        self.bm.to_mesh(data)
        self.bm.free()
        ob = bpy.data.objects.new(name, data)
        data.materials.append(material)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def gun(length, wood="wood", metal="steel", bands=3, stock=1.0, bore=0.075, full=True, patch=False, trim="brass"):
    """length: butt to muzzle. stock: how deep the wood is. full: wood to the muzzle, else half stocked."""
    m = Mesh()
    butt, muzzle = 1.25, 1.25 - length
    fore = muzzle + (0.28 if full else (length * 0.38))
    d = stock
    m.slab([(butt, 0.02), (butt - 0.03, -0.52 * d), (0.62, -0.36 * d), (0.22, -0.2 * d), (-0.1, -0.2 * d), (-0.62, -0.17 * d),
            (fore + 0.12, -0.11), (fore, -0.05), (fore, 0.05), (-0.42, 0.07), (-0.05, 0.05), (0.3, -0.03), (0.72, -0.01)][::-1], 0.2 * d ** 0.5, wood, 0, 0.045)
    m.slab([(butt + 0.03, 0.03), (butt, -0.53 * d), (butt - 0.05, -0.52 * d), (butt - 0.03, 0.03)][::-1], 0.17 * d ** 0.5, trim)
    # barrel, breech to muzzle, and the ramrod under it
    m.tube([(0, -0.3, 0.09, bore * 1.45), (0, -0.9, 0.09, bore * 1.15), (0, muzzle, 0.09, bore)], metal, 8)
    m.tube([(0, muzzle - 0.005, 0.09, bore * 0.6), (0, muzzle + 0.02, 0.09, bore * 0.6)], "black", 6)
    m.tube([(0, -1.0, -0.115, 0.022), (0, muzzle + 0.1, -0.075, 0.022)], metal, 4)
    for k in range(bands):
        y = -0.95 + (fore + 0.1 + 0.95) * (k + 0.55) / bands if full else -0.9 + (fore + 0.95) * (k + 1) / bands
        m.tube([(0, y - 0.045, 0.02, 0.15), (0, y + 0.045, 0.02, 0.15)], trim, 8)
    # lock on the right side (x < 0 with the muzzle at -Y and up +Z), trigger guard
    s = -0.115
    m.slab([(0.12, -0.08), (0.05, 0.04), (-0.5, 0.05), (-0.56, -0.05), (-0.3, -0.1)], 0.04, "iron", s)
    m.slab([(0.02, 0.0), (0.06, 0.16), (0.02, 0.27), (-0.12, 0.3), (-0.14, 0.24), (-0.05, 0.2), (-0.06, 0.02)], 0.05, "iron", s - 0.03)
    m.slab([(-0.24, 0.07), (-0.3, 0.29), (-0.35, 0.29), (-0.42, 0.07)], 0.07, "iron", s - 0.02)
    for a, b in (((0.3, -0.19), (0.12, -0.34)), ((0.12, -0.34), (-0.12, -0.34)), ((-0.12, -0.34), (-0.3, -0.19))):
        m.tube([(0, a[0], a[1], 0.025), (0, b[0], b[1], 0.025)], trim, 4)
    m.tube([(0, 0.02, -0.17, 0.018), (0, 0.05, -0.29, 0.018)], "iron", 4)
    if patch:
        m.slab([(1.08, -0.1), (1.06, -0.36), (0.72, -0.27), (0.72, -0.12)], 0.02, "brass", s)
    return m


def socket_bayonet():
    m = Mesh()
    m.tube([(0, 0.35, 0, 0.1), (0, -0.1, 0, 0.1)], "steel", 8)
    m.tube([(0, 0.0, -0.08, 0.035), (0, -0.12, -0.2, 0.035), (0, -0.25, -0.22, 0.04)], "steel", 6)
    m.tube([(0, -0.22, -0.22, 0.075), (0, -1.0, -0.2, 0.055), (0, -1.75, -0.18, 0.004)], "steel", 3)
    return m


def sword_bayonet():
    m = Mesh()
    m.slab([(0.62, 0.1), (0.66, -0.06), (0.56, -0.13), (0.4, -0.06), (0.05, -0.08), (0.02, 0.08), (0.4, 0.08)][::-1], 0.12, "brass", 0, 0.03)
    m.slab([(0.05, 0.2), (0.05, -0.24), (-0.03, -0.24), (-0.03, 0.2)][::-1], 0.1, "brass")
    m.slab([(-0.03, 0.07), (-0.03, -0.1), (-1.6, -0.09), (-1.95, 0.07)], 0.05, "steel", 0, 0.018)
    return m


def sword(curved):
    m = Mesh()
    m.tube([(0, 0.62, 0.0, 0.075), (0, 0.3, 0.02, 0.085), (0, 0.02, 0.0, 0.07)], "leather", 6, 0.8)
    m.tube([(0, 0.72, 0.0, 0.05), (0, 0.6, 0.0, 0.1)], "brass", 6)
    if curved:
        guard = [(0.66, -0.03), (0.6, -0.28), (0.3, -0.36), (0.02, -0.2), (-0.02, 0.18)]
        spine = [(0, 0.06), (-0.8, 0.12), (-1.6, 0.05), (-2.3, -0.16), (-2.85, -0.46)]
        edge = [(-2.45, -0.36), (-1.6, -0.1), (-0.8, -0.03), (0, -0.07)]
    else:
        guard = [(0.66, -0.03), (0.58, -0.3), (0.3, -0.38), (0.02, -0.3), (-0.02, 0.24)]
        spine = [(0, 0.085), (-1.5, 0.08), (-3.0, 0.05), (-3.25, -0.02)]
        edge = [(-3.0, -0.085), (-1.5, -0.1), (0, -0.105)]
    for a, b in zip(guard, guard[1:]):
        m.tube([(0, a[0], a[1], 0.035), (0, b[0], b[1], 0.035)], "brass", 5)
    if not curved:
        m.tube([(0, 0.0, -0.06, 0.24), (0, -0.05, -0.06, 0.2)], "brass", 10)
    m.slab(spine + edge, 0.06, "steel", 0, 0.02)
    return m


def boots():
    m = Mesh()
    for x, y in ((-0.34, 0.12), (0.34, -0.06)):
        m.slab([(y + 0.36, -0.9), (y + 0.32, 0.75), (y - 0.28, 0.75), (y - 0.26, -0.35), (y - 0.75, -0.6), (y - 0.8, -0.9)], 0.5, "leather", x, 0.07)
        m.slab([(y + 0.38, -1.0), (y + 0.38, -0.9), (y - 0.82, -0.9), (y - 0.82, -1.0)], 0.5, "black", x)
        m.box(x, y + 0.02, 0.66, 0.54, 0.68, 0.24, "wood")
        m.box(x, y - 0.3, -0.42, 0.54, 0.09, 0.09, "brass")
    return m


def cartridge_box():
    m = Mesh()
    m.box(0, 0, -0.1, 1.5, 0.5, 0.9, "leather")
    m.slab([(0.3, 0.36), (0.3, 0.44), (-0.26, 0.44), (-0.36, 0.3), (-0.36, -0.4), (-0.28, -0.46), (-0.27, 0.34)], 1.62, "black")
    m.tube([(0, -0.36, -0.02, 0.2), (0, -0.4, -0.02, 0.17)], "brass", 12)
    for k in range(5):
        m.tube([(-0.5 + k * 0.25, 0.42, 0.2, 0.09), (-0.5 + k * 0.25, 0.42, 0.78, 0.09)], "paper", 8)
    m.box(0, 0.42, -0.1, 1.4, 0.3, 0.75, "wood")
    return m


def drill_book():
    m = Mesh()
    m.box(0, 0.05, 0, 1.3, 0.3, 1.7, "paper")
    for y in (-0.13, 0.23):
        m.box(0.03, y, 0, 1.44, 0.07, 1.84, "red")
    m.box(-0.68, 0.05, 0, 0.08, 0.42, 1.84, "red")
    m.box(0.02, -0.17, 0.32, 0.8, 0.02, 0.1, "brass")
    m.box(0.02, -0.17, 0.12, 0.55, 0.02, 0.07, "brass")
    m.tube([(0.3, -0.18, -0.95, 0.045), (0.3, -0.18, -0.7, 0.045)], "white", 4)
    return m


ITEMS = {
    "wpn_musket_line": lambda: gun(5.6, "wood", "steel", 3),
    "wpn_musket_short": lambda: gun(4.5, "wood", "steel", 2, 0.95, trim="steel"),
    "wpn_musket_long": lambda: gun(6.5, "dark", "steel", 4, 1.0),
    "wpn_rifle": lambda: gun(4.4, "wood", "iron", 2, 1.2, 0.105, True, True),
    "wpn_rifle_long": lambda: gun(5.9, "dark", "iron", 3, 0.95, 0.085, False, True),
    "wpn_musket_light": lambda: gun(4.9, "dark", "steel", 2, 0.85, 0.068, True, False, "steel"),
    "side_bayonet": socket_bayonet,
    "side_sword_bayonet": sword_bayonet,
    "side_sabre": lambda: sword(True),
    "side_heavy_sword": lambda: sword(False),
    "eq_boots": boots,
    "eq_cartridge_box": cartridge_box,
    "eq_drill_book": drill_book,
}


def palette(finish="fin_plain"):
    colours = PALETTE | FINISHES[finish]
    img = bpy.data.images.new(finish, 16 * 4, 4)
    px = []
    for _ in range(4):
        for k in range(16):
            c = colours[KEYS[k]] if k < len(KEYS) else (255, 0, 255)
            px += [c[0] / 255, c[1] / 255, c[2] / 255, 1] * 4
    img.pixels = px
    img.filepath_raw, img.file_format = str(OUT / f"{finish}.png"), "PNG"
    img.save()
    mat = bpy.data.materials.new("arms")
    mat.use_nodes = True
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image, tex.interpolation = img, "Closest"
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.5
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def build(name, material):
    return ITEMS[name]().object(name, material)


def picture(ob, finish="fin_plain"):
    s = bpy.context.scene
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", 24, True
    s.view_settings.view_transform = "Standard"
    s.render.film_transparent = True
    s.world = s.world or bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.8, 0.85, 1, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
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
    aspect = s.render.resolution_x / s.render.resolution_y
    longest = 6.6 if ob.name.startswith("wpn_") else 0  # guns keep their true sizes beside each other
    cam.data.ortho_scale = max(hi.x - lo.x, (hi.y - lo.y) * aspect, longest) * 1.04
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 3, 0.1
    sun.rotation_euler = Vector((-0.8, -0.5, 1.0)).to_track_quat("Z", "Y").to_euler()
    s.collection.objects.link(sun)
    s.render.filepath = str(OUT / (f"{ob.name}.png" if finish == "fin_plain" else f"{ob.name}@{finish}.png"))
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name in ITEMS:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        ob = build(name, palette())
        print(name, "triangles", sum(len(p.vertices) - 2 for p in ob.data.polygons))
        bpy.ops.export_scene.fbx(filepath=str(OUT / f"{name}.fbx"), object_types={"MESH"}, add_leaf_bones=False)
        if "pictures" in sys.argv[2:]:
            picture(ob)
            for finish in FINISHES:
                if finish != "fin_plain" and not name.startswith("eq_"):
                    bpy.ops.wm.read_factory_settings(use_empty=True)
                    picture(build(name, palette(finish)), finish)
