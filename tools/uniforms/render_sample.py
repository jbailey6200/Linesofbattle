"""
Preview render of the flat-uniform sample soldier (Blender, headless, Cycles on the CPU).

The body is the R15 block body at its real part sizes (docs/rig/soldier-rig.json), each face
UV-mapped to the classic Shirt/Pants template the way Roblox lays it out, shirt over pants over
skin. The hat, musket and face are stand-ins (build_kit.py). This is a preview, not a Roblox
screenshot: how Roblox itself wraps and filters the pictures must be checked in Studio.

    /path/to/venv/bin/python tools/uniforms/render_sample.py <shirt.png> <pants.png> <out_dir> <front|back|chest|line|colours>
"""

import json
import math
import random
import sys
import tempfile
from pathlib import Path

import bpy  # noqa: I001 (bpy must load before bmesh)
import bmesh
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(HERE))
import build_kit  # noqa: E402

if __name__ == "__main__":
    SHIRT, PANTS, OUT = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3])
    SHOT = sys.argv[4]
    OUT.mkdir(parents=True, exist_ok=True)

rig = json.loads((REPO / "docs/rig/soldier-rig.json").read_text())
PARTS = {p["name"]: p for p in rig["bodyParts"]}

TW, TH = 585, 559
TORSO = {"U": (231, 8, 128, 64), "R": (165, 74, 64, 128), "F": (231, 74, 128, 128),
         "L": (361, 74, 64, 128), "B": (427, 74, 128, 128), "D": (231, 204, 128, 64)}
RIGHT = {"U": (217, 289, 64, 64), "L": (19, 355, 64, 128), "B": (85, 355, 64, 128),
         "R": (151, 355, 64, 128), "F": (217, 355, 64, 128), "D": (217, 485, 64, 64)}
LEFT = {"U": (308, 289, 64, 64), "F": (308, 355, 64, 128), "L": (374, 355, 64, 128),
        "B": (440, 355, 64, 128), "R": (506, 355, 64, 128), "D": (308, 485, 64, 64)}

# Rest pose, Roblox coordinates relative to the root (the rig file has the right arm posed, so the
# right side mirrors the left). R6 spans per region, to place each R15 part on the template.
REST = {
    "UpperTorso": ((0, 0.2, 0), (1.9, 1.6, 0.9)),
    "LowerTorso": ((0, -0.8, 0), (2, 0.4, 1)),
    "Head": ((0, 1.586, 0), (1.196, 1.203, 1.198)),
}
for side, sx in (("Left", -1), ("Right", 1)):
    for n in ("UpperArm", "LowerArm", "Hand"):
        p = PARTS["Left" + n]
        REST[side + n] = ((1.5 * sx, p["cframe"][1], 0), tuple(p["size"]))
    for n in ("UpperLeg", "LowerLeg", "Foot"):
        p = PARTS["Left" + n]
        REST[side + n] = ((0.5 * sx, p["cframe"][1], 0), tuple(p["size"]))

# The rows of the template each R15 part shows, out of 128 (devforum 2566314).
ROWS = {"UpperTorso": (0, 96), "LowerTorso": (96, 128), "Arm": (0, 64), "LowerArm": (64, 112), "Hand": (112, 128),
        "Leg": (0, 64), "LowerLeg": (64, 112), "Foot": (112, 128)}


# Colour schemes: coat, facings, trousers, hat, cords, plume. The same two pictures for all.
LOOKS = [
    ((176, 34, 38), (38, 88, 60), (206, 206, 204), (34, 34, 37), (236, 234, 226), (38, 88, 56)),
    ((44, 60, 122), (190, 38, 42), (232, 230, 222), (34, 34, 37), (200, 40, 44), (200, 40, 44)),
    ((228, 226, 216), (60, 110, 170), (228, 226, 216), (34, 34, 37), (226, 180, 60), (240, 200, 60)),
    ((58, 92, 62), (30, 30, 32), (96, 98, 104), (62, 78, 58), (30, 30, 32), (30, 30, 32)),
    ((124, 88, 58), (226, 206, 160), (120, 98, 76), (120, 90, 62), (226, 206, 160), (236, 234, 226)),
    ((50, 48, 58), (222, 170, 60), (64, 74, 120), (150, 34, 40), (222, 170, 60), (236, 234, 226)),
]


def region_of(name):
    if "Torso" in name:
        return "Torso", TORSO
    if "Arm" in name or "Hand" in name:
        return "Arm", RIGHT if name.startswith("Right") else LEFT
    return "Leg", RIGHT if name.startswith("Right") else LEFT


def to_bl(v):
    """Roblox (x, y, z) -> Blender: X = -x, Y = z, Z = y (front of the man = -Y)."""
    return Vector((-v[0], v[2], v[1]))


def uv_rect(rect, v0=0.0, v1=1.0):
    x, y, w, h = rect
    top, bot = y + h * v0, y + h * v1
    return (x / TW, 1 - top / TH, (x + w) / TW, 1 - bot / TH)  # (u0, vTop, u1, vBottom)


def make_box(name, centre, size, faces_uv, mat):
    """faces_uv: dict face -> (u0, vTop, u1, vBot) as seen by a viewer looking at that face."""
    sx, sy, sz = size[0] / 2, size[2] / 2, size[1] / 2  # Blender X, Y(depth), Z(up)
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new()
    c = Vector(centre)

    def quad(corners, uv):
        # corners in order: top-left, top-right, bottom-right, bottom-left (as the viewer sees it)
        vs = [bm.verts.new(c + Vector(p)) for p in corners]
        f = bm.faces.new(vs)
        u0, vt, u1, vb = uv
        for loop, (u, v) in zip(f.loops, ((u0, vt), (u1, vt), (u1, vb), (u0, vb))):
            loop[uvl].uv = (u, v)

    # Viewer's left/right per face (see the docstring of render_sample for the derivation).
    # Front (-Y): left = -X (the man's right). Back (+Y): left = +X.
    quad([(-sx, -sy, sz), (sx, -sy, sz), (sx, -sy, -sz), (-sx, -sy, -sz)], faces_uv["F"])
    quad([(sx, sy, sz), (-sx, sy, sz), (-sx, sy, -sz), (sx, sy, -sz)], faces_uv["B"])
    # Man's right side (-X): viewer's right = front.
    quad([(-sx, sy, sz), (-sx, -sy, sz), (-sx, -sy, -sz), (-sx, sy, -sz)], faces_uv["R"])
    # Man's left side (+X): viewer's left = front.
    quad([(sx, -sy, sz), (sx, sy, sz), (sx, sy, -sz), (sx, -sy, -sz)], faces_uv["L"])
    # Top: image bottom = front, image left = the man's right (-X).
    quad([(-sx, sy, sz), (sx, sy, sz), (sx, -sy, sz), (-sx, -sy, sz)], faces_uv["U"])
    # Bottom: image top = front.
    quad([(-sx, -sy, -sz), (sx, -sy, -sz), (sx, sy, -sz), (-sx, sy, -sz)], faces_uv["D"])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)  # joined, so the edges can be rounded
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    bevel = ob.modifiers.new("b", "BEVEL")
    bevel.width, bevel.segments = 0.02, 2
    return ob


def body_material(name, colour, layers):
    """layers, bottom to top over the part's colour: (image, dye), each by its transparency."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85

    def mix(kind, factor, a, b):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type, n.blend_type = "RGBA", kind
        for socket, v in ((n.inputs["Factor"], factor), (n.inputs[6], a), (n.inputs[7], b)):
            if isinstance(v, bpy.types.NodeSocket):
                nt.links.new(v, socket)
            else:
                socket.default_value = v
        return n.outputs[2]
    current = (*colour, 1)
    for img, dye in layers:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        current = mix("MIX", t.outputs["Alpha"], current, mix("MULTIPLY", 1.0, t.outputs["Color"], (*dye, 1)))
    nt.links.new(current, bsdf.inputs["Base Color"])
    return m


def flat_material(name, rgb, rough=0.7, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    return m


def srgb(c):
    def f(x):
        x /= 255
        return x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4
    return tuple(f(v) for v in c)


def face_image(seed):
    """Our own face decal: classic-style eyes and brows, a mouth, a moustache or sideburns."""
    from PIL import Image, ImageDraw
    rnd = random.Random(seed)
    im = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    hair = rnd.choice([(28, 20, 14), (52, 34, 22), (74, 48, 28), (90, 40, 22)])
    d.ellipse([82, 92, 98, 116], fill=(20, 20, 20, 255))
    d.ellipse([158, 92, 174, 116], fill=(20, 20, 20, 255))
    if seed is not None:
        d.line([(76, 80), (104, 76)], fill=hair + (255,), width=6)
        d.line([(152, 76), (180, 80)], fill=hair + (255,), width=6)
    kind = rnd.randint(0, 3) if seed is not None else None  # None: a plain face
    # moustaches as curved shapes (stand-ins: the game keeps its own face and moustache meshes)
    if kind == 0:  # handlebar, curled up at the ends
        d.polygon([(128, 142), (100, 146), (80, 140), (70, 128), (78, 134), (96, 150), (128, 156),
                   (160, 150), (178, 134), (186, 128), (176, 140), (156, 146)], fill=hair + (255,))
    elif kind == 1:  # walrus, drooping over the lip
        d.polygon([(128, 138), (96, 142), (88, 164), (100, 160), (128, 156), (156, 160), (168, 164),
                   (160, 142)], fill=hair + (255,))
    elif kind == 2:  # mutton chops joined to a moustache
        d.polygon([(4, 70), (24, 70), (30, 150), (100, 146), (128, 140), (156, 146), (226, 150),
                   (232, 70), (252, 70), (250, 176), (180, 162), (128, 158), (76, 162), (6, 176)], fill=hair + (255,))
    d.arc([104, 160, 152, 196], 20, 160, fill=(30, 20, 20, 255), width=5)
    return im


def build_soldier(name, origin, skin, shirt_img, pants_img, seed, scene, kit, look):
    root = bpy.data.objects.new(name, None)
    scene.collection.objects.link(root)
    root.location = origin
    coat, facings, trousers, felt, trim, plume = (srgb(c) for c in look)
    white = (1, 1, 1)
    top, under = (shirt_img, facings), (pants_img, white)
    mats = {
        "Torso": body_material(name + "_torso", coat, [under, top]),
        "Arm": body_material(name + "_arm", coat, [top]),
        "Hand": body_material(name + "_hand", skin, [top]),
        "Leg": body_material(name + "_leg", trousers, [under]),
    }
    for part, (centre, size) in REST.items():
        if part == "Head":
            continue
        kind, rects = region_of(part)
        short = part.replace("Left", "").replace("Right", "").replace("UpperArm", "Arm").replace("UpperLeg", "Leg")
        v0, v1 = (r / 128 for r in ROWS[short])
        uv = {}
        for f in ("F", "B", "L", "R"):
            uv[f] = uv_rect(rects[f], v0, v1)
        # Ends: the real U/D image on the first/last part of a chain, a row of the front elsewhere.
        uv["U"] = uv_rect(rects["U"]) if v0 <= 0.01 else uv_rect(rects["F"], v0, v0 + 0.01)
        uv["D"] = uv_rect(rects["D"]) if v1 >= 0.99 else uv_rect(rects["F"], v1 - 0.01, v1)
        # R15 upper and lower limbs overlap at the elbow and knee with coplanar sides; the lower
        # part is drawn a hair thinner so the renderer doesn't flicker between the two.
        if part.endswith(("LowerArm", "LowerLeg")):
            size = (size[0] * 0.985, size[1], size[2] * 0.985)
        mat = mats["Hand" if "Hand" in part else kind]
        ob = make_box(name + part, to_bl(centre), size, uv, mat)
        scene.collection.objects.link(ob)
        ob.parent = root
    # head: skin with our face decal on the front
    centre, size = REST["Head"]
    face = face_image(seed)
    path = Path(tempfile.gettempdir()) / f"_face{seed}.png"
    face.save(path)
    fimg = bpy.data.images.load(str(path))
    hm = body_material(name + "_head", skin, [(fimg, white)])
    blank = (0.0, 0.0, 0.001, 0.001)  # a transparent corner of the face image
    uv = {f: blank for f in "BLRUD"}
    uv["F"] = (0, 1, 1, 0)
    head = make_box(name + "Head", to_bl(centre), size, uv, hm)
    head.modifiers["b"].width = 0.12
    head.modifiers["b"].segments = 4
    scene.collection.objects.link(head)
    head.parent = root
    for key, ob_src, at in kit:
        ob = ob_src.copy()
        scene.collection.objects.link(ob)
        ob.parent = root
        ob.location = at
        for slot in ob.material_slots:  # the hat's dye slots
            dye = {"kit_felt": felt, "kit_cord": trim, "kit_plume": plume, "kit_brass": None}.get(slot.material.name)
            if dye:
                slot.link = "OBJECT"
                slot.material = flat_material(name + slot.name, dye, 0.85)
    return root


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (0.42, 0.62, 0.9, 1)
    bg.inputs[1].default_value = 0.75
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.6
    sun.data.angle = math.radians(3)
    toward = Vector((-0.5, 0.9 if SHOT == "back" else -0.9, 1.0))  # light from the viewer's side
    sun.rotation_euler = toward.to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)

    bpy.ops.mesh.primitive_plane_add(size=400)
    ground = bpy.context.active_object
    ground.data.materials.append(flat_material("grass", srgb((92, 128, 62)), 0.95))
    ground.location.z = -3.0

    shirt = bpy.data.images.load(str(SHIRT))
    pants = bpy.data.images.load(str(PANTS))
    shako, musket = build_kit.build_all()
    for ob in (shako, musket):
        scene.collection.objects.unlink(ob)
    kit = [("shako", shako, to_bl((0, 2.187, 0))), ("musket", musket, to_bl((1.5, -0.9, -0.68)))]
    skins = [srgb(c) for c in ((234, 184, 146), (214, 160, 120), (196, 140, 100), (160, 110, 76), (240, 200, 168))]

    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam

    def look(frm, to, lens):
        cam.location = Vector(frm)
        d = Vector(to) - Vector(frm)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens

    if SHOT == "colours":
        for n, look_ in enumerate(LOOKS):
            build_soldier(f"C{n}", ((n - 2.5) * 4.6, 0, 0), skins[n % len(skins)], shirt, pants, n + 40, scene, kit, look_)
        look((-2.5, -27, 2.6), (0.2, 0, 0.1), 33)
    elif SHOT == "line":
        for n in range(20):
            rank, f = divmod(n, 10)
            x = (f - 4.5) * 3.6 + (1.8 if rank else 0)
            build_soldier(f"S{n}", (x, rank * 4.0, 0), skins[(f * 3 + rank) % len(skins)], shirt, pants, n + 10, scene, kit, LOOKS[0])
        look((-17, -17, 3.2), (-3, 1.5, 0.0), 42)
    else:
        build_soldier("A", (0, 0, 0), skins[0], shirt, pants, 3, scene, kit, LOOKS[0])
        if SHOT == "front":
            look((-5.5, -14.5, 2.2), (0, 0, 0.05), 46)
        elif SHOT == "back":
            look((-5.5, 14.5, 2.2), (0, 0, 0.05), 46)
        else:
            look((2.6, -6.2, 1.6), (0, 0, 0.75), 45)
    scene.render.filepath = str(OUT / f"sample-{SHOT}.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
