"""
How the guns' pieces fit together, in inches (build_guns.py's axes), and a picture of them so.

    python tools/guns/assemble.py <built_dir> <out.png> <british|french|austrian|...|mortar|teninch|royal> <unlimbered|limbered|loading> <view> [w h samples]
"""

import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

K = 0.09
# trunnion: the barrel's 0 (ahead, height); wheel: its hub (to the side, height); eye: where the trail hooks on (ahead,
# height, unlimbered); on a limber hook: where the eye goes. rest: how the barrel lies, degrees up.
GUNS = {
    "british": dict(trunnion=(1.5, 43.3), wheel=(30, 30), eye=(-89.2, 5.4), paint="gun_paint_grey", rest=1.0),
    "french": dict(trunnion=(2.5, 43.4), wheel=(30.5, 28.5), eye=(-79, 9.6), paint="gun_paint_green", rest=1.0),
    "austrian": dict(trunnion=(5.1, 44.2), wheel=(30.5, 26.8), eye=(-108, 8.4), paint="gun_paint_ochre", rest=1.0),
    "nine": dict(trunnion=(1.5, 43.3), wheel=(30.4, 30), eye=(-93.9, 5.4), paint="gun_paint_grey", rest=1.0),
    "twelve": dict(trunnion=(2.5, 43.4), wheel=(31.4, 28.8), eye=(-87, 9.9), paint="gun_paint_green", rest=1.0),
    "austrian12": dict(trunnion=(5.1, 43.4), wheel=(31.0, 26.8), eye=(-99.4, 9.4), paint="gun_paint_ochre", rest=1.0),
    "unicorn": dict(trunnion=(2.5, 43.2), wheel=(31.4, 26.5), eye=(-83, 9.7), paint="gun_paint_russian", rest=1.0, body="gun_russian"),
    "russian12": dict(trunnion=(2.5, 43.0), wheel=(31.4, 26.5), eye=(-83, 9.7), paint="gun_paint_russian", rest=1.0, body="gun_russian"),
}
# Mortars have no wheels: bed and shells came up on wagons. up: the tube for the shot, and while it is loaded. The little
# one is a block that never tips its tube, and needs no platform.
MORTARS = {
    "mortar": dict(name="French 12-inch mortar", trunnion=(0, 21.5), floor=2.2, paint="gun_paint_green", rest=45, up=88, barrel="mortar_barrel", bed="mortar_bed", muzzle=24.4, vent=(1.3, 9.2)),
    "teninch": dict(name="British 10-inch mortar", trunnion=(0, 17.7), floor=2.2, paint="gun_paint_grey", rest=45, up=88, barrel="mortar_iron_barrel", bed="mortar_iron_bed", muzzle=29.1, vent=(1.0, 8.4)),
    "royal": dict(name="British 5 1/2 inch mortar", trunnion=(0, 8.2), floor=0, paint="gun_paint_grey", rest=45, up=45, barrel="mortar_royal_barrel", bed="mortar_royal_bed", muzzle=13.7, vent=(2.1, 5.1)),
}
LIMBERS = {
    "british": dict(wheel=(30, 30), hook=(-12, 27.6), mesh="gun_british_wheel"),
    "french": dict(wheel=(29.6, 22), hook=(0, 33), mesh="limber_french_wheel"),
    "austrian": dict(wheel=(29.6, 21), hook=(0, 34.5), mesh="limber_austrian_wheel"),
    "nine": dict(wheel=(30, 30), hook=(-12, 27.6), mesh="gun_british_wheel", body="limber_british_body"),
    "twelve": dict(wheel=(29.6, 22), hook=(0, 33), mesh="limber_french_wheel", body="limber_french_body"),
    "austrian12": dict(wheel=(29.6, 21), hook=(0, 34.5), mesh="limber_austrian_wheel", body="limber_austrian_body"),
    "unicorn": dict(wheel=(29.6, 22), hook=(0, 33), mesh="limber_french_wheel", body="limber_russian_body"),
}
LIMBERS["russian12"] = LIMBERS["unicorn"]


def towed(name):
    """The gun's nose-down turn when its eye is on the limber's hook (radians), and its axle's distance behind the
    limber's axle (inches)."""
    g, l = GUNS[name], LIMBERS[name]
    (ex, eh), axle, (hx, hh) = g["eye"], g["wheel"][1], l["hook"]
    reach, low = math.hypot(ex, eh - axle), math.atan2(eh - axle, -ex)
    turn = math.asin((hh - axle) / reach) - low
    return turn, math.cos(math.asin((hh - axle) / reach)) * reach - hx


def at(x, s, h):
    return Vector((-s * K, -x * K, h * K))


def place(built, name, matrix, paint):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=str(built / f"{name}.fbx"))
    ob = next(o for o in bpy.data.objects if o not in before)
    ob.matrix_world = matrix @ ob.matrix_world
    mat = bpy.data.materials.get(paint)
    if mat is None:
        mat = bpy.data.materials.new(paint)
        mat.use_nodes = True
        tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(built / f"{paint}.png"))
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = 0.6
        bsdf.inputs["Specular IOR Level"].default_value = 0.2
        mat.node_tree.links.new(tex.outputs[0], bsdf.inputs["Base Color"])
    ob.data.materials.clear()
    ob.data.materials.append(mat)
    return ob


def wheels(built, base, mesh, spec, paint):
    s, h = spec["wheel"]
    place(built, mesh, base @ Matrix.Translation(at(0, s, h)), paint)
    place(built, mesh, base @ Matrix.Translation(at(0, -s, h)) @ Matrix.Rotation(math.pi, 4, "Z"), paint)


def gun(built, name, base=Matrix(), turn=0.0, up=None):
    """turn: the carriage's nose down (radians) about its axle."""
    g = GUNS[name]
    axle = Matrix.Translation(at(0, 0, g["wheel"][1]))
    tip = base @ axle @ Matrix.Rotation(turn, 4, "X") @ axle.inverted()
    body = g.get("body", f"gun_{name}")
    place(built, f"{body}_carriage", tip, g["paint"])
    up = g["rest"] if up is None else up
    x, h = g["trunnion"]
    place(built, f"gun_{name}_barrel", tip @ Matrix.Translation(at(x, 0, h)) @ Matrix.Rotation(-math.radians(up), 4, "X"), g["paint"])
    wheels(built, base, f"{body}_wheel", g, g["paint"])


def mortar(built, base=Matrix(), up=None, name="mortar"):
    m = MORTARS[name]
    x, h = m["trunnion"]
    if m["floor"]:
        place(built, "mortar_platform", base, m["paint"])
    place(built, m["bed"], base @ Matrix.Translation(at(0, 0, m["floor"])), m["paint"])
    place(built, m["barrel"], base @ Matrix.Translation(at(x, 0, h)) @ Matrix.Rotation(-math.radians(m["rest"] if up is None else up), 4, "X"), m["paint"])


def limber(built, name, base=Matrix()):
    l, paint = LIMBERS[name], GUNS[name]["paint"]
    place(built, l.get("body", f"limber_{name}_body"), base, paint)
    wheels(built, base, l["mesh"], l, paint)


def scene(w, h, samples):
    s = bpy.context.scene
    s.render.engine, s.cycles.samples, s.cycles.use_denoising = "CYCLES", samples, True
    s.view_settings.view_transform = "Standard"
    s.render.resolution_x, s.render.resolution_y = w, h
    s.world = bpy.data.worlds.new("w")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (0.72, 0.82, 0.95, 1)
    s.world.node_tree.nodes["Background"].inputs[1].default_value = 0.65
    bpy.ops.mesh.primitive_plane_add(size=400)
    grass = bpy.data.materials.new("grass")
    grass.use_nodes = True
    grass.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.13, 0.2, 0.06, 1)
    grass.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1
    bpy.context.object.data.materials.append(grass)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle = 3.0, 0.05
    sun.rotation_euler = Vector((-0.7, -0.6, 1.0)).to_track_quat("Z", "Y").to_euler()
    s.collection.objects.link(sun)
    return s


def camera(s, eye, aim, lens=50):
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.lens = lens
    cam.location = Vector(eye)
    cam.rotation_euler = (Vector(aim) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    s.collection.objects.link(cam)
    s.camera = cam


VIEWS = {  # eye and what it looks at, studs: blender's x is the gun's left, -y its front
    "front": ((-9.5, -10.5, 5.2), (0.2, 1.2, 1.9)),
    "back": ((8.5, 15, 7.5), (0, 1.8, 1.8)),
    "side": ((-19, 1.7, 3.2), (0, 1.7, 2.2)),
}

if __name__ == "__main__":
    built, out, name, state, view = Path(sys.argv[1]), *sys.argv[2:6]
    w, h, samples = (int(a) for a in (sys.argv[6:9] or (960, 640, 24)))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = scene(w, h, samples)
    eye, aim = VIEWS[view]
    if name in MORTARS:
        mortar(built, up=MORTARS[name]["up"] if state == "loading" else None, name=name)
        eye = tuple(a * 0.62 for a in eye)
        aim = (0, 0, 1.4)
    elif state == "limbered":
        turn, behind = towed(name)
        # The team faces the way the gun points when it stands alone, so the gun is turned about.
        limber(built, name)
        gun(built, name, Matrix.Translation(at(-behind, 0, 0)) @ Matrix.Rotation(math.pi, 4, "Z"), turn)
        eye, aim = {"front": ((-17, -16, 9), (0, 2, 1.6)), "back": ((13, 21, 9), (0, 2.5, 1.6)), "side": ((-30, 2, 4), (0, 2, 2))}[view]
    else:
        gun(built, name)
    camera(s, eye, aim)
    s.render.filepath = str(Path(out).resolve())
    bpy.ops.render.render(write_still=True)
