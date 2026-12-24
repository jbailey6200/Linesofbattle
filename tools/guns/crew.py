"""
The gun crew's drill: what each man does from one shot to the next, and how the gun comes off its limber. Poses are
solved on the real soldier rig (tools/anim/rig.py). All in the gun's space, in studs: 0 on the ground under its axle where
it stands, x to its right, y up, z back (the muzzle looks along -z).

    python tools/guns/crew.py          each clip and how far any hand misses what it reaches for

A man is a list of keys. at: where he stands and his turn (degrees, 0 looks ahead, 90 to the gun's left). R, L: what
his hands are on: ("f", x, y, z) a place in the field, ("g", x, y, z) one on the gun (it recoils), ("b", x, y, z) from
his own middle, ("p", u) on what he holds, u studs along it. prop: where that is: (kind, place, the way it points).
His feet step by themselves.
"""

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "anim"))
from rig import MOT, T, X, Y, Z, musketT, nrm, rot, smooth, solve  # noqa: E402

FPS = 12
HIP = 3.0  # a man's middle above the ground
AXIS = 43.4 * 0.09  # the bore's height: the same on all three guns
MUZZLE = -3.24  # the British gun's; the men at the muzzle stand by it, so they shift with another gun's
VENT = 1.75
TOP = AXIS + 0.44
STAFF = 6.83  # the sponge staff, end to end; u runs from the rammer's end
DEEP = 5.05  # how far it goes in
LOAD, TOUCH, SHOT = 14.0, 0.75, 0.4  # the clips' lengths, and when the gun goes off in "fire"
BACK = 1.6  # the recoil


def gun_track(clip, t):
    """The gun: how far back it is, its turn (degrees), and its trail's lift (degrees)."""
    if clip == "load":
        if t < 0.4:
            return BACK * (1 - (1 - t / 0.4) ** 2.4), 0, 0
        return BACK * (1 - smooth((t - 1.15) / 1.35)), 0, 2.2 * float(np.sin(np.pi * np.clip((t - 1.0) / 1.6, 0, 1))) ** 0.5
    if clip == "unlimber":  # it starts hooked on, muzzle to the rear; swung about by the trail
        lift = 13 * (1 - smooth(t / 0.9)) + 6 * (smooth(t / 0.9) - smooth((t - 4.7) / 0.8))
        return 0, 180 * (1 - smooth((t - 1.0) / 3.7)), lift
    return 0, 0, 0


def on_gun(clip, t, p):
    back, turn, lift = gun_track(clip, t)
    q = np.array(p, float) - (0, 2.7, 0)
    q = rot(Y, turn) @ (rot(X, -lift) @ q)
    return q + (0, 2.7, back)


# ---- the clips. Hands default to resting at his sides.
REST_R, REST_L = ("b", 1.45, -0.95, -0.1), ("b", -1.45, -0.95, -0.1)
UPRIGHT = (0.04, 1, 0.02)


def staff_in(depth, end=1):
    """The staff in the bore: end 1 sponge first, -1 rammer first. Its place is its sponge end's."""
    if end == 1:
        return ("staff", ("f", 0, AXIS, MUZZLE + depth), (0, 0, 1))
    return ("staff", ("f", 0, AXIS, MUZZLE + depth - STAFF), (0, 0, -1))


def u_at(depth, z, end=1):
    """Which spot on the staff lies z studs ahead of the muzzle when it is depth in."""
    outer = STAFF - depth - z  # from the staff's outer end
    return outer if end == 1 else STAFF - outer


IN = (1.25, MUZZLE - 1.0, 90)  # the sponge man at the muzzle, facing the bore
OUT = (4.2, -4.5, 78)
HELD = ("staff", ("b", 1.55, 3.0, -0.75), (0.02, 1, 0.05))  # upright in his right hand, sponge up
READY = dict(R=("p", 3.05), L=REST_L)


def ram(t0, end, twist=0.0):
    """In with two strokes, a pause at the bottom, out with two."""
    a, b = DEEP * 0.5, DEEP
    k = []
    for dt, depth, z in ((0, 0.05, 2.9), (0.55, a, 0.55), (0.8, a, 2.9), (1.35, b, 0.55), (1.75, b, 0.55), (2.25, a, 2.9), (2.5, a, 0.55), (3.0, 0.05, 2.9)):
        k.append((t0 + dt, dict(at=IN, R=("p", u_at(depth, z, end)), L=("b", -1.0, -0.55, -0.75), prop=staff_in(depth, end), lean=(-6, 0, -9 if z > 1.5 else 9), look=("f", 0, AXIS, MUZZLE), wide=0.3)))
    return k


SPONGE = [
    (0, dict(at=OUT, prop=HELD, look=("f", 0, 4, -20), **READY)),
    (0.9, dict(at=OUT, prop=HELD, **READY)),
    (1.5, dict(at=(4.5, -5.3, 40), prop=("staff", ("f", 4.3, 0.55, -6.9), (0.0, -0.98, -0.12)), R=("p", 3.4), L=("p", 4.3), lean=(-14, 0, 0), drop=-0.12, look=("f", 4.3, 0.6, -6.9))),  # into the bucket
    (1.9, dict(at=(4.5, -5.3, 40), prop=("staff", ("f", 4.3, 0.95, -6.9), (0.0, -0.98, -0.12)), R=("p", 3.4), L=("p", 4.3), lean=(-14, 0, 0), drop=-0.12, look=("f", 4.3, 0.6, -6.9))),
    (2.2, dict(at=(4.5, -5.3, 40), prop=("staff", ("f", 4.3, 0.55, -6.9), (0.0, -0.98, -0.12)), R=("p", 3.4), L=("p", 4.3), lean=(-14, 0, 0), drop=-0.12, look=("f", 4.3, 0.6, -6.9))),
    (2.45, dict(at=(3.6, -5.3, 60), prop=("staff", ("f", 2.9, 1.7, -5.8), (-0.05, -0.75, 0.55)), R=("p", 3.6), L=("p", 4.7))),
    (2.85, dict(at=(2.1, -5.0, 85), prop=("staff", ("f", 0.6, 3.2, -4.3), (-0.05, -0.2, 0.98)), R=("p", 3.9), L=("p", 5.0))),
    *ram(3.35, 1),
    (6.65, dict(at=(1.6, MUZZLE - 1.3, 90), prop=("staff", ("f", 0.35, AXIS + 0.4, MUZZLE - 0.35), (0, 0.25, 1)), R=("p", 3.4), L=("p", 4.6))),
    (7.05, dict(at=(1.8, MUZZLE - 1.4, 90), prop=("staff", ("f", 0.45, 7.2, MUZZLE - 2.6), (0, 1, -0.05)), R=("p", 3.4), L=("b", -0.8, 0.3, -1.1))),  # end for end
    (7.5, dict(at=(1.6, MUZZLE - 1.3, 90), prop=("staff", ("f", 0.4, AXIS + 0.2, MUZZLE - 0.7 - STAFF), (0, 0.02, -1)), R=("p", STAFF - 3.4), L=("p", STAFF - 4.6))),
    *ram(8.35, -1),
    (11.7, dict(at=(2.4, -4.9, 88), prop=("staff", ("b", 1.2, 2.6, -1.0), (0.0, 0.9, -0.4)), R=("p", 3.2), L=("p", 4.4))),
    (12.4, dict(at=OUT, prop=HELD, **READY)),
    (LOAD, dict(at=OUT, prop=HELD, **READY)),
]

L_OUT, L_IN = (-4.2, -4.3, -78), (-1.35, MUZZLE - 0.55, -80)
CHEST = dict(R=("p", -0.25), L=("p", 0.35))
LOADER = [
    (0, dict(at=L_OUT, look=("f", 0, 4, -20))),
    (3.6, dict(at=L_OUT)),
    (4.3, dict(at=(-4.3, -4.0, 168), prop=("round", ("f", -4.4, 3.3, -2.35), (1, 0, 0)), R=("p", -0.25), L=("p", 0.35))),  # takes it from the runner
    (4.8, dict(at=(-4.3, -4.0, 168), prop=("round", ("b", 0, 0.1, -1.05), (1, 0, 0)), **CHEST)),
    (5.6, dict(at=(-4.0, -4.3, -80), prop=("round", ("b", 0, 0.1, -1.05), (-1, 0, 0)), **CHEST)),
    (6.7, dict(at=(-2.6, -4.6, -80), prop=("round", ("b", 0, 0.1, -1.05), (-1, 0, 0)), **CHEST)),
    (7.25, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE - 0.8), (0, 0, 1)), look=("f", 0, AXIS, MUZZLE), **CHEST)),
    (7.6, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE - 0.55), (0, 0, 1)), look=("f", 0, AXIS, MUZZLE), **CHEST)),
    (7.95, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE + 0.75), (0, 0, 1)), R=("f", -0.1, AXIS, MUZZLE - 0.15), L=("b", -0.7, 0.1, -1.0), look=("f", 0, AXIS, MUZZLE))),
    (8.4, dict(at=(-2.2, MUZZLE - 0.9, -80))),
    (9.4, dict(at=L_OUT)),
    (LOAD, dict(at=L_OUT)),
]

V_OUT, V_IN = (4.35, 2.3, 60), (1.62, 2.65, 90)
PUSH = dict(lean=(-26, 0, 0), drop=-0.18)
VENTSMAN = [
    (0, dict(at=V_OUT, look=("f", 0, 4, -20))),
    (0.95, dict(at=(4.0, 5.1, 8), R=("g", 3.45, 3.1, 2.55), L=("g", 2.7, 3.7, 2.55), **PUSH)),  # shoulder to the wheel
    (1.2, dict(at=(4.0, 5.1, 8), R=("g", 3.45, 3.1, 2.55), L=("g", 2.7, 3.7, 2.55), **PUSH)),
    (2.45, dict(at=(4.0, 3.75, 8), R=("g", 3.45, 3.1, 2.55), L=("g", 2.7, 3.7, 2.55), **PUSH)),
    (3.0, dict(at=(2.9, 4.1, 60))),
    (3.35, dict(at=V_IN, R=("g", 0.1, TOP + 0.12, VENT), L=("b", -1.1, -0.4, -0.7), look=("g", 0, TOP, VENT))),  # thumb on the vent while they sponge
    (11.3, dict(at=V_IN, R=("g", 0.1, TOP + 0.12, VENT), L=("b", -1.1, -0.4, -0.7), look=("g", 0, TOP, VENT))),
    (11.55, dict(at=V_IN, R=("g", 0.1, TOP + 0.75, VENT), L=("b", -0.9, -0.3, -0.8), look=("g", 0, TOP, VENT))),  # the pricker
    (11.75, dict(at=V_IN, R=("g", 0.1, TOP + 0.2, VENT), L=("b", -0.9, -0.3, -0.8), look=("g", 0, TOP, VENT))),
    (12.0, dict(at=V_IN, R=("b", 0.6, -0.75, -0.75), L=("b", -0.9, -0.3, -0.8), look=("b", 0.4, -0.6, -1))),  # a tube from his pouch
    (12.4, dict(at=V_IN, R=("g", 0.1, TOP + 0.2, VENT), L=("b", -0.9, -0.3, -0.8), look=("g", 0, TOP, VENT))),
    (12.6, dict(at=V_IN, R=("g", 0.1, TOP + 0.2, VENT), L=("b", -0.9, -0.3, -0.8), look=("g", 0, TOP, VENT))),
    (13.15, dict(at=(2.9, 4.1, 80))),
    (13.8, dict(at=V_OUT)),
    (LOAD, dict(at=V_OUT)),
]

F_AT = (-4.45, 2.75, -75)
MATCH_UP = ("portfire", ("b", 1.05, -0.05, -1.0), (0.05, 0.95, -0.3))
MATCH_BY = ("portfire", ("g", -2.95, TOP + 0.55, 2.3), (0.97, 0.12, -0.18))  # over the wheel, a hand short of the vent
MATCH_ON = ("portfire", ("g", -2.95, TOP + 0.45, 2.3), (0.985, -0.1, -0.18))
HOLD = dict(R=("p", 0), L=REST_L)
FIRER = [
    (0, dict(at=F_AT, prop=MATCH_ON, look=("g", 0, TOP, VENT), **HOLD)),
    (0.35, dict(at=F_AT, prop=MATCH_UP, look=("f", 0, 4, -20), **HOLD)),
    (0.95, dict(at=(-4.0, 5.1, -8), prop=("portfire", ("b", 1.5, -0.5, -0.5), (0.2, 0.9, 0.3)), R=("p", 0), L=("g", -3.3, 3.4, 2.55), **PUSH)),
    (1.2, dict(at=(-4.0, 5.1, -8), prop=("portfire", ("b", 1.5, -0.5, -0.5), (0.2, 0.9, 0.3)), R=("p", 0), L=("g", -3.3, 3.4, 2.55), **PUSH)),
    (2.45, dict(at=(-4.0, 3.75, -8), prop=("portfire", ("b", 1.5, -0.5, -0.5), (0.2, 0.9, 0.3)), R=("p", 0), L=("g", -3.3, 3.4, 2.55), **PUSH)),
    (3.2, dict(at=F_AT, prop=MATCH_UP, **HOLD)),
    (13.0, dict(at=F_AT, prop=MATCH_UP, **HOLD)),
    (13.6, dict(at=F_AT, prop=MATCH_BY, look=("g", 0, TOP, VENT), **HOLD)),
    (LOAD, dict(at=F_AT, prop=MATCH_BY, look=("g", 0, TOP, VENT), **HOLD)),
]

# The trail's end is at z = 8. The man there shifts the gun with his handspike, sights it and gives the word.
T_AT = (-2.6, 9.6, -20)
SPIKE_UP = ("handspike", ("b", -1.45, -0.6, -0.8), (-0.02, 1, -0.05))
LEFT_UP = dict(L=("p", 0.4), R=REST_R)
AWAY = ("f", 0, 4, -20)


def spike_in(s=0.0):
    return ("handspike", ("g", -0.25 + s, 3.0, 10.7), (0.03 - s * 0.1, -0.52, -0.85))


LEVER = dict(L=("p", 0.1), R=("p", 1.1))
SIGHT = dict(at=(-1.85, 4.5, -20), prop=("handspike", ("b", -1.6, -0.6, -0.5), (-0.1, 1, -0.02)), L=("p", 0.4), lean=(-24, 0, 0), drop=-0.3, look=AWAY)
TRAILMAN = [
    (0, dict(at=T_AT, prop=SPIKE_UP, look=AWAY, **LEFT_UP)),
    (0.7, dict(at=(-1.35, 11.7, -25), prop=spike_in(), lean=(-10, 0, 0), **LEVER)),
    (1.2, dict(at=(-1.35, 11.7, -25), prop=spike_in(), **LEVER, **PUSH)),
    (2.45, dict(at=(-1.35, 10.1, -25), prop=spike_in(), **LEVER, **PUSH)),
    (3.2, dict(at=T_AT, prop=SPIKE_UP, **LEFT_UP)),
    (8.4, dict(at=T_AT, prop=SPIKE_UP, **LEFT_UP)),
    (9.8, dict(R=("g", -0.15, 3.4, 2.75), **SIGHT)),  # a hand on the screw, his eye along the barrel
    (10.2, dict(R=("g", -0.15, 3.25, 2.75), **SIGHT)),
    (10.6, dict(R=("g", -0.15, 3.4, 2.75), **SIGHT)),
    (11.15, dict(at=(-2.0, 7.6, -22), prop=SPIKE_UP, look=AWAY, **LEFT_UP)),
    (11.8, dict(at=(-1.35, 10.1, -25), prop=spike_in(), lean=(-14, 0, 0), look=AWAY, **LEVER)),
    (12.15, dict(at=(-1.65, 10.1, -25), prop=spike_in(-0.35), lean=(-18, 0, 6), look=AWAY, **LEVER)),
    (12.5, dict(at=(-1.35, 10.1, -25), prop=spike_in(0.1), lean=(-18, 0, -6), look=AWAY, **LEVER)),
    (13.3, dict(at=T_AT, prop=SPIKE_UP, L=("p", 0.4), R=("b", 1.2, 1.4, -0.3), look=AWAY)),
    (LOAD, dict(at=T_AT, prop=SPIKE_UP, L=("p", 0.4), R=("b", 1.1, 2.35, 0.0), look=AWAY)),  # arm up: ready
]


def still(keys, seconds, **change):
    """His last key, held: for the short "fire" clip."""
    last = dict(keys[-1][1])
    return [(0, last), (seconds, {**last, **change})]


FIRE = {
    "sponge": [(0, SPONGE[-1][1]), (TOUCH, {**SPONGE[-1][1], "look": ("f", 0, 4, -20)})],
    "load": still(LOADER, TOUCH, look=("f", 0, 4, -20)),
    "vent": still(VENTSMAN, TOUCH, look=("f", 0, 4, -20)),
    "fire": [(0, FIRER[-1][1]), (SHOT - 0.08, FIRER[0][1]), (SHOT, FIRER[0][1]), (TOUCH, FIRER[1][1])],
    "trail": [(0, TRAILMAN[-1][1]), (0.25, {**TRAILMAN[-1][1], "R": ("b", 1.45, 0.3, -1.1)}), (TOUCH, TRAILMAN[0][1])],  # and it drops: fire
}

# Off the limber: two at the trail's handles carry it round, two push at the wheels, the fifth makes for his place.
OFF = 6.0
_swing = [1.0 + 3.7 * k / 8 for k in range(9)]


def by_gun(clip, side, spots, x, z, yaw, hands, **k):
    """Keys that keep a man beside a place on the turning gun."""
    out = []
    for t in spots:
        turn = gun_track(clip, t)[1]
        q = rot(Y, turn) @ np.array((x, 0, z), float)
        out.append((t, dict(at=(q[0], q[2], yaw + turn), **hands, **k)))
    return out


def bearer(side):
    hands = dict(R=("g", side * 0.6 + 0.25, 1.35, 6.9), L=("g", side * 0.6 - 0.25, 1.35, 6.4)) if side > 0 else dict(R=("g", -0.35, 1.35, 6.4), L=("g", -0.85, 1.35, 6.9))
    low = dict(lean=(-30, 0, 0), drop=-0.55)
    return [(0, by_gun("unlimber", side, [0], side * 1.9, 6.7, side * 90, hands, **low)[0][1]),
            *by_gun("unlimber", side, [0.9, *_swing[1:]], side * 1.9, 6.7, side * 90, hands, lean=(-22, 0, 0), drop=-0.35),
            (5.4, by_gun("unlimber", side, [5.4], side * 1.9, 6.7, side * 90, hands, lean=(-34, 0, 0), drop=-0.7)[0][1])]


def pusher(side):
    x = side * 4.35
    hands = dict(R=("g", side * 3.2 + 0.3, 3.2, 2.45 if side > 0 else 2.3), L=("g", side * 3.2 - 0.3, 3.2, 2.3 if side > 0 else 2.45))
    return by_gun("unlimber", side, [0, 0.9, *_swing[1:]], side * 3.5, 4.1, 0, hands, lean=(-20, 0, 0), drop=-0.1)


UNLIMBER = {
    "trail": [*bearer(-1), (OFF, dict(at=T_AT, look=AWAY))],
    "vent": [*bearer(1), (OFF, dict(at=V_OUT))],
    "sponge": [*pusher(1), (OFF, dict(at=OUT))],
    "load": [*pusher(-1), (OFF, dict(at=L_OUT))],
    "fire": [(0, dict(at=(-6.2, -2.2, 150))), (1.2, dict(at=(-6.2, -2.2, 150))), (3.4, dict(at=F_AT)), (OFF, dict(at=F_AT))],
}

# The mounted man who brings up the rounds: off the limber behind the gun, up the left side, and back for the next.
C_AT = (-1.6, 17.2, 176)  # at the limber's chest
C_BY = (-4.5, -0.5, 0)  # behind the loader, who turns to him
CARRY = dict(prop=("round", ("b", 0, 0.0, -1.05), (1, 0, 0)), **CHEST)
RUN = dict(lean=(-9, 0, 0))
CARRIER = [
    (0, dict(at=C_AT)),
    (0.5, dict(at=C_AT, R=("b", 0.45, 0.9, -1.5), L=("b", -0.45, 0.9, -1.5), look=("b", 0, 0.8, -2))),
    (1.0, dict(at=C_AT, prop=("round", ("b", 0, 0.8, -1.4), (1, 0, 0)), **CHEST)),
    (1.45, dict(at=(-2.8, 15.4, 60), **CARRY)),
    (2.45, dict(at=(-6.3, 9.5, 14), **CARRY, **RUN)),
    (3.45, dict(at=(-6.8, 2.6, -8), **CARRY, **RUN)),
    (4.1, dict(at=C_BY, **CARRY)),
    (4.3, dict(at=C_BY, prop=("round", ("f", -4.4, 3.3, -2.35), (1, 0, 0)), **CHEST)),
    (4.6, dict(at=C_BY)),
    (5.6, dict(at=(-6.8, 2.6, 186))),
    (7.2, dict(at=(-6.3, 9.5, 200))),
    (8.8, dict(at=(-3.0, 15.4, 215))),
    (9.6, dict(at=C_AT)),
    (LOAD, dict(at=C_AT)),
]
FIRE["carry"] = still(CARRIER, TOUCH)

CLIPS = {"load": (LOAD, {"trail": TRAILMAN, "sponge": SPONGE, "load": LOADER, "vent": VENTSMAN, "fire": FIRER, "carry": CARRIER}),
         "fire": (TOUCH, FIRE), "unlimber": (OFF, UNLIMBER)}
# When a man's thing is in his hands (outside these he has none, or it has gone into the gun).
SHOWN = {("load", "load"): (4.3, 7.95), ("load", "carry"): (0.85, 4.3)}

# On the road: how he sits, his middle at 0 (the seat is 1 below it). On a chest's lid, or astride a bench.
SEATS = {
    "chest": dict(foot=(0.5, -2.35, -1.75), hands=(1.2, -0.75, -0.55), lean=(-4, 0, 0)),
    "astride": dict(foot=(1.15, -2.5, -0.55), hands=(0.45, -0.65, -1.15), lean=(-6, 0, 0)),
}


def seated(name):
    s = SEATS[name]
    p = dict(root=(0, 0, 0), yaw=0, waist=s["lean"], poleR=(0.8, -1, 0.35), poleL=(-0.8, -1, 0.35), head=(2, 0), M=T())
    for n, h, k in (("R", "rh", 1), ("L", "lh", -1)):
        p["foot" + n], p["footYaw" + n], p["footPitch" + n] = np.array(s["foot"]) * (k, 1, 1), -8.0 * k, 0
        p[h] = np.array(s["hands"]) * (k, 1, 1)
    W = solve(p)
    W.pop("Musket")
    return W


# ---- solving
def body(at):
    return T(rot(Y, at[2]), (at[0], HIP, at[1]))


def spot(clip, t, h, B, prop=None):
    if h[0] == "f":
        return np.array(h[1:], float)
    if h[0] == "g":
        return on_gun(clip, t, h[1:])
    if h[0] == "b":
        return B.pt(h[1:])
    tip, d = prop
    return tip + d * h[1]


def prop_at(clip, t, key, B):
    """A held thing's 0 and direction. The staff is given by its sponge end and runs from its rammer's end."""
    kind, place, way = key
    d = np.array(way, float)
    if place[0] == "b":
        d = B.R @ d
    elif place[0] == "g":
        d = rot(Y, gun_track(clip, t)[1]) @ d
    d = nrm(d)
    p = spot(clip, t, place, B)
    return (p - d * STAFF, d) if kind == "staff" else (p, d)


def blend_way(a, b, u):
    if a @ b < -0.9:  # turned end for end: over the top
        a, b = a + np.array((0, 0.25, 0)) * u, b + np.array((0, 0.25, 0)) * (1 - u)
    return nrm(a * (1 - u) + b * u)


FILL = dict(lean=(0, 0, 0), drop=0.0, wide=0.0, R=REST_R, L=REST_L, prop=None, look=None)


def sample(clip, keys, t):
    i = max(j for j in range(len(keys)) if keys[j][0] <= t + 1e-9)
    (ta, a), (tb, b) = keys[i], keys[min(i + 1, len(keys) - 1)]
    a, b = {**FILL, **a}, {**FILL, **b}
    u = 0.0 if tb == ta else min(1.0, (t - ta) / (tb - ta))
    e = float(smooth(u)) if tb - ta > 0.2 else u
    turn = (b["at"][2] - a["at"][2] + 180) % 360 - 180
    at = (a["at"][0] + (b["at"][0] - a["at"][0]) * e, a["at"][1] + (b["at"][1] - a["at"][1]) * e, a["at"][2] + turn * e)
    if abs(tb - ta - 3.7 / 8) < 1e-6:  # walking round with the gun: no stopping at each key
        turn_now, turn_a = gun_track(clip, t)[1], gun_track(clip, ta)[1]
        r = rot(Y, turn_now - turn_a) @ np.array((a["at"][0], 0, a["at"][1]), float)
        at = (r[0], r[2], a["at"][2] + turn_now - turn_a)
    B = body(at)
    s = dict(at=at, B=B, lean=np.array(a["lean"]) * (1 - e) + np.array(b["lean"]) * e, drop=a["drop"] * (1 - e) + b["drop"] * e, wide=a["wide"] * (1 - e) + b["wide"] * e)
    pa = prop_at(clip, t, a["prop"], B) if a["prop"] else None
    pb = prop_at(clip, t, b["prop"], B) if b["prop"] else None
    prop = None
    if pa and pb:
        d = blend_way(pa[1], pb[1], e)
        kind = a["prop"][0]
        half = STAFF / 2 if kind == "staff" else 0  # a staff turns about its middle
        prop = ((pa[0] + pa[1] * half) * (1 - e) + (pb[0] + pb[1] * half) * e - d * half, d)
        s["kind"] = kind
    elif pa or pb:
        prop, s["kind"] = pa or pb, (a["prop"] or b["prop"])[0]
    s["prop"] = prop
    for n in "RL":
        ha, hb = a[n], b[n]
        if ha[0] == "p" and hb[0] == "p" and prop:
            s[n] = spot(clip, t, ("p", ha[1] * (1 - e) + hb[1] * e), B, prop)
        else:
            qa, qb = spot(clip, t, ha, B, prop), spot(clip, t, hb, B, prop)
            s[n] = qa * (1 - e) + qb * e
    la = spot(clip, t, a["look"], B) if a["look"] else B.pt((0, 0.9, -6))
    lb = spot(clip, t, b["look"], B) if b["look"] else B.pt((0, 0.9, -6))
    s["look"] = la * (1 - e) + lb * e
    return s


def foot_home(s, side):
    return s["B"].pt((side * (0.5 + s["wide"]), -HIP, 0.0)), s["at"][2]


def feet(track, dt):
    """Plants each foot and steps it when its place has moved on: one at a time, the furthest behind first."""
    down = {k: list(foot_home(track[0], k)) for k in (1, -1)}
    step, out, last = None, [], -1
    for i, s in enumerate(track):
        ahead = track[min(i + round(0.22 / dt), len(track) - 1)]
        if step is None:
            far = {}
            for k in (1, -1):
                home, yaw = foot_home(ahead, k)
                far[k] = np.linalg.norm(home - down[k][0]) + abs((yaw - down[k][1] + 180) % 360 - 180) / 60
            k = max(far, key=lambda q: far[q] + (0.25 if q != last else 0))
            if far[k] > 0.32:
                fast = min(1.0, far[k] / 1.6)
                step = [k, 0.0, 0.30 - 0.1 * fast, list(down[k])]
        now = {k: (down[k][0].copy(), down[k][1], 0.0) for k in down}
        if step:
            k, t, long, was = step
            t += dt
            u = min(1.0, t / long)
            left = max(0, long - t)
            land = track[min(i + round((left + 0.12) / dt), len(track) - 1)]
            home, yaw = foot_home(land, k)
            turn = (yaw - was[1] + 180) % 360 - 180
            e = u * u * (3 - 2 * u)
            p = was[0] * (1 - e) + home * e
            p[1] = 0.42 * np.sin(np.pi * u) * min(1, np.linalg.norm(home - was[0]) + 0.25)
            now[k] = (p, was[1] + turn * e, -22 * np.sin(np.pi * u))
            step[1] = t
            if u >= 1:
                down[k], step, last = [home * (1, 0, 1), was[1] + turn], None, k
        out.append(now)
    return out


def pose(s, planted, push):
    """One frame solved in the man's own space."""
    B, inv = s["B"], s["B"].inv()
    p = dict(root=(push[0], s["drop"] + push[1], push[2]), yaw=0, waist=tuple(s["lean"]), poleR=(0.8, -1, 0.35), poleL=(-0.8, -1, 0.35))
    for n, k in (("R", 1), ("L", -1)):
        q, yaw, toe = planted[k]
        p["foot" + n] = inv.pt(q)
        p["footYaw" + n] = (yaw - s["at"][2] + 180) % 360 - 180
        p["footPitch" + n] = toe
        p["rh" if k > 0 else "lh"] = inv.pt(s[n])
    look = inv.pt(s["look"]) - np.array((0, 1.5, 0))
    p["head"] = (float(np.clip(np.degrees(np.arctan2(look[1], np.hypot(look[0], look[2]))) - s["lean"][0] * 0.6, -30, 40)), float(np.clip(np.degrees(np.arctan2(-look[0], -look[2])) - s["lean"][1], -65, 65)))
    p["M"] = T()
    return p


def solved(clip, man, fps=FPS):
    """[(his place, his parts in his own space, what he holds in his own space or None, its kind, the misses)...]"""
    seconds, men = CLIPS[clip]
    keys = men[man]
    n = round(seconds * fps)
    sub = 5
    fine = [sample(clip, keys, min(seconds, i / (fps * sub))) for i in range(n * sub + 1)]
    steps = feet(fine, 1 / (fps * sub))
    track, planted = fine[::sub], steps[::sub]
    # He leans his whole body to what he can't reach, smoothly.
    pushes = []
    for s, f in zip(track, planted):
        push = np.zeros(3)
        for _ in range(6):
            p = pose(s, f, push)
            W = solve(p)
            for hand, name in (("rh", "RightHand"), ("lh", "LeftHand")):
                gap = np.array(p[hand]) - W[name].p
                if np.linalg.norm(gap) > 0.03:
                    push += gap * (0.75, 0.25, 0.75)
        room = np.hypot(push[0], push[2])
        if room > 0.9:
            push *= (0.9 / room, 1, 0.9 / room)
        push[1] = np.clip(push[1], -0.5, 0.1)
        pushes.append(push)
    pushes = np.array(pushes)
    pad = np.pad(pushes, ((1, 1), (0, 0)), "edge")
    pushes = (pad[:-2] + 2 * pad[1:-1] + pad[2:]) / 4
    out = []
    for s, f, push in zip(track, planted, pushes):
        p = pose(s, f, push)
        W = solve(p)
        W.pop("Musket")
        held = None
        if s["prop"] is not None:
            tip, d = s["prop"]
            inv = s["B"].inv()
            at0 = tip + d * ((38.5 * 0.09) if s["kind"] == "staff" else 0)
            z = -(inv.R @ d)
            side = np.cross((0, 1, 0), z) if abs(z[1]) < 0.95 else np.cross((0, 0, 1), z)
            side = nrm(side)
            held = T(np.stack([side, np.cross(z, side), z], 1), inv.pt(at0))
        miss = max(np.linalg.norm(np.array(p[h]) - W[n].p) for h, n in (("rh", "RightHand"), ("lh", "LeftHand")))
        out.append((s["at"], W, held, s.get("kind"), miss))
    return out


if __name__ == "__main__":
    for clip, (seconds, men) in CLIPS.items():
        for man in men:
            f = solved(clip, man)
            bad = [(round(i / FPS, 1), round(x[4], 2)) for i, x in enumerate(f) if x[4] > 0.12]
            print(clip, man, len(f), "worst reach %.2f" % max(x[4] for x in f), bad[:12])
