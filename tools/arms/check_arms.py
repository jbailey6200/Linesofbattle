"""
Looks for loose parts and bad faces in the finished arms, as the game gets them.

    python tools/arms/check_arms.py [id ...]

A mesh is made of closed pieces pushed into each other. Every piece must be sunk into the rest by at least
SUNK inches, or it is called loose. Also counts open edges (past those under the butt plate), faces turned inside out and
faces with no area. The two boots are a pair, so they stay apart.
"""

import sys
from pathlib import Path

import bpy  # first: it brings bmesh
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

GAME = Path(__file__).resolve().parent / "game"
K = 5.6 / 55.25  # studs an inch (build_arms.K)
SUNK = 0.02
PAIR = {"eq_boots": 2}  # how many bodies a model may have
RIM = 28  # the wood's butt and the plate's back edge, both under the plate


class Piece:
    def __init__(self, verts):
        self.points = [v.co / K for v in verts]
        self.faces = {f for v in verts for f in v.link_faces}
        at = {v.index: i for i, v in enumerate(verts)}
        self.tris = []
        for f in self.faces:
            q = [at[v.index] for v in f.verts]
            self.tris += [(q[0], q[i], q[i + 1]) for i in range(1, len(q) - 1)]
        self.tree = BVHTree.FromPolygons(self.points, self.tris)
        self.closed = all(len(e.link_faces) == 2 for f in self.faces for e in f.edges)
        # points all over it, so that a bar run through a plate counts
        self.probes = list(self.points)
        for a, b, c in self.tris:
            a, b, c = self.points[a], self.points[b], self.points[c]
            n = min(12, int(max((a - b).length, (b - c).length, (c - a).length) / 0.12) + 1)
            self.probes += [a + (b - a) * (i / n) + (c - a) * (j / n) for i in range(n + 1) for j in range(n + 1 - i)]
        self.lo = [min(p[i] for p in self.points) for i in range(3)]
        self.hi = [max(p[i] for p in self.points) for i in range(3)]

    def volume(self):
        return sum(self.points[a].dot(self.points[b].cross(self.points[c])) for a, b, c in self.tris) / 6

    def holds(self, p):
        votes = 0
        for d in (Vector((0.123, 0.456, 0.881)), Vector((-0.71, 0.33, 0.62)), Vector((0.41, -0.77, -0.49))):
            d, q, n = d.normalized(), p.copy(), 0
            while n < 60:
                hit = self.tree.ray_cast(q, d)
                if hit[0] is None:
                    break
                n, q = n + 1, hit[0] + d * 1e-4
            votes += n % 2
        return votes >= 2

    def depth(self, other):
        """How far this piece's surface goes into the other, in inches."""
        best = 0.0
        for p in self.probes:
            if all(other.lo[i] - 0.01 <= p[i] <= other.hi[i] + 0.01 for i in range(3)):
                far = other.tree.find_nearest(p)[3]
                if far > best and other.holds(p):
                    best = far
                    if best > 3 * SUNK:
                        break
        return best


def check(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.fbx(filepath=str(path))
    ob = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.transform(ob.matrix_world)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    seen, pieces = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        seen.add(v.index)
        body, todo = [], [v]
        while todo:
            a = todo.pop()
            body.append(a)
            for e in a.link_edges:
                b = e.other_vert(a)
                if b.index not in seen:
                    seen.add(b.index)
                    todo.append(b)
        pieces.append(Piece(body))
    group = list(range(len(pieces)))

    def root(i):
        while group[i] != i:
            i = group[i]
        return i

    for i, a in enumerate(pieces):
        for j in range(i):
            b = pieces[j]
            if root(i) != root(j) and all(a.lo[k] < b.hi[k] and b.lo[k] < a.hi[k] for k in range(3)) and max(a.depth(b), b.depth(a)) >= SUNK:
                group[root(i)] = root(j)
    bodies = {}
    for i, p in enumerate(pieces):
        bodies.setdefault(root(i), []).append(p)
    main = max(bodies.values(), key=lambda b: sum(len(p.faces) for p in b))
    bad = []
    if len(bodies) > PAIR.get(path.stem, 1):
        for body in bodies.values():
            if body is not main:
                lo = [min(p.lo[k] for p in body) for k in range(3)]
                hi = [max(p.hi[k] for p in body) for k in range(3)]
                bad.append("loose at " + " ".join(f"{n} {lo[k]:.1f}..{hi[k]:.1f}" for n, k in (("side", 0), ("along", 1), ("up", 2))))
    edges = sum(len(e.link_faces) == 1 for e in bm.edges)
    if edges > RIM:
        bad.append(f"{edges} open edges")
    for p in pieces:
        if p.closed and p.volume() < -1e-6:
            bad.append("inside out at " + " ".join(f"{p.lo[k]:.1f}..{p.hi[k]:.1f}" for k in range(3)))
    flat = sum(f.calc_area() / K / K < 1e-5 for f in bm.faces)
    if flat:
        bad.append(f"{flat} faces with no area")
    print(path.stem, len(pieces), "pieces:", "; ".join(bad) or "ok", flush=True)
    return not bad


if __name__ == "__main__":
    wanted = sys.argv[1:] or sorted(p.stem for p in GAME.glob("*.fbx"))
    results = [check(Path(w) if w.endswith(".fbx") else GAME / f"{w}.fbx") for w in wanted]
    sys.exit(0 if all(results) else 1)
