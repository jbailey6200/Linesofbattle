"""
Every coat cut and hat side by side in one colour scheme (Blender, Cycles on the CPU).

    /path/to/venv/bin/python tools/uniforms/render_variants.py <pictures_dir> <out_dir> <coats|backs|hats|hatbacks|hat:NAME>

pictures_dir holds what draw_uniform.py wrote. A preview, not a Roblox screenshot.
"""

import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_kit  # noqa: E402
import hats  # noqa: E402
import render_sample as rs  # noqa: E402

PICS, OUT, SHOT = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3]
# coat, hat, and what is worn over it
COATS = [("line-infantry", "shako-flared", hats.knapsack), ("closed-single", "bearskin", hats.knapsack),
         ("closed-double", "shako-scooped", hats.knapsack), ("closed-single", "crested-helmet", hats.cuirass)]
SKINS = [rs.srgb(c) for c in ((234, 184, 146), (214, 160, 120), (196, 140, 100), (160, 110, 76), (240, 200, 168))]


FACES = (3, 1, 0, 7)  # seeds that give moustaches and a clean chin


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
    s = stage(1800, 900, back)
    m = hats.materials()
    musket, _ = build_kit.musket(build_kit.mats())
    s.collection.objects.unlink(musket)
    for i, (coat, hat, extra) in enumerate(COATS):
        ob, tris = hats.build_hat(hat, m)
        s.collection.objects.unlink(ob)
        shirt = bpy.data.images.load(str(PICS / f"shirt-{coat}.png"))
        pants = bpy.data.images.load(str(PICS / f"pants-{coat}.png"))
        kit = [("hat", ob, rs.to_bl((0, 2.187, 0))), ("musket", musket, rs.to_bl((1.5, -0.9, -0.68)))]
        worn, _ = hats.build(extra, m)
        s.collection.objects.unlink(worn)
        kit.append(("worn", worn, (0, 0, 0)))
        x = (i - 1.5) * 5.2 * (-1 if back else 1)
        rs.build_soldier(coat, (x, 0, 0), SKINS[i], shirt, pants, FACES[i], s, kit, rs.LOOKS[0])
    d = 1 if back else -1
    camera(s, (0, d * 24, 2.0), (0, 0, 0.5), 41)
    return s


def heads(names, per_row, back=False):
    rows = math.ceil(len(names) / per_row)
    s = stage(1800, 900, back) if len(names) > 1 else stage(700, 700)
    m = hats.materials()
    wood = rs.flat_material("wood", rs.srgb((112, 74, 44)), 0.7)
    for i, name in enumerate(names):
        row, col = divmod(i, per_row)
        x, z = (col - (per_row - 1) / 2) * 3.15 * (-1 if back else 1), (rows - 1 - row) * 3.75
        ob, tris = hats.build_hat(name, m)
        print("TRIS", name, tris)
        turn = Matrix.Translation((x, 0, z)) @ Matrix.Rotation(math.radians(-24), 4, "Z")
        ob.matrix_world = turn
        fimg_path = OUT / f"_face{i}.png"
        rs.face_image(FACES[i % 4]).save(fimg_path)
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
        camera(s, (-2.6, -7.2, 1.1), (0, 0, 0.15), 50)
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
