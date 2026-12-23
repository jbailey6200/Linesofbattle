"""
Preview render of the flat-uniform sample soldier (Blender, headless, Cycles on the CPU).

The body is the R15 block body at its real part sizes (docs/rig/soldier-rig.json), each face
UV-mapped to the classic Shirt/Pants template the way Roblox lays it out, shirt over pants over
skin. The shako and shoulder tufts are built here as ONE mesh each (tools/uniforms/build_kit.py
exports the same geometry). This is a preview, not a Roblox screenshot: Roblox's own lighting and
texture filtering will differ a little.

    /path/to/venv/bin/python tools/uniforms/render_sample.py <shirt.png> <pants.png> <out_dir>
"""

import json
import math
import random
import sys
from pathlib import Path

import bpy  # noqa: I001 (bpy must load before bmesh)
import bmesh
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(HERE))
import build_kit  # noqa: E402

SHIRT, PANTS, OUT = Path(sys.argv[-3]), Path(sys.argv[-2]), Path(sys.argv[-1])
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

SPAN = {"Torso": (1.0, -1.0), "Arm": (1.0, -1.0), "Leg": (-1.0, -3.0)}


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
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    ob.data.materials.append(mat)
    bevel = ob.modifiers.new("b", "BEVEL")
    bevel.width, bevel.segments = 0.02, 2
    return ob


def body_material(name, skin, layers):
    """layers: images drawn bottom to top over the skin colour, each by its alpha."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.85
    col = nt.nodes.new("ShaderNodeRGB")
    col.outputs[0].default_value = (*skin, 1)
    current = col.outputs[0]
    for img in layers:
        t = nt.nodes.new("ShaderNodeTexImage")
        t.image = img
        t.interpolation = "Linear"
        mix = nt.nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        nt.links.new(t.outputs["Alpha"], mix.inputs["Factor"])
        nt.links.new(current, mix.inputs[6])
        nt.links.new(t.outputs["Color"], mix.inputs[7])
        current = mix.outputs[2]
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
    d.line([(76, 80), (104, 76)], fill=hair + (255,), width=6)
    d.line([(152, 76), (180, 80)], fill=hair + (255,), width=6)
    kind = rnd.randint(0, 3)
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


def build_soldier(name, origin, skin, shirt_img, pants_img, seed, scene, kit):
    root = bpy.data.objects.new(name, None)
    scene.collection.objects.link(root)
    root.location = origin
    mats = {
        "shirt": body_material(name + "_shirt", skin, [shirt_img]),
        "both": body_material(name + "_both", skin, [pants_img, shirt_img]),
        "pants": body_material(name + "_pants", skin, [pants_img]),
    }
    for part, (centre, size) in REST.items():
        if part == "Head":
            continue
        kind, rects = region_of(part)
        top, bottom = SPAN[kind]
        y0, y1 = centre[1] + size[1] / 2, centre[1] - size[1] / 2
        v0 = max(0.0, min(1.0, (top - y0) / (top - bottom)))
        v1 = max(0.0, min(1.0, (top - y1) / (top - bottom)))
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
        mat = mats["both"] if kind == "Torso" else mats["shirt" if kind == "Arm" else "pants"]
        ob = make_box(name + part, to_bl(centre), size, uv, mat)
        scene.collection.objects.link(ob)
        ob.parent = root
    # head: skin with our face decal on the front
    centre, size = REST["Head"]
    face = face_image(seed)
    path = OUT / f"_face{seed}.png"
    face.save(path)
    fimg = bpy.data.images.load(str(path))
    hm = body_material(name + "_head", skin, [fimg])
    blank = (0.0, 0.0, 0.001, 0.001)  # a transparent corner of the face image
    uv = {f: blank for f in "BLRUD"}
    uv["F"] = (0, 1, 1, 0)
    head = make_box(name + "Head", to_bl(centre), size, uv, hm)
    head.modifiers["b"].width = 0.12
    head.modifiers["b"].segments = 4
    scene.collection.objects.link(head)
    head.parent = root
    # the merged kit pieces: one shako, two tufts, the musket (stand-in for the game's 2 pieces)
    for key, ob_src, at in kit:
        ob = ob_src.copy()
        scene.collection.objects.link(ob)
        ob.parent = root
        ob.location = at
    return root


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x, scene.render.resolution_y = 1280, 720
    scene.view_settings.view_transform = "Standard"

    world = bpy.data.worlds.new("w")
    scene.world = world
    world.use_nodes = True
    sky = world.node_tree.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "HOSEK_WILKIE" if hasattr(sky, "sky_type") else sky.sky_type
    try:
        sky.sky_type = "HOSEK_WILKIE"
    except TypeError:
        pass
    sky.sun_direction = Vector((0.4, -0.6, 0.6)).normalized()
    bg = world.node_tree.nodes["Background"]
    world.node_tree.links.new(sky.outputs[0], bg.inputs[0])
    bg.inputs[1].default_value = 1.0

    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 3.2
    sun.data.angle = math.radians(8)
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(-35))
    scene.collection.objects.link(sun)

    bpy.ops.mesh.primitive_plane_add(size=400)
    ground = bpy.context.active_object
    gm = flat_material("grass", srgb((70, 112, 52)), 0.95)
    ground.data.materials.append(gm)
    ground.location.z = -3.0

    shirt = bpy.data.images.load(str(SHIRT))
    pants = bpy.data.images.load(str(PANTS))
    shako, tuft_l, tuft_r, musket, tris = build_kit.build_all()
    for ob in (shako, tuft_l, tuft_r, musket):
        bpy.context.scene.collection.objects.unlink(ob) if ob.name in scene.collection.objects else None
    print("TRIANGLES", tris)
    (OUT / "kit-triangles.json").write_text(json.dumps(tris, indent=1))

    head_top = to_bl((0, 1.586 + 0.6, 0))
    kit = [
        ("shako", shako, head_top),
        ("tuftL", tuft_l, to_bl((-1.5, 0.95, 0))),
        ("tuftR", tuft_r, to_bl((1.5, 0.95, 0))),
        ("musket", musket, to_bl((1.5, -0.9, -0.75))),
    ]
    skins = [srgb(c) for c in ((234, 184, 146), (214, 160, 120), (196, 140, 100), (160, 110, 76), (240, 200, 168))]

    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam

    def look(frm, to, lens):
        cam.location = Vector(frm)
        d = Vector(to) - Vector(frm)
        cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
        cam.data.lens = lens

    # 1) one man close up, front three-quarter
    a = build_soldier("A", (0, 0, 0), skins[0], shirt, pants, 3, scene, kit)
    look((4.6, -14.5, 1.6), (0, 0, 0.9), 42)
    scene.render.filepath = str(OUT / "sample-close-front.png")
    bpy.ops.render.render(write_still=True)
    look((1.9, -6.4, 2.0), (0, 0, 1.3), 42)
    scene.render.filepath = str(OUT / "sample-chest.png")
    bpy.ops.render.render(write_still=True)
    # 2) from behind (the default camera is behind the officer)
    look((-4.6, 14.5, 2.0), (0, 0, 0.9), 42)
    scene.render.filepath = str(OUT / "sample-close-back.png")
    bpy.ops.render.render(write_still=True)

    # 3) a line of men: two ranks, offset half a file
    for ob in [a] + list(a.children):
        bpy.data.objects.remove(ob, do_unlink=True)
    n = 0
    for rank in range(2):
        for f in range(10):
            x = (f - 4.5) * 3.0 + (1.5 if rank else 0)
            build_soldier(f"S{n}", (x, rank * 3.2, 0), skins[(f * 3 + rank) % len(skins)], shirt, pants,
                          n + 10, scene, kit)
            n += 1
    look((9, -24, 4.5), (0, 1.5, 0), 40)
    scene.render.filepath = str(OUT / "sample-line.png")
    bpy.ops.render.render(write_still=True)


main()
