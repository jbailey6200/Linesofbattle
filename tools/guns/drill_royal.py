"""
The little mortar's drill (crew.py says how keys work): the 5 1/2 inch brass one, a block on the ground no higher than a
man's knee, its tube fixed at 45 degrees. Four men are enough, bent over it: the chief and the loader slide
it forward again, sponge, a pinch of powder from the bucket, ram, one shell set in by hand, the chief lays it by a plumb
line and nudges the block, the match comes down. To move it two of them carry it by its sides. Studs, 0 on the ground under the trunnions.
"""

import numpy as np

from crew import AHEAD, REST_L, REST_R, SHOT, TOUCH, Drill, smooth

LOAD = 13.0
STAFF = 3.1
BACK = 0.55
UP = 0.738  # the trunnions
D45 = np.array((0, 1, -1)) / np.sqrt(2)  # the way the tube points
MOUTH = np.array((0, UP, 0)) + D45 * 1.22


def track(clip, t):
    if clip != "load":
        return 0, 0, 0, 45
    back = BACK * (1 - (1 - min(t / 0.22, 1)) ** 2) * (1 - smooth((t - 1.9) / 0.9))
    turn = 4 * smooth((t - 9.6) / 0.4) - 6 * smooth((t - 10.1) / 0.4) + 2 * smooth((t - 10.6) / 0.3)
    return back, turn, 0, 45  # it slides flat, like the big ones


D = Drill(track, pivot=(0, 0, 1.6), trunnion=(0, UP, 0), staff=STAFF)
D.sink = 0.08
EARS = dict(R=("b", 0.62, 1.62, -0.12), L=("b", -0.62, 1.62, -0.12))
DUCK = dict(lean=(-26, 0, 0), drop=-0.1, wide=0.1)
# Down to the ground: from the waist, the knees only eased (their legs are too short to squat).
BEND_LOW = dict(lean=(-88, 0, 0), drop=-0.14, wide=0.12)
LOW = dict(lean=(-72, 0, 0), drop=-0.12, wide=0.12)
TUBE = ("f", *MOUTH)


def along(u, way=-1):
    """In the bore's line, u studs out from the mouth; way -1: pointing in."""
    p = MOUTH + D45 * u
    return ("f", *p), tuple(D45 * way)


# ---- the chief, behind it
C_AT = (0.9, 4.6, 10)
PUSH = dict(R=("g", 0.5, 0.85, 1.62), L=("g", -0.5, 0.85, 1.62), look=("g", 0, 1.5, -1))
SIGHT = dict(at=(0.0, 3.55, 0), prop=("plumb", ("b", 0.12, 1.25, -1.55), (0, -1, 0)), R=("p", 0), look=("f", 0, 1.5, -1), lean=(-26, 0, 0), drop=-0.1, wide=0.1)
NUDGE = dict(at=(0.0, 3.2, 0), look=("g", 0, 1.5, -1), **LOW)
CHIEF = [
    (0, dict(at=C_AT, look=AHEAD, **EARS, **DUCK)),
    (0.7, dict(at=C_AT, look=AHEAD, **EARS, **DUCK)),
    (1.75, dict(at=(0.0, 3.25 + BACK, 0), **PUSH, **LOW)),
    (1.9, dict(at=(0.0, 3.25 + BACK, 0), **PUSH, **LOW)),
    (2.8, dict(at=(0.0, 3.25, 0), **PUSH, **LOW)),
    (3.6, dict(at=(0.3, 4.4, 0), look=TUBE)),
    (7.6, dict(at=(0.3, 4.4, 0), look=TUBE)),
    (8.4, dict(L=("b", -0.7, -0.6, -1.1), **SIGHT)),
    (9.0, dict(L=("b", -0.7, -0.6, -1.1), **SIGHT)),
    (9.5, dict(R=("g", 0.72, 0.8, 1.2), L=("g", -0.72, 0.8, 1.2), **NUDGE)),
    (10.9, dict(R=("g", 0.72, 0.8, 1.2), L=("g", -0.72, 0.8, 1.2), **NUDGE)),
    (11.3, dict(R=("b", 0.6, -0.75, -0.75), L=("b", -0.6, -0.4, -1.0), look=("b", 0.4, -0.6, -1), at=(0.5, 3.2, 10), lean=(-32, 0, 0), drop=-0.1, wide=0.1)),  # a tube from his pouch
    (11.7, dict(R=("g", 0.05, 1.22, 0.24), L=("b", -0.6, -0.4, -1.0), look=("g", 0, 1.2, 0.2), at=(0.75, 2.45, 14), **LOW)),
    (11.95, dict(R=("g", 0.05, 1.16, 0.24), L=("b", -0.6, -0.4, -1.0), look=("g", 0, 1.2, 0.2), at=(0.75, 2.45, 14), **LOW)),
    (12.6, dict(at=(0.85, 4.3, 10), look=AHEAD)),
    (LOAD, dict(at=C_AT, R=("b", 1.1, 2.35, 0.0), look=AHEAD)),
]

# ---- the sponge, right ahead of it
S_AT = (3.4, -1.2, 60)
S_HELD = ("staff", ("b", 1.5, 0.6, -0.75), (0.02, 1, 0.05))
S_REST = dict(prop=S_HELD, R=("p", 1.7), L=REST_L)
S_IN = dict(at=(1.75, -2.5, 118), lean=(-40, 0, 0), drop=-0.1, wide=0.12, look=TUBE)


def staff_in(u, end=1):
    """The staff's sponge end (or rammer's, -1) u studs out of the mouth, his hands on the outer half."""
    if end == 1:
        place, way = along(u)
        return dict(prop=("staff", place, way), R=("p", 0.45), L=("p", 1.15))
    place, way = along(u + STAFF, 1)
    return dict(prop=("staff", place, way), R=("p", STAFF - 0.45), L=("p", STAFF - 1.15))


SPONGE = [
    (0, dict(at=S_AT, prop=S_HELD, R=("p", 1.7), L=EARS["L"], **DUCK)),
    (0.7, dict(at=S_AT, prop=S_HELD, R=("p", 1.7), L=EARS["L"], **DUCK)),
    (1.3, dict(at=S_AT, **S_REST)),
    (2.5, dict(at=S_AT, **S_REST)),
    (3.3, dict(S_IN, **staff_in(0.25))),
    (3.6, dict(S_IN, **staff_in(-1.0))),
    (3.8, dict(S_IN, **staff_in(-0.35))),
    (4.05, dict(S_IN, **staff_in(-1.0))),
    (4.3, dict(S_IN, **staff_in(0.25))),
    (4.8, dict(at=(3.0, -2.6, 100), prop=("staff", ("b", 0.75, 1.7, -0.95), (0.05, 1, 0.05)), R=("p", 1.2), L=("p", 1.9))),
    (6.0, dict(at=(3.0, -2.6, 100), prop=("staff", ("b", 0.75, 1.7, -0.95), (0.05, 1, 0.05)), R=("p", 1.2), L=("p", 1.9), look=TUBE)),
    (6.5, dict(S_IN, **staff_in(0.25, -1))),
    (6.75, dict(S_IN, **staff_in(-0.9, -1))),
    (6.95, dict(S_IN, **staff_in(-0.45, -1))),
    (7.15, dict(S_IN, **staff_in(-0.9, -1))),
    (7.4, dict(S_IN, **staff_in(0.25, -1))),
    (8.2, dict(at=S_AT, **S_REST)),
    (LOAD, dict(at=S_AT, **S_REST)),
]

# ---- the loader, on the left: powder, then the shell
L_AT = (-3.5, -0.6, -60)
BOX = (-4.6, 1.9)  # the shells' box
KEG = (-4.4, 0.3)
L_IN = dict(at=(-1.75, -1.9, -108), lean=(-44, 0, 0), drop=-0.1, wide=0.12, look=TUBE)
REACH = BEND_LOW
MX, MY, MZ = MOUTH


def shell(place, **k):
    """Between his two hands."""
    x, y, z = place[1:]
    r = 0.27
    side = {"f": np.array((0.31, 0, -0.95)), "b": np.array((1, 0, 0))}[place[0]] * r
    a, b = np.array((x, y, z)) + side, np.array((x, y, z)) - side
    return dict(prop=("shell", place, k.pop("way", (0, 1, 0))), R=(place[0], *a), L=(place[0], *b), **k)


LOADER = [
    (0, dict(at=L_AT, look=AHEAD, **EARS, **DUCK)),
    (0.7, dict(at=L_AT, look=AHEAD, **EARS, **DUCK)),
    (1.3, dict(at=L_AT, look=TUBE)),
    (3.6, dict(at=L_AT, look=TUBE)),
    (4.2, dict(at=(-2.9, 0.4, 90), prop=("powder", ("f", KEG[0], 0.3, KEG[1]), (0, 1, 0)), R=("f", KEG[0] + 0.1, 0.5, KEG[1] - 0.22), L=("f", KEG[0] + 0.1, 0.5, KEG[1] + 0.22), look=("f", KEG[0], 0, KEG[1]), **REACH)),
    (4.6, dict(at=(-2.9, 0.2, 40), prop=("powder", ("b", 0, -0.2, -1.1), (0, 1, 0)), R=("b", 0.22, -0.2, -1.05), L=("b", -0.22, -0.2, -1.05))),
    (5.2, dict(L_IN, prop=("powder", ("f", MX - 0.42, MY + 0.5, MZ - 0.1), (0.3, 1, 0)), R=("f", MX - 0.45, MY + 0.55, MZ - 0.32), L=("f", MX - 0.5, MY + 0.55, MZ + 0.12))),
    (5.5, dict(L_IN, prop=("powder", ("f", MX - 0.28, MY + 0.5, MZ - 0.1), (0.8, -0.6, 0)), R=("f", MX - 0.32, MY + 0.6, MZ - 0.32), L=("f", MX - 0.37, MY + 0.6, MZ + 0.12))),
    (5.95, dict(L_IN, prop=("powder", ("f", MX - 0.28, MY + 0.52, MZ - 0.1), (0.7, -0.8, 0)), R=("f", MX - 0.32, MY + 0.62, MZ - 0.32), L=("f", MX - 0.37, MY + 0.62, MZ + 0.12))),
    (6.4, dict(at=(-2.9, 0.2, 60), prop=("powder", ("b", 0, -0.3, -1.1), (0, 1, 0)), R=("b", 0.22, -0.3, -1.05), L=("b", -0.22, -0.3, -1.05))),
    (6.8, dict(at=(-2.9, 0.6, 100), prop=("powder", ("f", KEG[0], 0.3, KEG[1]), (0, 1, 0)), R=("f", KEG[0] + 0.1, 0.5, KEG[1] - 0.22), L=("f", KEG[0] + 0.1, 0.5, KEG[1] + 0.22), look=("f", KEG[0], 0, KEG[1]), **REACH)),
    (7.25, dict(at=(-2.95, 1.7, 94), prop=("shell", ("f", *(BOX[0] + 0.52, 0.42, BOX[1])), (0, 1, 0)), R=("f", BOX[0] + 0.52, 0.45, BOX[1] - 0.27), L=("f", BOX[0] + 0.52, 0.45, BOX[1] + 0.27), look=("f", BOX[0], 0, BOX[1]), **REACH)),
    (7.65, dict(at=(-2.95, 1.3, 60), **shell(("b", 0, -0.1, -1.05)))),
    (8.3, dict(at=(-2.6, -1.0, -60), **shell(("b", 0, -0.1, -1.05)))),
    (8.8, dict(L_IN, **shell(("f", *(MOUTH + D45 * 0.42)), way=tuple(D45)))),
    (9.1, dict(L_IN, **shell(("f", *(MOUTH + D45 * 0.05)), way=tuple(D45)))),
    (9.5, dict(L_IN, prop=("shell", ("f", *(MOUTH - D45 * 0.55)), tuple(D45)), R=("f", MX - 0.05, MY + 0.12, MZ - 0.15), L=("f", MX - 0.45, MY + 0.05, MZ + 0.2))),
    (9.9, dict(at=(-2.6, -1.3, -80), look=TUBE)),
    (10.7, dict(at=L_AT, look=TUBE)),
    (LOAD, dict(at=L_AT, look=AHEAD)),
]

# ---- the match, right behind
M_AT, M_BY = (3.9, 3.9, 35), (2.35, 2.35, 62)
M_UP = ("portfire", ("b", 1.05, -0.05, -1.0), (0.05, 0.95, -0.3))
VENT = np.array((0.0, 1.2, 0.2))
GRIP = np.array((1.9, 2.35, 0.9))


def lit(short):
    d = (VENT - GRIP) / np.linalg.norm(VENT - GRIP)
    return ("portfire", ("f", *(VENT - d * (3.1 + short) + (0, short * 0.5, 0))), tuple(d))


HOLD = dict(R=("p", 0), L=REST_L)
BEND = dict(lean=(-20, 0, 0), drop=-0.05)
MATCH = [
    (0, dict(at=M_BY, prop=lit(0.0), R=("p", 0), L=EARS["L"], look=AHEAD, **BEND)),
    (0.3, dict(at=(2.7, 2.7, 55), prop=M_UP, R=("p", 0), L=EARS["L"], **DUCK)),
    (0.9, dict(at=(3.3, 3.3, 45), prop=M_UP, R=("p", 0), L=EARS["L"], **DUCK)),
    (1.7, dict(at=M_AT, prop=M_UP, **HOLD)),
    (11.9, dict(at=M_AT, prop=M_UP, **HOLD)),
    (12.7, dict(at=M_BY, prop=lit(0.5), look=("f", *VENT), **HOLD, **BEND)),
    (LOAD, dict(at=M_BY, prop=lit(0.35), look=("f", *VENT), **HOLD, **BEND)),
]

load = {"chief": CHIEF, "sponge": SPONGE, "load": LOADER, "match": MATCH}


def fire(keys):
    return [(0, keys[-1][1]), (SHOT - 0.05, keys[0][1]), (TOUCH, keys[0][1])]


# ---- carried: two men take it by its sides, a third brings the box of shells, and the sponge and the match march along
CHANGE = 6.0  # seconds, either way
HEIGHT = 1.2  # how far off the ground they carry it
STEP = 3.8  # studs in two paces
CRATE_BY, CRATE_ON = (BOX[0], 0, BOX[1]), (0, 1.5, 5.6)  # the box beside the gun, and on the march
C_BACK = 1.4  # its bearer's middle behind the box's


def between(a, b, u):
    return tuple(p + (q - p) * u for p, q in zip(a, b))


def lifted(t):
    """The piece's height and turn and where the box is, t seconds into taking them up."""
    x, _, z = between(CRATE_BY, CRATE_ON, smooth((t - 2.9) / 2.7))
    return HEIGHT * smooth((t - 3.1) / 1.3), 0, x, CRATE_ON[1] * smooth((t - 1.6) / 1.1), z


def lowered(t):
    x, _, z = between(CRATE_ON, CRATE_BY, smooth((t - 0.4) / 2.7))
    turn = 5 * smooth((t - 4.2) / 0.3) - 8 * smooth((t - 4.5) / 0.3) + 3 * smooth((t - 4.8) / 0.3)  # laid on its line again
    return HEIGHT * (1 - smooth((t - 1.4) / 1.3)), turn, x, CRATE_ON[1] * (1 - smooth((t - 3.3) / 1.1)), z


def borne(t):
    return HEIGHT + 0.05 * np.sin(4 * np.pi * t), 0, CRATE_ON[0], CRATE_ON[1] + 0.05 * np.sin(4 * np.pi * t), CRATE_ON[2]


D.carried = {"lift": lifted, "lower": lowered, "carry": borne}
D.paces = {"carry": STEP}


def bearer(side):
    """One of the two who carry it, on its right (1) or left: facing it, bent to it from the waist, up with it in both
    hands, and turned to march with it in the near one."""
    near, far = ("L", "R") if side > 0 else ("R", "L")
    z = 0.17 + side * 0.8  # the right one toward its rear, the left one toward its muzzle: their heads pass each other
    both = {near: ("g", side * 0.95, 0.8, z + 0.6), far: ("g", side * 0.95, 0.8, z - 0.6)}
    facing = dict(at=(side * 2.5, z, side * 90), look=("g", 0, 0.6, z))
    bent = dict(facing, **BEND_LOW, **both)
    up = dict(facing, at=(side * 2.05, z, side * 90), lean=(-20, 0, 0), drop=-0.03, wide=0.05, **both)
    away = {far: ("b", side * 1.95, -0.65, -0.1)}  # his free arm goes out against the weight
    on = dict(at=(side * 2.35, z, 0), lean=(-3, 0, -side * 6), drop=-0.03, look=AHEAD, **{near: ("g", side * 0.95, 0.85, z)}, **away)
    return facing, bent, up, on


BY = {"chief": bearer(1), "load": bearer(-1)}
READY = {"chief": CHIEF[-1][1], "sponge": SPONGE[-1][1], "load": LOADER[-1][1], "match": MATCH[-1][1]}
# These two keep what they hold and march along, one ahead on the right and one behind.
ALONG = {
    "sponge": dict(at=(3.6, -4.2, 0), prop=S_HELD, R=("p", 1.7), look=AHEAD),
    "match": dict(at=(4.3, 4.0, 0), prop=M_UP, R=("p", 0), look=AHEAD),
}


def up(man):
    if man in ALONG:
        return [(0, READY[man]), (1.0 if man == "match" else 1.7, ALONG[man]), (CHANGE, ALONG[man])]
    facing, bent, stood, on = BY[man]
    round_ = [(1.35, dict(at=(1.9, 2.7, 50), look=("g", 0, 0.6, 0)))] if man == "chief" else []
    return [(0, READY[man]), *([(0.6, READY[man])] if round_ else []), *round_, (2.0, facing), (2.7, bent), (3.1, bent), (4.4, stood), (4.6, stood), (5.6, on), (CHANGE, on)]


def down(man):
    if man in ALONG:
        return [(0, ALONG[man]), (3.4, ALONG[man]), (5.4, READY[man]), (CHANGE, READY[man])]
    facing, bent, stood, on = BY[man]
    keys = [(0, on), (0.2, on), (1.2, stood), (1.4, stood), (2.7, bent), (2.9, bent)]
    if man == "chief":  # he shifts it onto its line before he steps back
        lay = dict(R=("g", 0.72, 0.8, 1.2), L=("g", -0.72, 0.8, 1.2), **NUDGE)
        return [*keys, (3.5, dict(at=(1.7, 2.9, 45), look=("g", 0, 0.8, 0))), (4.15, lay), (5.1, lay), (CHANGE, READY[man])]
    return [*keys, (3.6, facing), (4.8, {**READY[man], "look": ("g", 0, 1, 0)}), (CHANGE, READY[man])]


# The box's man: he stands behind it with its rope handles in his hands.
GRIPS = dict(R=("c", 0.8, 0.55, 0.3), L=("c", -0.8, 0.55, 0.3))
K_AT = (-4.45, 2.75, 0)
K_BY, K_ON = (CRATE_BY[0], CRATE_BY[2] + C_BACK, 0), (CRATE_ON[0], CRATE_ON[2] + C_BACK, 0)
K_LOW = dict(at=(K_BY[0], K_BY[1] + 0.25, 0), look=("c", 0, 0.3, 0), **BEND_LOW, **GRIPS)
K_UP = dict(at=K_BY, lean=(4, 0, 0), drop=-0.03, wide=0.05, look=AHEAD, **GRIPS)
K_GO = {**K_UP, "at": K_ON}
CRATE_UP = [(0, dict(at=K_AT)), (0.4, dict(at=K_AT)), (1.3, K_LOW), (1.6, K_LOW), (2.7, K_UP), (2.9, K_UP), (5.6, K_GO), (CHANGE, K_GO)]
CRATE_DOWN = [(0, K_GO), (0.4, K_GO), (3.1, K_UP), (3.3, K_UP), (4.4, K_LOW), (4.6, K_LOW), (5.4, dict(at=K_AT)), (CHANGE, dict(at=K_AT))]

lift = {**{m: up(m) for m in READY}, "crate": CRATE_UP}
lower = {**{m: down(m) for m in READY}, "crate": CRATE_DOWN}
carry = {m: [(0, k[-1][1]), (1.0, k[-1][1])] for m, k in lift.items()}

D.clips = {"load": (LOAD, load), "fire": (TOUCH, {**{m: fire(k) for m, k in load.items()}, "match": [(0, MATCH[-1][1]), (SHOT - 0.08, MATCH[0][1]), (SHOT, MATCH[0][1]), (TOUCH, MATCH[1][1])]}),
           "lift": (CHANGE, lift), "carry": (1.0, carry), "lower": (CHANGE, lower)}
D.shown = {("load", "load"): (4.2, 9.5), ("load", "chief"): (7.9, 9.3)}
DRILL = D
