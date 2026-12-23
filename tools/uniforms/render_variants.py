"""
Every coat cut and hat side by side in one colour scheme, from the files the game uses: the FBX and
texture build_game.py wrote, loaded back in, and the Shirt and Pants pictures. Nothing here is modelled
for the picture except the stands. The musket and the face are left out: the game's own are on Roblox.

    /path/to/venv/bin/python tools/uniforms/render_variants.py <pictures_dir> <game_dir> <out_dir> <coats|backs|hats|hatbacks|hat:NAME>

pictures_dir holds what draw_uniform.py wrote. Roblox's own lighting will differ a little.
"""

import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hats  # noqa: E402
import render_sample as rs  # noqa: E402

PICS, GAME, OUT, SHOT = Path(sys.argv[1]), Path(sys.argv[2]), Path(sys.argv[3]), sys.argv[4]
# coat, hat, and what is worn over it
# coat pictures, hat, and what is worn over the coat
COATS = [("line-infantry", "shako-flared", "knapsack"), ("closed-single", "bearskin", "knapsack"),
         ("closed-double", "shako-scooped", "knapsack"), ("closed-double-no-belts", "bicorne", "sash"),
         ("closed-single-no-belts", "crested-helmet", "cuirass")]
COAT, FACING, _, FELT, CORD, PLUME = rs.LOOKS[0]
DYES = {"felt": FELT, "cord": CORD, "plume": PLUME, "facing": FACING, "coat": COAT, "sash": (222, 176, 58), "blanket": (104, 96, 100)}


def item(name):
    """The game's own mesh and texture, as a list of pieces: Color under the texture, by its alpha."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=str(GAME / name / f"{name}.fbx"))
    img = bpy.data.images.load(str(GAME / name / f"{name}.png"))
    out = []
    for ob in set(bpy.data.objects) - before:
        dye = DYES.get(ob.name.split(".")[0], (163, 162, 165))
        ob.data.materials.clear()
        ob.data.materials.append(rs.body_material(f"{name}_{ob.name}", rs.srgb(dye), [(img, (1, 1, 1))]))
        out.append(ob)
    return out


SKINS = [rs.srgb(c) for c in ((234, 184, 146), (214, 160, 120), (196, 140, 100), (160, 110, 76), (240, 200, 168))]


def stage(width, height, back=False):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine, s.cycles.device, s.cycles.samples, s.cycles.use_denoising = "CYCLES", "CPU", 24, True
    s.render.resolution_x, s.render.resolution_y = width, height
    s.view_settings.view_transform = "Standard"
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    bg = s.world.node_tree.nodes["Background"]
    bg.inputs[0].default_value, bg.inputs[1].default_value = (0.55, 0.68, 0.88, 1), 0.8
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 2.6, math.radians(4)
    sun.rotation_euler = Vector((-0.5, 0.9 if back else -0.9, 1.0)).to_track_quat("Z", "Y").to_euler()
    s.collection.objects.link(sun)
    bpy.ops.mesh.primitive_plane_add(size=400)
    g = bpy.context.active_object
    g.data.materials.append(rs.flat_material("ground", rs.srgb((92, 128, 62)), 0.95))
    g.location.z = -3.0
    return s


def camera(s, frm, to, lens):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    s.collection.objects.link(cam)
    s.camera = cam
    cam.location, cam.data.lens = Vector(frm), lens
    cam.rotation_euler = (Vector(to) - Vector(frm)).to_track_quat("-Z", "Y").to_euler()


def coats(back):
    s = stage(1800, 760, back)
    for i, (coat, hat, extra) in enumerate(COATS):
        shirt = bpy.data.images.load(str(PICS / f"shirt-{coat}.png"))
        pants = bpy.data.images.load(str(PICS / f"pants-{coat}.png"))
        x = (i - 2) * 4.9 * (-1 if back else 1)
        root = rs.build_soldier(coat, (x, 0, 0), SKINS[i], shirt, pants, None, s, [], rs.LOOKS[0])
        root.name = f"spot{i}"
        for name, at in ((hat, rs.to_bl((0, 2.187, 0))), (extra, Vector())):
            for ob in item(name):
                ob.location = Vector((x, 0, 0)) + at
    d = 1 if back else -1
    camera(s, (0, d * 25, 2.0), (0, 0, 0.45), 37)
    return s


def heads(names, per_row, back=False):
    rows = math.ceil(len(names) / per_row)
    s = stage(1800, 900, back) if len(names) > 1 else stage(700, 700)
    wood = rs.flat_material("wood", rs.srgb((112, 74, 44)), 0.7)
    for i, name in enumerate(names):
        row, col = divmod(i, per_row)
        x, z = (col - (per_row - 1) / 2) * 3.15 * (-1 if back else 1), (rows - 1 - row) * 3.75
        turn = Matrix.Translation((x, 0, z)) @ Matrix.Rotation(math.radians(-24), 4, "Z")
        for ob in item(name):
            ob.matrix_world = turn @ ob.matrix_world
        fimg_path = OUT / f"_face{i}.png"
        rs.face_image(None).save(fimg_path)
        hm = rs.body_material(name + "_h", SKINS[i % 5], [(bpy.data.images.load(str(fimg_path)), (1, 1, 1))])
        uv = {f: (0.0, 0.0, 0.001, 0.001) for f in "BLRUD"}
        uv["F"] = (0, 1, 1, 0)
        head = rs.make_box(name + "Head", (0, 0, -0.6), (1.196, 1.203, 1.198), uv, hm)
        head.modifiers["b"].width, head.modifiers["b"].segments = 0.12, 4
        s.collection.objects.link(head)
        head.matrix_world = turn
        bpy.ops.mesh.primitive_cylinder_add(radius=0.62, depth=0.18, location=(x, 0, z - 1.29))
        bpy.context.active_object.data.materials.append(wood)
    if len(names) == 1:
        camera(s, (-2.6, -7.2, 0.5), (0, 0, 0.2), 60)
    else:
        bpy.data.objects["Plane"].hide_render = True
        camera(s, (0, 44 if back else -44, 7.5), (0, 0, 2.2), 78)
    return s


OUT.mkdir(parents=True, exist_ok=True)
if SHOT in ("coats", "backs"):
    scene = coats(SHOT == "backs")
elif SHOT in ("hats", "hatbacks"):
    scene = heads(list(hats.HATS), 6, SHOT == "hatbacks")
else:
    scene = heads([SHOT.split(":")[1]], 1)
# where each man or stand is in the picture (0..1, from the top left), for labels
bpy.context.view_layer.update()
spots = []
for ob in scene.objects:
    if ob.name.startswith(("Cylinder", "spot")) or (ob.type == "EMPTY" and SHOT in ("coats", "backs")):
        p = world_to_camera_view(scene, scene.camera, ob.matrix_world.translation + Vector((0, 0, -3.1 if ob.type == "EMPTY" else -0.15)))
        spots.append((round(p.x, 4), round(1 - p.y, 4)))
(OUT / f"{SHOT.replace(':', '-')}.json").write_text(json.dumps(spots))
scene.render.filepath = str(OUT / f"{SHOT.replace(':', '-')}.png")
bpy.ops.render.render(write_still=True)
