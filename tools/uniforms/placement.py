"""
Writes game/placement.json: the size of every piece in studs, and where it sits on a man at rest.

    /path/to/venv/bin/python tools/uniforms/placement.py <game_dir>

Roblox moves a mesh's origin to the middle of its bounding box when it is uploaded, so a weld needs
the piece's own offset: Vector3 from the centre of `part` (Roblox axes, the man faces -Z, his left is -X).
"""

import json
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hats  # noqa: E402
import render_sample as rs  # noqa: E402

GAME = Path(sys.argv[1])
LEGS = {"coat_left": "LeftUpperLeg", "coat_right": "RightUpperLeg"}


def roblox(v):
    return Vector((-v.x, v.z, v.y))


out = {}
for d in sorted(p for p in GAME.iterdir() if p.is_dir()):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(d / f"{d.name}.fbx"))
    bpy.context.view_layer.update()
    hat = d.name in hats.HATS
    pieces = {}
    for ob in bpy.context.scene.objects:
        pts = [roblox(ob.matrix_world @ v.co) for v in ob.data.vertices]
        lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max))
        part = "Head" if hat else LEGS.get(ob.name, "UpperTorso")
        origin = Vector((0, 2.187, 0)) if hat else Vector()
        offset = (lo + hi) / 2 + origin - Vector(rs.REST[part][0])
        pieces[ob.name] = {"part": part, "size": [round(x, 4) for x in hi - lo], "offset": [round(x, 4) for x in offset]}
    out[d.name] = pieces
(GAME / "placement.json").write_text(json.dumps(out, indent=1))
