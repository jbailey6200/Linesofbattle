"""
Every coat cut and hat side by side in one colour scheme, from the files the game uses: the FBX and
texture build_game.py wrote, loaded back in, and the Shirt and Pants pictures. Nothing here is modelled
for the picture except the stands. The musket and the face are left out: the game's own are on Roblox.

    /path/to/venv/bin/python tools/uniforms/render_variants.py <pictures_dir> <game_dir> <out_dir> <coats|backs|hats|hatbacks|greatcoat|dyes|hat:NAME>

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
COATS = [("line-infantry-no-belts", "shako-flared", "cross-belts knapsack"), ("closed-single-no-belts", "bearskin", "cross-belts knapsack"),
         ("closed-double-no-belts", "shako-scooped", "cross-belts knapsack"), ("closed-double-no-belts", "bicorne", "sash"),
         ("closed-double-no-belts", "tricorne", "double-sash"), ("closed-single-no-belts", "dragoon-helmet", "cuirass"),
         ("greatcoat-no-belts", "shako-straight", "cross-belts greatcoat")]
STRIDE = {"Left": 27, "Right": -27}  # degrees each thigh swings, for the walking pose
COAT, FACING, _, FELT, CORD, PLUME = rs.LOOKS[0]
DYES = {"felt": FELT, "cord": CORD, "plume": PLUME, "facing": FACING, "coat": COAT, "coat_left": COAT, "coat_right": COAT, "sash_under": FACING, "sash": (222, 176, 58), "blanket": (104, 96, 100),
        "strap": CORD, "tartan": (168, 34, 36), "tartan_2": (36, 84, 56)}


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


def soldier(s, spot, x, coat, hat, extra, skin, look=rs.LOOKS[0], turn=0.0, stride=0.0, dyes=None):
    """One dressed man at x, turned by turn degrees; stride 0..1 swings his legs as the game's walk does."""
    shirt = bpy.data.images.load(str(PICS / f"shirt-{coat}.png"))
    pants = bpy.data.images.load(str(PICS / f"pants-{coat}.png"))
    root = rs.build_soldier(coat, (0, 0, 0), skin, shirt, pants, None, s, [], look)
    root.name = spot
    old, DYES["coat"], DYES["coat_left"], DYES["coat_right"], DYES["facing"] = dict(DYES), look[0], look[0], look[0], look[1]
    DYES.update(dyes or {})
    legs = {"Left": [], "Right": []}
    for ob in root.children:
        for side in legs:
            if side in ob.name and ("Leg" in ob.name or "Foot" in ob.name):
                legs[side].append((ob, "LowerLeg" in ob.name or "Foot" in ob.name))
    for name, at in ((hat, rs.to_bl((0, 2.187, 0))), *((e, Vector()) for e in extra.split())):
        for ob in item(name):
            ob.matrix_world = Matrix.Translation(at) @ ob.matrix_world
            ob.parent = root
            for side in legs:
                if ob.name.startswith("coat_" + side.lower()):  # welded to that thigh
                    legs[side].append((ob, False))
    DYES.update(old)

    def about(z, degrees):
        p = Matrix.Translation((0, 0, z))
        return p @ Matrix.Rotation(math.radians(degrees), 4, "X") @ p.inverted()
    bpy.context.view_layer.update()
    for side, obs in legs.items():
        hip = about(-1.0, -STRIDE[side] * stride)
        knee = about(-2.0, (34 if STRIDE[side] < 0 else 6) * stride)
        for ob, below in obs:
            ob.matrix_basis = hip @ (knee if below else Matrix.Identity(4)) @ ob.matrix_basis
    root.matrix_world = Matrix.Translation((x, 0, 0)) @ Matrix.Rotation(math.radians(turn), 4, "Z")


def coats(back):
    s = stage(2100, 760, back)
    for i, (coat, hat, extra) in enumerate(COATS):
        soldier(s, f"spot{i}", (i - 3) * 4.6 * (-1 if back else 1), coat, hat, extra, SKINS[i % 5])
    d = 1 if back else -1
    camera(s, (0, d * 32, 2.2), (0, 0, 0.45), 33.5)
    return s


def greatcoats():
    """Standing, walking, from behind, and in a campaign grey."""
    s = stage(1800, 900)
    grey = ((112, 112, 118), *rs.LOOKS[0][1:])
    for i, (turn, stride, look) in enumerate(((-22, 0, rs.LOOKS[0]), (-55, 1, rs.LOOKS[0]), (158, 0, rs.LOOKS[0]), (125, 1, grey), (-22, 1, grey))):
        soldier(s, f"spot{i}", (i - 2) * 4.6, "greatcoat-no-belts", "shako-straight", "cross-belts greatcoat", SKINS[i], look, turn, stride)
    camera(s, (0, -25, 2.0), (0, 0, 0.2), 38)
    return s


def dyes():
    """The same files in other colours: only part colours change between a man and the next."""
    s = stage(2100, 820)
    def hats_piped(cord, plume):
        return {"cord": cord, "plume": plume}

    men = [("closed-single-no-belts", "highland-bonnet", "cross-belts", {}),
           ("closed-single-no-belts", "highland-bonnet", "cross-belts", {**hats_piped((226, 180, 60), (240, 240, 236)), "strap": (34, 32, 32), "tartan": (36, 58, 122), "tartan_2": (24, 24, 28)}),
           ("closed-single-no-belts", "highland-bonnet", "cross-belts", {**hats_piped((24, 24, 28), (200, 40, 44)), "strap": (128, 78, 42), "tartan": (232, 190, 62), "tartan_2": (150, 34, 40)}),
           ("line-infantry-no-belts", "shako-flared", "cross-belts knapsack", {**hats_piped((226, 180, 60), (226, 180, 60)), "strap": (226, 180, 60)}),
           ("closed-double-no-belts", "bicorne", "double-sash", {**hats_piped((200, 40, 44), (240, 240, 236)), "sash": (240, 240, 236), "sash_under": (44, 60, 122)}),
           ("closed-double-no-belts", "tricorne", "double-sash", {**hats_piped((90, 160, 210), (116, 60, 140)), "sash": (116, 60, 140), "sash_under": (90, 160, 210)})]
    for i, (coat, hat, extra, dye) in enumerate(men):
        soldier(s, f"spot{i}", (i - 2.5) * 4.9, coat, hat, extra, SKINS[i % 5], turn=-14, dyes=dye)
    camera(s, (0, -30, 2.2), (0, 0, 0.6), 36)
    return s


def heads(names, per_row, back=False):
    rows = math.ceil(len(names) / per_row)
    s = stage(1800, 900, back) if len(names) > 1 else stage(1800, 700)
    wood = rs.flat_material("wood", rs.srgb((112, 74, 44)), 0.7)
    one = len(names) == 1  # a single hat is shown from four sides
    if one:
        names, per_row, rows = names * 4, 4, 1
    for i, name in enumerate(names):
        row, col = divmod(i, per_row)
        x, z = (col - (per_row - 1) / 2) * 3.15 * (-1 if back else 1), (rows - 1 - row) * 4.5
        turn = Matrix.Translation((x, 0, z)) @ Matrix.Rotation(math.radians((-3, -35, -88, 145)[i] if one else -24), 4, "Z")
        for ob in item(name):
            ob.matrix_world = turn @ ob.matrix_world
        fimg_path = OUT / f"_{SHOT.replace(':', '-')}{i}.png"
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
    if one:
        camera(s, (0, -26, 1.6), (0, 0, 0.75), 72)
    else:
        bpy.data.objects["Plane"].hide_render = True
        camera(s, (0, 44 if back else -44, 7.5), (0, 0, 2.55), 74)
    return s


OUT.mkdir(parents=True, exist_ok=True)
if SHOT in ("coats", "backs"):
    scene = coats(SHOT == "backs")
elif SHOT == "dyes":
    scene = dyes()
elif SHOT == "greatcoat":
    scene = greatcoats()
elif SHOT in ("hats", "hatbacks"):
    scene = heads(list(hats.HATS), 6, SHOT == "hatbacks")
else:
    scene = heads([SHOT.split(":")[1]], 1)
# where each man or stand is in the picture (0..1, from the top left), for labels
bpy.context.view_layer.update()
spots = []
for ob in sorted(scene.objects, key=lambda o: o.name):
    if ob.name.startswith(("Cylinder", "spot")):
        p = world_to_camera_view(scene, scene.camera, ob.matrix_world.translation + Vector((0, 0, -3.1 if ob.type == "EMPTY" else -0.15)))
        spots.append((round(p.x, 4), round(1 - p.y, 4)))
(OUT / f"{SHOT.replace(':', '-')}.json").write_text(json.dumps(spots))
scene.render.filepath = str(OUT / f"{SHOT.replace(':', '-')}.png")
bpy.ops.render.render(write_still=True)
