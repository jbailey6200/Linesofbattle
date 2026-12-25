"""
The drill at a wheeled gun (crew.py says how keys work). One set of keys, fitted to each gun: a longer barrel wants a
longer staff and another stroke of it, a heavier gun jumps further back and is run up again in two heaves, and the
12-pounder has two more men, on ropes from its axle's ends.
"""

import numpy as np

from crew import AHEAD, REST_L, REST_R, SHOT, TOUCH, Drill, X, Y, rot, smooth, still  # noqa: F401

AXIS = 43.4 * 0.09  # the bore's height: the same on every gun
OFF = 6.0  # seconds to come off the limber
FROM, RECOIL = 1.15, 0.4  # the crew runs it up again from here; how long it rolls back

# muzzle, vent: how far ahead and behind the axle they are; top: the barrel's top above its middle; staff: the sponge's
# length, deep: how far it goes in, strokes: in how many; back: the recoil; up: when it is run up again, in how many
# heaves; trail: how much longer than the British gun's; hold: where the bearers have the trail; screw: a hand on it.
GUNS = {
    # The 6-pounders. Made at the British one; GunKit's reach shifts the men for the others.
    "six": dict(muzzle=3.24, vent=1.75, top=0.44, staff=6.83, deep=5.05, strokes=2, back=1.6, up=2.5, heaves=1, trail=0.0, hold=(0.6, 1.35, 6.65), screw=(-0.15, 3.4, 2.75)),
    "nine": dict(muzzle=3.83, vent=2.1, top=0.58, staff=7.9, deep=6.0, strokes=3, back=2.2, up=3.35, heaves=2, trail=0.42, hold=(0.72, 1.3, 7.0), screw=(-0.15, 3.4, 3.2)),
    "twelve": dict(muzzle=4.73, vent=2.64, top=0.64, staff=9.1, deep=7.2, strokes=3, back=3.0, up=4.0, heaves=2, trail=0.9, hold=(1.3, 1.1, 7.45), screw=(-0.45, 3.3, 3.45), ropes=True),
    "austrian12": dict(muzzle=4.19, vent=1.92, top=0.58, staff=8.3, deep=6.05, strokes=3, back=2.8, up=3.9, heaves=2, trail=2.0, hold=(0.92, 1.3, 9.35), screw=(-0.36, 2.7, 3.35), ropes=True),
    # The unicorn, short and wide; the Russian 12-pounder on the same carriage shares it.
    "unicorn": dict(muzzle=2.76, vent=1.76, top=0.65, staff=6.4, deep=4.3, strokes=2, back=2.5, up=3.7, heaves=2, trail=0.58, hold=(1.25, 0.95, 7.4), screw=(-0.4, 2.6, 3.7)),
}


def tracker(g):
    """The gun: how far back it is, its turn (degrees), its trail's lift (degrees)."""
    back, run = g["back"], g["up"] - FROM

    def track(clip, t):
        if clip == "load":
            lift = 2.2 * float(np.sin(np.pi * np.clip((t - FROM + 0.15) / (run + 0.25), 0, 1))) ** 0.5
            if t < RECOIL:
                return back * (1 - (1 - t / RECOIL) ** 2.4), 0, 0, 0
            n = g["heaves"]
            return back * (1 - sum(smooth((t - FROM) / run * n - k) for k in range(n)) / n), 0, lift, 0
        if clip == "unlimber":  # it starts hooked on, muzzle to the rear; swung about by the trail
            lift = 13 * (1 - smooth(t / 0.9)) + 6 * (smooth(t / 0.9) - smooth((t - 4.7) / 0.8))
            return 0, 180 * (1 - smooth((t - 1.0) / 3.7)), lift, 0
        return 0, 0, 0, 0

    return track


def drill(g):
    D = Drill(tracker(g), staff=g["staff"])
    MUZZLE, VENT, TOP, STAFF, DEEP, BACK, UP = -g["muzzle"], g["vent"], AXIS + g["top"], g["staff"], g["deep"], g["back"], g["up"]
    far, dv, ds = g["trail"], g["vent"] - 1.75, g["staff"] - 6.83
    # The clock against the 6-pounder's: later after the longer run up, then once more after each longer sponging.
    RAM = 1.9 + 0.55 * g["strokes"]  # how long the staff is in the bore
    a = UP - 2.5
    b = a + RAM - 3.0
    c = b + RAM - 3.0
    LOAD = 14.0 + c

    # ---- 2, right of the muzzle: the sponge
    IN = (1.25, MUZZLE - 1.0, 90)  # at the muzzle, facing the bore
    OUT = (4.2, MUZZLE - 1.26, 78)
    HELD = ("staff", ("b", 1.55, 3.0 + ds * 0.55, -0.75), (0.02, 1, 0.05))  # upright in his right hand, sponge up
    READY = dict(R=("p", 3.05 + ds * 0.45), L=REST_L)

    def staff_in(depth, end=1):
        """The staff in the bore: end 1 sponge first, -1 rammer first. Its place is its sponge end's."""
        if end == 1:
            return ("staff", ("f", 0, AXIS, MUZZLE + depth), (0, 0, 1))
        return ("staff", ("f", 0, AXIS, MUZZLE + depth - STAFF), (0, 0, -1))

    def u_at(depth, z, end=1):
        """Which spot on the staff lies z studs ahead of the muzzle when it is depth in."""
        outer = STAFF - depth - z  # from the staff's outer end
        return outer if end == 1 else STAFF - outer

    def ram(t0, end):
        """In with two or three strokes, a pause at the bottom, and out again."""
        n = g["strokes"]
        step = DEEP / n
        spots = [(0, 0.05, 2.9)]
        t = 0.0
        for k in range(n):
            t += 0.55
            spots.append((t, step * (k + 1), 0.55))
            if k < n - 1:
                t += 0.25
                spots.append((t, step * (k + 1), 2.9))
        t += 0.4
        spots.append((t, DEEP, 0.55))
        for k in range(1, n):  # out: the last pull brings it all
            t += (RAM - 0.5 - t) / (n - k) - 0.25 if n > 2 else 0.5
            spots.append((t, DEEP - step * k, 2.9))
            t += 0.25
            spots.append((t, DEEP - step * k, 0.55))
        spots.append((RAM, 0.05, 2.9))
        return [(t0 + dt, dict(at=IN, R=("p", u_at(depth, z, end)), L=("b", -1.0, -0.55, -0.75), prop=staff_in(depth, end), lean=(-6, 0, -9 if z > 1.5 else 9), look=("f", 0, AXIS, MUZZLE), wide=0.3))
                for dt, depth, z in spots]

    dip = dict(at=(4.5, MUZZLE - 2.06, 40), R=("p", 3.4 + ds), L=("p", 4.3 + ds), lean=(-14, 0, 0), look=("f", 4.3, 0.6, MUZZLE - 3.66))
    WET = lambda h: ("staff", ("f", 4.3, h, MUZZLE - 3.66), (0.0, -0.98, -0.12))  # noqa: E731
    second = 3.35 + a + RAM + 2.0
    SPONGE = [
        (0, dict(at=OUT, prop=HELD, look=AHEAD, **READY)),
        (0.9 + a, dict(at=OUT, prop=HELD, **READY)),
        (1.5 + a, dict(prop=WET(0.55), drop=-0.12, **dip)),  # into the bucket
        (1.9 + a, dict(prop=WET(0.95), drop=-0.12, **dip)),
        (2.2 + a, dict(prop=WET(0.55), drop=-0.12, **dip)),
        (2.45 + a, dict(at=(3.6, MUZZLE - 2.06, 60), prop=("staff", ("f", 2.9, 1.7, MUZZLE - 2.56), (-0.05, -0.75, 0.55)), R=("p", 3.6 + ds), L=("p", 4.7 + ds))),
        (2.85 + a, dict(at=(2.1, MUZZLE - 1.76, 85), prop=("staff", ("f", 0.6, 3.2, MUZZLE - 1.06), (-0.05, -0.2, 0.98)), R=("p", 3.9 + ds), L=("p", 5.0 + ds))),
        *ram(3.35 + a, 1),
        (second - 1.7, dict(at=(1.6, MUZZLE - 1.3, 90), prop=("staff", ("f", 0.35, AXIS + 0.4, MUZZLE - 0.35), (0, 0.25, 1)), R=("p", 3.4 + ds), L=("p", 4.6 + ds))),
        (second - 1.3, dict(at=(1.8, MUZZLE - 1.4, 90), prop=("staff", ("f", 0.45, 7.2 + ds * 0.5, MUZZLE - 2.6), (0, 1, -0.05)), R=("p", 3.4 + ds * 0.5), L=("b", -0.8, 0.3, -1.1))),  # end for end
        (second - 0.85, dict(at=(1.6, MUZZLE - 1.3, 90), prop=("staff", ("f", 0.4, AXIS + 0.2, MUZZLE - 0.7 - STAFF), (0, 0.02, -1)), R=("p", 3.43), L=("p", 2.23))),
        *ram(second, -1),
        (11.7 + c, dict(at=(2.4, MUZZLE - 1.66, 88), prop=("staff", ("b", 1.2, 2.6 + ds * 0.55, -1.0), (0.0, 0.9, -0.4)), R=("p", 3.2 + ds * 0.45), L=("p", 4.4 + ds * 0.45))),
        (12.4 + c, dict(at=OUT, prop=HELD, **READY)),
        (LOAD, dict(at=OUT, prop=HELD, **READY)),
    ]

    # ---- 3, left of the muzzle: the round
    L_OUT, L_IN = (-4.2, MUZZLE - 1.06, -78), (-1.35, MUZZLE - 0.55, -80)
    CHEST = dict(R=("p", -0.25), L=("p", 0.35))
    AT_MOUTH = ("f", 0, AXIS, MUZZLE)
    GIVEN = ("round", ("f", -4.4, 3.3, MUZZLE + 0.89), (1, 0, 0))
    LOADER = [
        (0, dict(at=L_OUT, look=AHEAD)),
        (3.6 + b, dict(at=L_OUT)),
        (4.3 + b, dict(at=(-4.3, MUZZLE - 0.76, 168), prop=GIVEN, **CHEST)),  # takes it from the runner
        (4.8 + b, dict(at=(-4.3, MUZZLE - 0.76, 168), prop=("round", ("b", 0, 0.1, -1.05), (1, 0, 0)), **CHEST)),
        (5.6 + b, dict(at=(-4.0, MUZZLE - 1.06, -80), prop=("round", ("b", 0, 0.1, -1.05), (-1, 0, 0)), **CHEST)),
        (6.7 + b, dict(at=(-2.6, MUZZLE - 1.36, -80), prop=("round", ("b", 0, 0.1, -1.05), (-1, 0, 0)), **CHEST)),
        (7.25 + b, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE - 0.8), (0, 0, 1)), look=AT_MOUTH, **CHEST)),
        (7.6 + b, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE - 0.55), (0, 0, 1)), look=AT_MOUTH, **CHEST)),
        (7.95 + b, dict(at=L_IN, prop=("round", ("f", 0, AXIS, MUZZLE + 0.75), (0, 0, 1)), R=("f", -0.1, AXIS, MUZZLE - 0.15), L=("b", -0.7, 0.1, -1.0), look=AT_MOUTH)),
        (8.4 + b, dict(at=(-2.2, MUZZLE - 0.9, -80))),
        (9.4 + b, dict(at=L_OUT)),
        (LOAD, dict(at=L_OUT)),
    ]

    # ---- 4 and 5, behind the wheels: the vent and the match. Both run the gun up first, shoulder to the wheel.
    PUSH = dict(lean=(-26, 0, 0), drop=-0.18)

    def heave(side, z0, z1, x, **k):
        """At the gun as it is run up: his way in step with its heaves."""
        n = g["heaves"]
        out = [(0.95, dict(at=(x, z0 + BACK, side), **k)), (FROM, dict(at=(x, z0 + BACK, side), **k))]
        for i in range(1, n):
            out.append((FROM + (UP - FROM) * i / n, dict(at=(x, z1 + BACK * (1 - i / n), side), **k)))
        return [*out, (UP - 0.05, dict(at=(x, z1, side), **k))]

    V_OUT, V_IN = (4.35, 2.3 + dv, 60), (1.62, 2.65 + dv, 90)
    ON_VENT = ("g", 0, TOP, VENT)
    THUMB = dict(at=V_IN, R=("g", 0.1, TOP + 0.12, VENT), L=("b", -1.1, -0.4, -0.7), look=ON_VENT)
    PRICK = dict(at=V_IN, L=("b", -0.9, -0.3, -0.8), look=ON_VENT)
    VENTSMAN = [
        (0, dict(at=V_OUT, look=AHEAD)),
        *heave(8, 3.5, 3.75, 4.0, R=("g", 3.45, 3.1, 2.55), L=("g", 2.7, 3.7, 2.55), **PUSH),
        (3.0 + a, dict(at=(2.9, 4.1 + dv, 60))),
        (3.35 + a, THUMB),  # thumb on the vent while they sponge
        (11.3 + c, THUMB),
        (11.55 + c, dict(R=("g", 0.1, TOP + 0.75, VENT), **PRICK)),  # the pricker
        (11.75 + c, dict(R=("g", 0.1, TOP + 0.2, VENT), **PRICK)),
        (12.0 + c, dict(at=V_IN, R=("b", 0.6, -0.75, -0.75), L=("b", -0.9, -0.3, -0.8), look=("b", 0.4, -0.6, -1))),  # a tube from his pouch
        (12.4 + c, dict(R=("g", 0.1, TOP + 0.2, VENT), **PRICK)),
        (12.6 + c, dict(R=("g", 0.1, TOP + 0.2, VENT), **PRICK)),
        (13.15 + c, dict(at=(2.9, 4.1 + dv, 80))),
        (13.8 + c, dict(at=V_OUT)),
        (LOAD, dict(at=V_OUT)),
    ]
    F_AT = (-4.45, 2.75 + dv, -75)
    MATCH_UP = ("portfire", ("b", 1.05, -0.05, -1.0), (0.05, 0.95, -0.3))
    MATCH_BY = ("portfire", ("g", -2.95, TOP + 0.55, 2.3 + dv), (0.97, 0.12, -0.18))  # over the wheel, a hand short of the vent
    MATCH_ON = ("portfire", ("g", -2.95, TOP + 0.45, 2.3 + dv), (0.985, -0.1, -0.18))
    HOLD = dict(R=("p", 0), L=REST_L)
    FIRER = [
        (0, dict(at=F_AT, prop=MATCH_ON, look=ON_VENT, **HOLD)),
        (0.35, dict(at=F_AT, prop=MATCH_UP, look=AHEAD, **HOLD)),
        *heave(-8, 3.5, 3.75, -4.0, prop=("portfire", ("b", 1.5, -0.5, -0.5), (0.2, 0.9, 0.3)), R=("p", 0), L=("g", -3.3, 3.4, 2.55), **PUSH),
        (3.2 + a, dict(at=F_AT, prop=MATCH_UP, **HOLD)),
        (13.0 + c, dict(at=F_AT, prop=MATCH_UP, **HOLD)),
        (13.6 + c, dict(at=F_AT, prop=MATCH_BY, look=ON_VENT, **HOLD)),
        (LOAD, dict(at=F_AT, prop=MATCH_BY, look=ON_VENT, **HOLD)),
    ]

    # ---- 1, at the trail's end: he shifts the gun with his handspike, sights it and gives the word.
    T_AT = (-2.6, 9.6 + far, -20)
    SPIKE_UP = ("handspike", ("b", -1.45, -0.6, -0.8), (-0.02, 1, -0.05))
    LEFT_UP = dict(L=("p", 0.4), R=REST_R)

    def spike_in(s=0.0):
        return ("handspike", ("g", -0.25 + s, 3.0, 10.7 + far), (0.03 - s * 0.1, -0.52, -0.85))

    LEVER = dict(L=("p", 0.1), R=("p", 1.1))
    SIGHT = dict(at=(-1.85, 4.5 + g["screw"][2] - 2.75, -20), prop=("handspike", ("b", -1.6, -0.6, -0.5), (-0.1, 1, -0.02)), L=("p", 0.4), lean=(-24, 0, 0), drop=-0.3, look=AHEAD)
    sx, sy, sz = g["screw"]
    TRAILMAN = [
        (0, dict(at=T_AT, prop=SPIKE_UP, look=AHEAD, **LEFT_UP)),
        (0.7, dict(at=(-1.35, 10.1 + far + BACK, -25), prop=spike_in(), lean=(-10, 0, 0), **LEVER)),
        *heave(-25, 10.1 + far, 10.1 + far, -1.35, prop=spike_in(), **LEVER, **PUSH)[1:],
        (3.2 + a, dict(at=T_AT, prop=SPIKE_UP, **LEFT_UP)),
        (8.4 + c, dict(at=T_AT, prop=SPIKE_UP, **LEFT_UP)),
        (9.8 + c, dict(R=("g", sx, sy, sz), **SIGHT)),  # a hand on the screw, his eye along the barrel
        (10.2 + c, dict(R=("g", sx, sy - 0.15, sz), **SIGHT)),
        (10.6 + c - (0.4 if far > 1 else 0), dict(R=("g", sx, sy, sz), **SIGHT)),  # further to go behind a long trail
        (11.15 + c, dict(at=(-2.0, 7.6 + far, -22), prop=SPIKE_UP, look=AHEAD, **LEFT_UP)),
        (11.8 + c, dict(at=(-1.35, 10.1 + far, -25), prop=spike_in(), lean=(-14, 0, 0), look=AHEAD, **LEVER)),
        (12.15 + c, dict(at=(-1.65, 10.1 + far, -25), prop=spike_in(-0.35), lean=(-18, 0, 6), look=AHEAD, **LEVER)),
        (12.5 + c, dict(at=(-1.35, 10.1 + far, -25), prop=spike_in(0.1), lean=(-18, 0, -6), look=AHEAD, **LEVER)),
        (13.3 + c, dict(at=T_AT, prop=SPIKE_UP, L=("p", 0.4), R=("b", 1.2, 1.4, -0.3), look=AHEAD)),
        (LOAD, dict(at=T_AT, prop=SPIKE_UP, L=("p", 0.4), R=("b", 1.1, 2.35, 0.0), look=AHEAD)),  # arm up: ready
    ]

    # ---- 6, mounted: he brings up the rounds, off the limber behind the gun, up the left side, and back for the next.
    C_AT = (-1.6, 17.2, 176)  # at the limber's chest
    C_BY = (-4.5, MUZZLE + 2.74, 0)  # behind the loader, who turns to him
    CARRY = dict(prop=("round", ("b", 0, 0.0, -1.05), (1, 0, 0)), **CHEST)
    RUN = dict(lean=(-9, 0, 0))
    CARRIER = [
        (0, dict(at=C_AT)),
        *([(b, dict(at=C_AT))] if b > 0.01 else []),
        (0.5 + b, dict(at=C_AT, R=("b", 0.45, 0.9, -1.5), L=("b", -0.45, 0.9, -1.5), look=("b", 0, 0.8, -2))),
        (1.0 + b, dict(at=C_AT, prop=("round", ("b", 0, 0.8, -1.4), (1, 0, 0)), **CHEST)),
        (1.45 + b, dict(at=(-2.8, 15.4, 60), **CARRY)),
        (2.45 + b, dict(at=(-6.3, 9.5, 14), **CARRY, **RUN)),
        (3.45 + b, dict(at=(-6.8, 2.6, -8), **CARRY, **RUN)),
        (4.1 + b, dict(at=C_BY, **CARRY)),
        (4.3 + b, dict(at=C_BY, prop=GIVEN, **CHEST)),
        (4.6 + b, dict(at=C_BY)),
        (5.6 + b, dict(at=(-6.8, 2.6, 186))),
        (7.2 + b, dict(at=(-6.3, 9.5, 200))),
        (8.8 + b, dict(at=(-3.0, 15.4, 215))),
        (9.6 + b, dict(at=C_AT)),
        (LOAD, dict(at=C_AT)),
    ]

    # ---- 8 and 9, the 12-pounder's two more: a rope each from the axle's end, leaning back against the gun's weight.
    def hauler(side):
        H_AT = (side * 7.5, -3.4, side * 20)
        way = np.array((side * 0.42, 0.03, -1.0))
        way /= np.linalg.norm(way)
        hook = np.array((side * 3.95, 2.62, 0.0))
        hands = hook + way * 5.45
        off = (hands[0] + side * 0.42, hands[2] - 1.0)
        pull = dict(prop=("rope", ("g", *hook), tuple(way)), R=("p", 5.5), L=("p", 5.1), look=("g", *hook))
        turn = side * 157
        return [(0, dict(at=H_AT, look=AHEAD)), (0.4, dict(at=H_AT)),
                (0.85, dict(at=(off[0], off[1] + BACK + 0.5, turn), **pull)),
                (FROM, dict(at=(off[0], off[1] + BACK, turn), lean=(12, 0, 0), drop=-0.25, **pull)),
                (FROM + (UP - FROM) / 2 - 0.05, dict(at=(off[0], off[1] + BACK / 2, turn), lean=(20, 0, 0), drop=-0.3, **pull)),
                (FROM + (UP - FROM) / 2 + 0.2, dict(at=(off[0], off[1] + BACK / 2, turn), lean=(10, 0, 0), drop=-0.22, **pull)),
                (UP - 0.05, dict(at=(off[0], off[1], turn), lean=(20, 0, 0), drop=-0.3, **pull)),
                (UP + 0.35, dict(at=(off[0], off[1] + 0.3, turn), **pull)),
                (UP + 1.4, dict(at=H_AT)), (LOAD, dict(at=H_AT, look=AHEAD))]

    load = {"trail": TRAILMAN, "sponge": SPONGE, "load": LOADER, "vent": VENTSMAN, "fire": FIRER, "carry": CARRIER}
    FIRE = {
        "sponge": [(0, SPONGE[-1][1]), (TOUCH, {**SPONGE[-1][1], "look": AHEAD})],
        "load": still(LOADER, TOUCH, look=AHEAD),
        "vent": still(VENTSMAN, TOUCH, look=AHEAD),
        "fire": [(0, FIRER[-1][1]), (SHOT - 0.08, FIRER[0][1]), (SHOT, FIRER[0][1]), (TOUCH, FIRER[1][1])],
        "trail": [(0, TRAILMAN[-1][1]), (0.25, {**TRAILMAN[-1][1], "R": ("b", 1.45, 0.3, -1.1)}), (TOUCH, TRAILMAN[0][1])],  # and it drops: fire
        "carry": still(CARRIER, TOUCH),
    }

    # ---- Off the limber: two at the trail's handles carry it round, two push at the wheels, the fifth makes for his place.
    _swing = [1.0 + 3.7 * k / 8 for k in range(9)]
    hx, hy, hz = g["hold"]

    def by_gun(spots, x, z, yaw, hands, **k):
        """Keys that keep a man beside a place on the turning gun."""
        out = []
        for t in spots:
            turn = D.track("unlimber", t)[1]
            q = rot(Y, turn) @ np.array((x, 0, z), float)
            out.append((t, dict(at=(q[0], q[2], yaw + turn), **hands, **k)))
        return out

    def bearer(side, off=5.4):
        hands = dict(R=("g", hx + 0.25, hy, hz + 0.25), L=("g", hx - 0.25, hy, hz - 0.25)) if side > 0 else dict(R=("g", 0.25 - hx, hy, hz - 0.25), L=("g", -hx - 0.25, hy, hz + 0.25))
        at = (side * (hx + 1.3), hz + 0.05, side * 90, hands)
        return [*by_gun([0], *at, lean=(-30, 0, 0), drop=-0.55),
                *by_gun([0.9, *_swing[1:]], *at, lean=(-22, 0, 0), drop=-0.35),
                *by_gun([off], *at, lean=(-34, 0, 0), drop=-0.7)]

    def pusher(side):
        hands = dict(R=("g", side * 3.2 + 0.3, 3.2, 2.45 if side > 0 else 2.3), L=("g", side * 3.2 - 0.3, 3.2, 2.3 if side > 0 else 2.45))
        return by_gun([0, 0.9, *_swing[1:]], side * 3.5, 4.1, 0, hands, lean=(-20, 0, 0), drop=-0.1)

    UNLIMBER = {
        "trail": [*bearer(-1), (OFF, dict(at=T_AT, look=AHEAD))],
        "vent": [*bearer(1, 4.95 if far > 1 else 5.4), (OFF, dict(at=V_OUT))],
        "sponge": [*pusher(1), (OFF, dict(at=OUT))],
        "load": [*pusher(-1), (OFF, dict(at=L_OUT))],
        "fire": [(0, dict(at=(-6.2, -2.2, 150))), (1.0, dict(at=(-6.2, -2.2, 160))), (2.2, dict(at=(-6.7, 2.2, 190))),  # round behind the men at the wheels
                 (3.2, dict(at=(-5.1, 6.2, 20))), (5.0, dict(at=(-5.1, 6.2, 0))), (5.9, dict(at=F_AT)), (OFF, dict(at=F_AT))],
    }
    shown = {("load", "load"): (4.3 + b, 7.95 + b), ("load", "carry"): (0.85 + b, 4.3 + b)}
    if g.get("ropes"):
        for name, side in (("right", 1), ("left", -1)):
            load[name] = hauler(side)
            FIRE[name] = still(load[name], TOUCH)
            # Hands on the wheel's front while the others push behind it, then to his place.
            lay = dict(R=("g", side * 2.95 + 0.25, 3.3, -2.35), L=("g", side * 2.95 - 0.25, 3.3, -2.35))
            UNLIMBER[name] = [*by_gun([0, 0.9, *_swing[1:]], side * 3.2, -3.9, 180, lay, lean=(-6, 0, 0)), (OFF, dict(at=load[name][0][1]["at"]))]
            shown["load", name] = (0.8, UP + 0.4)
    D.clips = {"load": (LOAD, load), "fire": (TOUCH, FIRE), "unlimber": (OFF, UNLIMBER)}
    D.shown = shown
    return D


DRILLS = {name: drill(g) for name, g in GUNS.items()}
