"""
Pictures of a mortar's crew at their drill (crew.py), in the game's own uniforms and with its own models. Needs bpy.

    python tools/guns/crew_render.py <out prefix> <mortar|teninch|royal> <view> <w> <h> <samples> <clip:t> ...

A marching clip may run on past its end: the grass goes by. view: side, front, back, or ex,ey,ez,ax,ay,az,lens (from where, at what, in the gun's space). A film: many clip:t.
"""

import os
import sys
import tempfile
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parent
sys.path[:0] = [str(HERE), str(TOOLS / "anim")]
OUT, GUN, VIEW, W, H, SAMPLES, *JOBS = sys.argv[1:]
import crew  # noqa: E402
from rig import T, X, nrm, rot  # noqa: E402

AXES = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # the game's way up to Blender's
VIEWS = {"side": (15, 5, -3, 0, 2, 1.5, 32), "front": (-10, 5.5, -13, 0, 2, 1, 34), "back": (-10, 6, 15, 0, 2, 1.5, 34)}
TOOL = {"staff": "gun_sponge", "portfire": "gun_portfire", "shell": "mortar_shell", "powder": "mortar_powder", "plumb": "mortar_plumb", "bar": "mortar_bar"}
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def put(ob, points):
    for v, q in zip(ob.data.vertices, points):
        v.co = q
    ob.data.update()
    ob.parent = None


def move(ob, t, size=1.0):
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = AXES @ t.R * size, AXES @ t.p
    ob.matrix_world = Matrix(m.tolist())


def material(name, colour=None, picture=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.85
    if picture:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = bpy.data.images.load(str(picture), check_existing=True)
        m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = (*colour, 1)
    return m


# ---- the pieces
paint = material("paint", picture=HERE / "game" / ("gun_paint_green.png" if GUN == "mortar" else "gun_paint_grey.png"))


def piece(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=str(HERE / "game" / f"{name}.fbx"))
    bpy.context.view_layer.update()
    ob = next(o for o in bpy.data.objects if o not in before and o.type == "MESH")
    put(ob, [(-p.x, p.z, p.y) for p in [ob.matrix_world @ v.co for v in ob.data.vertices]])
    ob.data.materials.clear()
    ob.data.materials.append(paint)
    return ob


import assemble  # noqa: E402

M = assemble.MORTARS[GUN]
D = crew.drills()[GUN]
bed, barrel = piece(M["bed"]), piece(M["barrel"])
box = piece("mortar_royal_box") if GUN == "royal" else None
men = list(dict.fromkeys(m for _, who in D.clips.values() for m in who))
held = {m: {k: piece("mortar_royal_shell" if k == "shell" and GUN == "royal" else n) for k, n in TOOL.items()} for m in men}

# ---- the men, as render_variants.py dresses them
R = TOOLS / "uniforms"
keep = sys.argv
sys.argv = ["x", str(R / "out"), str(R / "game"), tempfile.gettempdir(), "none"]
ns = {"__name__": "u"}
exec((R / "render_variants.py").read_text().split("OUT.mkdir(parents")[0].replace("Path(__file__)", f'Path("{R / "render_variants.py"}")'), ns)
sys.argv = keep
tempfile.tempdir = tempfile.mkdtemp()
BLUE, RED, WHITE, BLACK, GOLD = (44, 60, 122), (176, 34, 38), (236, 234, 226), (34, 34, 37), (222, 182, 52)
body = {}
for i, m in enumerate(men):
    before = set(bpy.data.objects)
    ns["soldier"](scene, "spot", 0, "closed-double-no-belts", "shako-flared", "cross-belts", ns["SKINS"][i % len(ns["SKINS"])], (BLUE, RED, WHITE, BLACK, GOLD, RED), 0, 0, dict(cord=GOLD, plume=RED, felt=BLACK, strap=WHITE))
    bpy.context.view_layer.update()
    REST = ns["rs"].REST
    body[m] = []
    for ob in [o for o in bpy.data.objects if o not in before and o.type == "MESH"]:
        name = ob.name.split(".")[0]
        part = next((p for p in sorted(REST, key=len, reverse=True) if name.endswith(p)), None)
        at = [ob.matrix_world @ v.co for v in ob.data.vertices]
        part = part or ("Head" if sum(v.z for v in at) / len(at) > 1 else "UpperTorso")
        c = REST[part][0]
        put(ob, [(-q.x - c[0], q.z - c[1], q.y - c[2]) for q in at])
        body[m].append((ob, part))

# ---- the place and the light
bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, 0))
bpy.context.object.data.materials.append(material("grass", (0.09, 0.17, 0.05)))
tufts = []
shade = [material(f"tuft{k}", c) for k, c in enumerate(((0.05, 0.11, 0.03), (0.12, 0.2, 0.06)))]
random = np.random.default_rng(4)
for k in range(260):
    bpy.ops.mesh.primitive_cone_add(vertices=5, radius1=0.22, radius2=0, depth=0.5)
    bpy.context.object.data.materials.append(shade[k % 2])
    tufts.append((bpy.context.object, random.uniform((-28, -30), (28, 30))))
world = bpy.data.worlds.new("w")
scene.world, world.use_nodes = world, True
world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.58, 0.75, 1)
world.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sun = bpy.data.lights.new("s", "SUN")
sun.energy, sun.angle = 4.2, 0.05
lamp = bpy.data.objects.new("s", sun)
lamp.rotation_euler = (0.75, -0.5, -0.25)
scene.collection.objects.link(lamp)
lens = bpy.data.cameras.new("c")
camera = bpy.data.objects.new("c", lens)
scene.collection.objects.link(camera)
scene.camera = camera
v = VIEWS.get(VIEW) or tuple(map(float, VIEW.split(",")))
eye, to = np.array(v[:3], float), np.array(v[3:6], float)
f = nrm(eye - to)
r = nrm(np.cross((0, 1, 0), f))
move(camera, T(np.stack([r, np.cross(f, r), f], 1), eye))
lens.lens = v[6]
s = scene.render
s.engine, scene.cycles.device, scene.cycles.samples = "CYCLES", "CPU", int(SAMPLES)
scene.cycles.use_denoising, scene.cycles.max_bounces = True, 3
scene.view_settings.view_transform = "Standard"
s.use_persistent_data = True
s.resolution_x, s.resolution_y = int(W), int(H)
s.image_settings.file_format, s.image_settings.quality = "JPEG", 90

solved = {}
gone = 0  # studs marched
for i, job in enumerate(JOBS):
    clip, t = job.split(":")
    t = float(t)
    if clip in D.paces:
        far = D.paces[clip] / D.clips[clip][0]
        gone, t = max(gone, t * far), t % D.clips[clip][0]
    for ob, (x, z) in tufts:
        ob.location = AXES @ (x, 0.2, (z + gone + 30) % 60 - 30)
    who = D.clips[clip][1]
    for m in men:
        if m in who and (clip, m) not in solved:
            solved[clip, m] = crew.solved(D, clip, m)
        frames = solved.get((clip, m))
        frame = frames[min(round(t * crew.FPS), len(frames) - 1)] if frames else None
        for ob, part in body[m]:
            ob.hide_render = frame is None
            if frame:
                move(ob, crew.body(frame[0]) * frame[1][part])
        for kind, ob in held[m].items():
            shown = frame is not None and frame[2] is not None and frame[3] == kind
            ob.hide_render = not shown
            if shown:
                move(ob, crew.body(frame[0]) * frame[2])
    back, turn, lift, tube = D.track(clip, t)
    up, at = 0, None
    if clip in D.carried:
        up, turn, *at = D.carried[clip](t)
    base = T(rot(np.array((0, 1, 0)), turn), (0, up, back))
    move(bed, base)
    move(barrel, base * T(rot(X, tube), D.trunnion))
    if box:
        move(box, T(np.eye(3), at or (-4.6, 0, 1.9)))
    s.filepath = os.path.abspath(f"{OUT}{i:03d}.jpg")
    bpy.ops.render.render(write_still=True)
