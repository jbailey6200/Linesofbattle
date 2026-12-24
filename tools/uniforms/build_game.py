"""
Makes the files the game uses: one light FBX and one texture for a hat or a piece of worn kit.

    /path/to/venv/bin/python tools/uniforms/build_game.py <out_dir> <name> [name ...]

hats.py builds each item twice, in full and light. The full one is baked onto the light one's texture:
its colours, and how light falls on it (folds, relief, fur). Each item is a few MeshParts, named by
what dyes them: felt, cord, plume, facing, coat, sash, blanket, and "fixed" for brass, leather, fur.

In Roblox every piece takes the item's one texture as a SurfaceAppearance ColorMap with AlphaMode
Overlay. On a dyed piece the texture is only see-through black shading, so MeshPart.Color shows
through and is the dye. The greatcoat's coat_left and coat_right weld to the LeftUpperLeg and
RightUpperLeg; other worn kit welds to the UpperTorso, hats to the Head. "fixed" is opaque. Set DoubleSided on every piece.
"""

import json
import math
import os
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from mathutils.kdtree import KDTree
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hats  # noqa: E402

SIZE = 1024
DYED = ("felt", "cord", "plume", "facing", "coat", "coat_left", "coat_right", "sash", "sash_under", "blanket", "strap", "tartan", "tartan_2")
OUT = Path(sys.argv[1])
CAGE = {"grenadier": 0.16, "highland-bonnet": 0.2}  # how far out to look for relief, where it stands higher than usual
NOW = ""


def group_of(material):
    k = material.name.removeprefix("hat_").split(".")[0]
    return k if k in DYED else "fixed"


def split(ob):
    """One object per dye, from an object with one material per colour."""
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.mesh.separate(type="MATERIAL")
    groups = {}
    for part in list(bpy.context.selected_objects):
        groups.setdefault(group_of(part.data.materials[part.data.polygons[0].material_index]), []).append(part)
    out = {}
    for name, parts in groups.items():
        bpy.ops.object.select_all(action="DESELECT")
        for p in parts:
            p.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        if len(parts) > 1:
            bpy.ops.object.join()
        out[name] = parts[0]
    return out


def face_out(mesh):
    """Turn every tuft of fur or feather outwards and light it like the surface it lies on."""
    if not hats.TUFTS:
        return
    tree = KDTree(len(hats.TUFTS))
    for i, (co, _) in enumerate(hats.TUFTS):
        tree.insert(co, i)
    tree.balance()
    soft = [(0, 0, 0)] * len(mesh.vertices)  # zero keeps a corner's own shading
    for v in mesh.vertices:
        _, i, dist = tree.find(v.co)
        if dist < 1e-5:
            soft[v.index] = hats.TUFTS[i][1]
    for p in mesh.polygons:
        if all(Vector(soft[i]).length for i in p.vertices) and p.normal.dot(soft[p.vertices[0]]) < 0:
            p.flip()
    mesh.update()
    mesh.normals_split_custom_set_from_vertices(soft)


def unwrap(parts):
    """All pieces of the item share one sheet."""
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.data.uv_layers.new(name="UVMap")
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(62), island_margin=0.004, area_weight=0.4)
    bpy.ops.object.mode_set(mode="OBJECT")


def materials_for(pass_, full):
    """Swap every material on the full model: glowing colours, metal's reflection, or one white clay."""
    for m in full:
        b = m.node_tree.nodes["Principled BSDF"]
        colour = hats.COLOURS[m.name.removeprefix("hat_").split(".")[0]][0]
        b.inputs["Metallic"].default_value = 0
        b.inputs["Roughness"].default_value = 1
        b.inputs["Specular IOR Level"].default_value = 0
        black, white = (0, 0, 0, 1), (0.8, 0.8, 0.8, 1)
        b.inputs["Base Color"].default_value = black if pass_ == "colour" else white
        nt = m.node_tree
        for link in list(b.inputs["Emission Color"].links):
            nt.links.remove(link)
        b.inputs["Emission Color"].default_value = (*hats.srgb(colour), 1)
        b.inputs["Emission Strength"].default_value = 0 if pass_ == "clay" else 1
        if pass_ == "polish":
            geo, sep, scale, tone = (nt.nodes.new(n) for n in ("ShaderNodeNewGeometry", "ShaderNodeSeparateXYZ", "ShaderNodeMapRange", "ShaderNodeValToRGB"))
            nt.links.new(geo.outputs["Normal"], sep.inputs[0])
            nt.links.new(sep.outputs["Z"], scale.inputs["Value"])
            scale.inputs["From Min"].default_value = -1
            nt.links.new(scale.outputs[0], tone.inputs["Fac"])
            stops = tone.color_ramp.elements
            for (at, v), k in zip(POLISH, range(len(POLISH))):
                e = stops[k] if k < 2 else stops.new((at + 1) / 2)
                e.position, e.color = (at + 1) / 2, (v, v, v, 1)
            nt.links.new(tone.outputs[0], b.inputs["Emission Color"])


def bake(source, target, kind, samples):
    img = bpy.data.images.new("bake", SIZE, SIZE, alpha=True, float_buffer=True)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0, 0, 0, 0)
    m = bpy.data.materials.new("target")
    m.use_nodes = True
    node = m.node_tree.nodes.new("ShaderNodeTexImage")
    node.image = img
    m.node_tree.nodes.active = node
    target.data.materials.clear()
    target.data.materials.append(m)
    for p in target.data.polygons:
        p.material_index = 0
    bpy.ops.object.select_all(action="DESELECT")
    source.select_set(True)
    target.select_set(True)
    bpy.context.view_layer.objects.active = target
    bpy.context.scene.cycles.samples = samples
    bpy.ops.object.bake(type=kind, use_selected_to_active=True, cage_extrusion=CAGE.get(NOW, 0.07), max_ray_distance=0.3, margin=3, margin_type="EXTEND", use_clear=True)
    a = np.array(img.pixels[:], np.float32).reshape(SIZE, SIZE, 4)[::-1]
    bpy.data.images.remove(img)
    return a


def coverage(ob):
    """Which texels of the sheet belong to this piece."""
    from PIL import ImageDraw
    im = Image.new("L", (SIZE, SIZE), 0)
    d = ImageDraw.Draw(im)
    uv = ob.data.uv_layers.active.data
    for p in ob.data.polygons:
        pts = [(uv[i].uv.x * SIZE, (1 - uv[i].uv.y) * SIZE) for i in p.loop_indices]
        d.polygon(pts, fill=255, outline=255)
    return np.asarray(im) > 0


def grow(rgb, known, wanted):
    """Fill wanted texels the bake missed from their nearest known neighbours."""
    rgb, known = rgb.copy(), known.copy()
    for _ in range(60):
        if not (wanted & ~known).any():
            break
        for axis, step in ((0, 1), (0, -1), (1, 1), (1, -1)):
            near = np.roll(known, step, axis) & ~known
            rgb[near] = np.roll(rgb, step, axis)[near]
            known |= near
    return rgb


def ramp(t, stops):
    xs = [s[0] for s in stops]
    return np.dstack([np.interp(t, xs, [s[1][c] for s in stops]) for c in range(3)])


# What polished metal reflects, by how far a surface faces up (-1..1): dark ground, a dark line at the
# horizon, bright sky. Painted in, so it reads as polish without costing the game anything.
POLISH = [(-1, 0.42), (-0.4, 0.55), (-0.12, 0.74), (-0.03, 0.58), (0.08, 0.80), (0.24, 1.0), (0.40, 0.98), (0.50, 0.64), (0.60, 0.72), (0.72, 1.0), (0.84, 0.90), (1, 0.70)]
METAL = {  # painted metal and polished leather: how a shade between hollow (0) and lit (1) reads
    "brass": [(0.0, (58, 32, 10)), (0.35, (118, 76, 24)), (0.6, (180, 130, 46)), (0.85, (224, 174, 72)), (1.0, (255, 224, 140))],
    "leather": [(0.0, (6, 6, 7)), (0.5, (17, 17, 18)), (0.8, (30, 30, 32)), (1.0, (62, 62, 66))],
    "steel": [(0.0, (46, 50, 58)), (0.35, (104, 110, 122)), (0.6, (160, 168, 180)), (0.8, (200, 206, 214)), (1.0, (246, 249, 252))],
}


def to_srgb(x):
    x = np.clip(x, 0, 1)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055) * 255


def lights():
    w = bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = nt.nodes["Background"]
    geo, sep, mr = (nt.nodes.new(n) for n in ("ShaderNodeTexCoord", "ShaderNodeSeparateXYZ", "ShaderNodeMapRange"))
    nt.links.new(geo.outputs["Generated"], sep.inputs[0])
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    mr.inputs["From Min"].default_value, mr.inputs["From Max"].default_value = -1, 1
    mr.inputs["To Min"].default_value, mr.inputs["To Max"].default_value = 0.5, 1.0
    nt.links.new(mr.outputs[0], bg.inputs["Strength"])
    bg.inputs["Color"].default_value = (1, 1, 1, 1)
    # high suns before and behind, so relief shows whichever way the man faces
    for v, e in (((-0.6, -1.0, 1.5), 0.9), ((0.6, 1.0, 1.5), 0.9)):
        o = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
        o.data.energy, o.data.angle = e, math.radians(25)
        o.rotation_euler = Vector(v).to_track_quat("Z", "Y").to_euler()
        bpy.context.scene.collection.objects.link(o)


def make(name):
    global NOW
    NOW = name
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine, sc.cycles.device, sc.cycles.use_denoising = "CYCLES", "CPU", False
    sc.cycles.max_bounces = 2
    sc.render.threads_mode, sc.render.threads = "FIXED", int(os.environ.get("BAKE_THREADS", 1))  # 1: run several items side by side instead
    lights()
    fn = hats.WORN.get(name) or hats.HATS[name][1]
    hats.LOW = False
    mats = hats.materials()
    full, full_tris = hats.build(fn, mats)
    for m in full.data.materials:
        m.use_fake_user = True
    full = split(full)
    hats.LOW = True
    light, _ = hats.build(fn, mats)
    light = split(light)
    for ob in light.values():
        ob.data.set_sharp_from_angle(angle=math.radians(50))
        face_out(ob.data)
    unwrap(list(light.values()))
    cover = {k: coverage(ob) for k, ob in light.items()}
    colour, clay, polish = {}, {}, {}
    for ob in light.values():
        ob.hide_render = True
    for pass_, store, kind, samples in (("colour", colour, "EMIT", 4), ("polish", polish, "EMIT", 16), ("clay", clay, "COMBINED", 36)):
        materials_for(pass_, mats.values())
        for k, ob in light.items():
            if pass_ == "polish" and k != "fixed":
                continue
            ob.hide_render = False
            store[k] = bake(full[k], ob, kind, samples)
            ob.hide_render = True
    lum = {k: a[..., :3].mean(-1) for k, a in clay.items()}
    lit = 0.97  # an open surface under these lights; the same for every item, so metals match
    sheet = np.zeros((SIZE, SIZE, 4))
    for k in light:
        done = clay[k][..., 3] > 0
        t = np.clip(lum[k] / lit, 0, 1)
        if k == "fixed":
            c = to_srgb(colour[k][..., :3])
            rgb = to_srgb(colour[k][..., :3] * np.clip(t, 0, 1)[..., None] ** 0.9)
            for metal, stops in METAL.items():
                near = np.abs(c - np.array(hats.COLOURS[metal][0])).sum(-1) < 24
                shine = t ** 1.2 if metal == "leather" else 0.42 * t ** 1.2 + 0.58 * polish[k][..., :3].mean(-1) * (0.35 + 0.65 * t)
                rgb = np.where(near[..., None], ramp(shine, stops), rgb)
            rgb = grow(rgb, done, cover[k])
            done = done | cover[k]
            px = np.dstack([rgb, np.full(t.shape, 255.0)])
        else:
            px = np.dstack([np.zeros((*t.shape, 3)), 255 * (1 - (0.22 + 0.78 * t))])
        put = done & (cover[k] | (sheet[..., 3] == 0))
        sheet[put] = px[put]
    d = OUT / name
    d.mkdir(parents=True, exist_ok=True)
    Image.fromarray(sheet.round().clip(0, 255).astype(np.uint8), "RGBA").save(d / f"{name}.png")

    for ob in full.values():
        bpy.data.objects.remove(ob)
    bpy.ops.object.select_all(action="DESELECT")
    pieces = {}
    for k, ob in light.items():
        ob.hide_render = False
        ob.name = ob.data.name = k
        ob.data.materials.clear()
        ob.select_set(True)
        pieces[k] = len(ob.data.polygons)
    bpy.ops.export_scene.fbx(filepath=str(d / f"{name}.fbx"), use_selection=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    info = {"triangles": sum(pieces.values()), "pieces": pieces, "full_triangles": full_tris}
    (d / f"{name}.json").write_text(json.dumps(info, indent=1))
    print("MADE", name, info, flush=True)


for item in sys.argv[2:]:
    make(item)
