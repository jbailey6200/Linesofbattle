"""
The big mortars' drill (crew.py says how keys work), after the French one: run the bed forward again, tube upright, sponge,
powder, ram; two men bring a bomb on a bar and let it down the mouth; tube down to 45 degrees, one lays it by a plumb
line while another shifts the bed with a handspike, prime, stand clear, fire, hands over the ears.

Six men: chief, sponge, spike (handspike), right and left (they carry the bomb), match. Studs, 0 on the ground under
the trunnions.
"""

import numpy as np

from crew import AHEAD, REST_L, REST_R, SHOT, TOUCH, Drill, smooth

LOAD = 20.0
STAFF = 4.5  # its short sponge
BACK = 0.5  # how far the bed slides back

# up: the trunnions' height; rim: the mouth's with the tube upright; bar: how far the bar is above the bomb's middle, bomb:
# that one's height on the pile; wide: half the tube's thickness; push: where the bed is pushed from behind; bolt: where
# the handspike shifts it; rear: what it tips about; vent and grip: the match's end and the hand that holds it;
# stoop: how far he bends to prime it.
MORTARS = {
    "mortar": dict(up=1.935, rim=4.15, bar=0.77, bomb=0.67, wide=0.88, push=(1.25, 0.85, 2.3, 0.95), bolt=(-2.0, 0.6, 2.1), rear=2.6, vent=(0, 2.72, 0.45), grip=(-1.95, 3.35, 2.45)),
    "teninch": dict(up=1.593, rim=4.2, bar=0.63, bomb=0.55, wide=0.8, push=(1.28, 0.95, 1.55, 1.55), bolt=(-1.64, 0.78, 1.31), rear=1.9, vent=(0, 2.2, 0.45), grip=(-1.95, 2.95, 2.45), stoop=(-20, -0.45)),
}


def drill(g):
    UP, RIM, BAR, BOMB, WIDE = g["up"], g["rim"], g["bar"], g["bomb"], g["wide"]

    def track(clip, t):
        """How far back the bed is, its turn, its tip (none), and the tube's height (degrees)."""
        if clip != "load":
            return 0, 0, 0, 45
        back = BACK * (1 - (1 - min(t / 0.25, 1)) ** 2) * (1 - smooth((t - 1.75) / 0.9))
        tube = 45 + 43 * (smooth((t - 3.3) / 1.1) - smooth((t - 12.9) / 1.3))
        turn = 2.6 * smooth((t - 15.8) / 0.5) - 4.2 * smooth((t - 16.4) / 0.5) + 1.6 * smooth((t - 16.9) / 0.3)
        return back, turn, 0, tube  # it slides flat: at 45 degrees the shot presses the bed down (docs/guns-models.md)

    D = Drill(track, pivot=(0, 0.2, g["rear"]), trunnion=(0, UP, 0), staff=STAFF)
    EARS = dict(R=("b", 0.62, 1.62, -0.12), L=("b", -0.62, 1.62, -0.12))
    DUCK = dict(lean=(-16, 0, 0), drop=-0.3, wide=0.1)
    TUBE = ("t", 0, 0, -1.5)

    # ---- right and left: the bed's push, the tube, the bomb
    PILE = 10.0  # the bomb they take lies here, behind

    def bearer(s):
        rest = (s * 5.4, 2.2, s * -35)  # half turned from it
        out_, in_, high, far = g["push"]
        push = dict(R=("g", out_ if s > 0 else -in_, high, far), L=("g", in_ if s > 0 else -out_, high, far), lean=(-30, 0, 0), drop=-0.35)
        inner, outer = 1.75, 2.25
        tube = dict(R=("t", s * WIDE, 0.1, -1.95 if s > 0 else -1.35), L=("t", s * WIDE, 0.1, -1.35 if s > 0 else -1.95), look=TUBE)

        def bar(z, h, lean=0, drop=0.0, back=0.8, **k):
            """Beside the bar's end, both hands on it: the bomb's middle at h, at z."""
            y = h + BAR
            hands = dict(R=("f", outer, y, z), L=("f", inner, y, z)) if s > 0 else dict(R=("f", -inner, y, z), L=("f", -outer, y, z))
            what = ("bar", ("f", 0, y, z), (0, 0, -1)) if s > 0 else ("shell", ("f", 0, h, z), (0, 0, -1))
            return dict(at=(s * 2.45, z + back, 0), prop=what, lean=(lean, 0, 0), drop=drop, **{**hands, **k})

        out = [
            (0, dict(at=rest, **EARS, **DUCK)),
            (0.8, dict(at=rest, **EARS, **DUCK)),
            (1.6, dict(at=(s * 0.95, 3.3 + BACK, 0), **push)),
            (1.75, dict(at=(s * 0.95, 3.3 + BACK, 0), **push)),
            (2.65, dict(at=(s * 0.95, 3.3, 0), **push)),
            (3.25, dict(at=(s * 2.5, -0.75, s * 90), **tube)),
            (4.4, dict(at=(s * 2.6, 0.1, s * 90), **tube)),  # upright
            (4.7, dict(at=(s * 2.85, 0.6, s * 130))),
            (5.6, dict(at=(s * 2.6, 6.2, 180))),
            (6.5, dict(at=(s * 2.55, PILE + 0.95, 180 - s * 60))),
            (6.9, dict(at=(s * 2.55, PILE + 0.95, 0))),
            (7.2, bar(PILE, BOMB, -34, -0.75)),
            (7.4, bar(PILE, BOMB, -34, -0.75)),
            (7.9, bar(PILE, 2.0)),
            (9.4, bar(3.6, 2.1)),
            (10.0, bar(2.7, RIM + 0.6, 2, back=0.35)),  # up over the bed
            (10.7, bar(0.0, RIM + 0.6, 2, back=0.35)),
            (11.4, bar(0.0, 3.3, -6)),  # and down the mouth
        ]
        if s > 0:  # he takes the bar back, primes the vent and stands clear
            way = ("bar", ("b", 0.2, -0.35, -0.75), (-0.25, 0, -1))
            hold = dict(prop=way, R=("b", 1.0, -0.33, -0.55), L=("b", -0.75, -0.33, -1.0))
            stoop = g.get("stoop", (0, 0))
            vent = dict(at=(2.35, 1.75, 62), L=("b", -1.0, -0.4, -0.6), look=("f", 0, 2.6, 0.5), lean=(stoop[0], 0, 0), drop=stoop[1])
            out += [
                (11.8, dict(at=(2.9, 1.3, 10), **hold)),
                (13.3, dict(at=(3.0, PILE - 0.6, 180), **hold)),
                (13.7, dict(at=(3.0, PILE - 0.4, 180), prop=("bar", ("b", 0, -2.5, -1.3), (-0.1, 0, -1)), R=("b", 0.7, -2.3, -1.3), L=("b", -0.7, -2.3, -1.3), lean=(-40, 0, 0), drop=-0.9)),
                (14.2, dict(at=(3.0, PILE - 0.6, 100))),
                (17.0, dict(vent, R=("b", 0.6, -0.75, -0.75))),  # a tube from his pouch
                (17.4, dict(vent, R=("g", 0.1, g["vent"][1] + 0.03, 0.5))),
                (17.9, dict(vent, R=("g", 0.1, g["vent"][1], 0.5))),
                (18.4, dict(at=(3.2, 2.2, 0))),
                (19.2, dict(at=rest)),
            ]
        else:  # he beds the bomb with earth, and has the tube down
            bed = dict(at=(-2.55, 0.15, -90), look=("f", 0, RIM, 0), lean=(-8, 0, 0))
            out += [
                (11.8, dict(R=("f", -0.35, RIM + 0.15, -0.2), L=("f", -0.85, RIM + 0.3, 0.45), **bed)),
                (12.1, dict(R=("f", 0.05, RIM + 0.05, 0.1), L=("f", -0.75, RIM + 0.3, 0.45), **bed)),
                (12.4, dict(R=("f", -0.35, RIM + 0.05, -0.3), L=("f", -0.75, RIM + 0.3, 0.45), **bed)),
                (12.85, dict(at=(-2.75, 0.1, -90), **tube)),
                (14.25, dict(at=(-2.75, -0.5, -90), **tube)),
                (14.9, dict(at=(-3.6, -0.6, -20))),
                (18.0, dict(at=(-3.6, -0.6, -20))),
                (18.9, dict(at=rest)),
            ]
        return [*out, (LOAD, dict(at=rest))]

    # ---- the sponge, right ahead
    S_AT = (5.2, -0.8, -40)
    S_HELD = ("staff", ("b", 1.5, 1.6, -0.75), (0.02, 1, 0.05))
    S_REST = dict(prop=S_HELD, R=("p", 2.45), L=REST_L)
    IN = dict(at=(2.05, -0.1, 90), lean=(-16, 0, 0), look=("f", 0, RIM, 0))

    def down(h, end=1, a=3.2, b=2.5):
        """The staff upright over the mouth, its lower end h up; his hands a and b above that."""
        if end == 1:
            return dict(prop=("staff", ("f", 0, h, 0), (0, -1, 0)), R=("p", STAFF - a), L=("p", STAFF - b))
        return dict(prop=("staff", ("f", 0, h + STAFF, 0), (0, 1, 0)), R=("p", a), L=("p", b))

    SPONGE = [
        (0, dict(at=S_AT, prop=S_HELD, R=("p", 2.45), L=EARS["L"], **DUCK)),
        (0.8, dict(at=S_AT, prop=S_HELD, R=("p", 2.45), L=EARS["L"], **DUCK)),
        (1.3, dict(at=S_AT, **S_REST)),
        (3.8, dict(at=S_AT, **S_REST)),
        (4.6, dict(at=(3.6, -1.3, 60), prop=("staff", ("b", -0.3, 1.4, -1.5), (-0.6, 0.6, -0.2)), R=("p", 2.4), L=("p", 3.1))),
        (5.15, dict(**IN, **down(4.35, a=0.95, b=0.4))),
        (5.4, dict(**IN, **down(3.72, a=1.3, b=0.75))),
        (5.62, dict(**IN, **down(4.2, a=1.05, b=0.5))),
        (5.9, dict(**IN, **down(3.72, a=1.3, b=0.75))),
        (6.15, dict(**IN, **down(4.4, a=0.95, b=0.4))),
        (6.55, dict(at=(3.2, -1.2, 75), prop=("staff", ("b", 0.4, 1.3, -2.4), (0.1, 0.05, -1)), R=("p", 2.45), L=("p", 3.2))),
        (7.0, dict(at=(3.5, -1.5, 70), prop=("staff", ("b", 0.9, 1.8, -1.0), (0.0, 1, 0.0)), R=("p", 2.45), L=("p", 3.2))),
        (7.5, dict(at=(3.5, -1.5, 70), prop=("staff", ("b", 0.9, 1.8, -1.0), (0.0, 1, 0.0)), R=("p", 2.45), L=("p", 3.2))),
        (8.1, dict(**IN, **down(4.4, -1, a=0.95, b=0.4))),  # the rammer
        (8.4, dict(**IN, **down(3.72, -1, a=1.3, b=0.75))),
        (8.6, dict(**IN, **down(4.1, -1, a=1.1, b=0.55))),
        (8.8, dict(**IN, **down(3.72, -1, a=1.3, b=0.75))),
        (9.1, dict(IN, at=(2.3, -0.6, 80), **down(4.4, -1, a=0.95, b=0.4))),
        (9.6, dict(at=(4.4, -2.0, 60), **S_REST)),
        (10.4, dict(at=S_AT, **S_REST)),
        (LOAD, dict(at=S_AT, **S_REST)),
    ]

    # ---- the handspike, left ahead: he pries the tube up and eases it down, then shifts the bed for the aim
    H_AT = (-5.2, -0.8, 40)
    H_UP = ("handspike", ("b", -1.45, -0.6, -0.8), (-0.02, 1, -0.05))
    H_REST = dict(prop=H_UP, L=("p", 0.4), R=REST_R)

    def pry(t):
        """Under the tube's mouth from ahead: hands low."""
        lift = (track("load", t)[3] - 45) / 43
        return dict(at=(-4.55, -3.75, -118), prop=("handspike", ("t", -0.35, -0.98, -1.75), (3.0, 0.15 + 0.75 * lift, 1.25 + 0.4 * lift), 4.6), R=("p", 0.85), L=("p", 0.0),
                    lean=(-12 + 8 * lift, 0, 0), drop=-0.25 + 0.2 * lift, look=("t", 0, 0, -2))

    SHIFT = dict(at=(-6.35, 3.65, -68), R=("p", 1.0), L=("p", 0.1), look=("g", -1.5, 1.0, 1.8))
    BOLT = ("handspike", ("g", *g["bolt"]), (0.88, -0.36, -0.34), 5.0)
    HANDSPIKE = [
        (0, dict(at=H_AT, prop=H_UP, L=("p", 0.4), R=EARS["R"], **DUCK)),
        (0.8, dict(at=H_AT, prop=H_UP, L=("p", 0.4), R=EARS["R"], **DUCK)),
        (1.3, dict(at=H_AT, **H_REST)),
        (2.2, dict(at=H_AT, **H_REST)),
        (3.0, pry(3.0)),
        (3.3, pry(3.3)),
        (4.4, pry(4.4)),
        (4.7, pry(4.7)),
        (5.6, dict(at=H_AT, **H_REST)),
        (11.7, dict(at=H_AT, **H_REST)),
        (12.5, pry(12.5)),
        (12.9, pry(12.9)),
        (14.2, pry(14.2)),
        (15.6, dict(SHIFT, prop=BOLT, lean=(-16, 0, 0), drop=-0.2)),
        (15.8, dict(SHIFT, prop=BOLT, lean=(-16, 0, 0), drop=-0.2)),
        (16.3, dict(SHIFT, prop=BOLT, lean=(-24, 0, 0), drop=-0.35)),
        (16.4, dict(SHIFT, prop=BOLT, lean=(-24, 0, 0), drop=-0.35)),
        (16.9, dict(SHIFT, prop=BOLT, lean=(-12, 0, 0), drop=-0.15)),
        (17.2, dict(SHIFT, prop=BOLT, lean=(-16, 0, 0), drop=-0.2)),
        (18.1, dict(at=(-7.6, 0.9, -20), **H_REST)),
        (18.9, dict(at=H_AT, **H_REST)),
        (LOAD, dict(at=H_AT, **H_REST)),
    ]

    # ---- the chief: powder, aim, the word
    C_AT = (1.9, 7.0, 8)
    KEG = (-3.9, 8.4)  # the powder stands here
    FULL = dict(prop=("powder", ("b", 0.0, -0.1, -1.15), (0, 1, 0)), R=("b", 0.32, -0.1, -1.1), L=("b", -0.32, -0.1, -1.1))
    POUR = dict(at=(-2.7, 0.05, -90), look=("f", 0, RIM, 0))
    SIGHT = dict(at=(0.0, 5.6, 0), prop=("plumb", ("b", 0.12, 1.75, -1.75), (0, -1, 0)), R=("p", 0), look=("f", 0, 3.6, -1))
    CHIEF = [
        (0, dict(at=C_AT, look=AHEAD, **EARS, **DUCK)),
        (0.8, dict(at=C_AT, look=AHEAD, **EARS, **DUCK)),
        (1.3, dict(at=C_AT, look=("f", 0, 2, 0))),
        (1.7, dict(at=C_AT, look=("f", 0, 2, 0))),
        (3.2, dict(at=(KEG[0], KEG[1] + 1.1, 0), look=("f", KEG[0], 0, KEG[1]))),
        (3.6, dict(at=(KEG[0], KEG[1] + 1.1, 0), prop=("powder", ("f", KEG[0], 0.5, KEG[1] - 0.1), (0, 1, 0)), R=("f", KEG[0] + 0.32, 0.75, KEG[1]), L=("f", KEG[0] - 0.32, 0.75, KEG[1]), lean=(-42, 0, 0), drop=-1.0)),
        (4.1, dict(at=(KEG[0], KEG[1] + 1.1, 0), **FULL)),
        (5.2, dict(at=(-4.7, 4.2, -5), **FULL)),
        (6.1, dict(at=(-3.7, 0.9, -50), **FULL)),
        (6.65, dict(prop=("powder", ("f", -0.95, 4.75, 0.05), (0.25, 1, 0)), R=("f", -0.95, 4.7, 0.37), L=("f", -1.2, 4.6, -0.2), **POUR)),
        (6.95, dict(prop=("powder", ("f", -0.6, 4.9, 0.05), (0.8, -0.6, 0)), R=("f", -0.7, 4.95, 0.35), L=("f", -0.85, 5.1, -0.2), **POUR)),
        (7.6, dict(prop=("powder", ("f", -0.6, 4.95, 0.05), (0.7, -0.8, 0)), R=("f", -0.7, 5.0, 0.35), L=("f", -0.85, 5.15, -0.2), **POUR)),
        (8.1, dict(at=(-3.9, 1.0, 120), prop=("powder", ("b", 0.0, -0.4, -1.1), (0, 1, 0)), R=("b", 0.32, -0.4, -1.05), L=("b", -0.32, -0.4, -1.05))),
        (9.1, dict(at=(-7.4, 2.4, -60), prop=("powder", ("b", 0.9, -1.1, -0.4), (0, 1, 0)), R=("b", 1.0, -0.95, -0.4))),
        (12.2, dict(at=(-7.4, 2.4, -60), prop=("powder", ("b", 0.9, -1.1, -0.4), (0, 1, 0)), R=("b", 1.0, -0.95, -0.4), look=("f", 0, 4, 0))),
        (13.2, dict(at=(-4.4, 5.4, -135), prop=("powder", ("b", 0.9, -1.1, -0.4), (0, 1, 0)), R=("b", 1.0, -0.95, -0.4))),
        (14.3, dict(at=(-1.4, 7.0, -60), prop=("powder", ("b", 0.9, -1.1, -0.4), (0, 1, 0)), R=("b", 1.0, -0.95, -0.4))),
        (14.6, dict(at=(-1.0, 6.7, -40))),
        (15.2, dict(L=("b", -1.2, 0.2, -0.9), **SIGHT)),
        (15.8, dict(L=("b", -1.9, 1.0, -0.6), **SIGHT)),  # a little left
        (16.3, dict(L=("b", -1.6, 1.0, -0.9), **SIGHT)),
        (16.5, dict(L=("b", -0.4, 1.0, -1.7), **SIGHT)),  # right
        (16.9, dict(L=("b", -0.7, 0.9, -1.5), **SIGHT)),
        (17.5, dict(L=("b", -1.2, -0.3, -0.7), **SIGHT)),
        (18.4, dict(at=C_AT, look=("f", 0, 3, 0))),
        (19.2, dict(at=C_AT, R=("b", 1.2, 1.4, -0.3), look=AHEAD)),
        (LOAD, dict(at=C_AT, R=("b", 1.1, 2.35, 0.0), look=AHEAD)),  # arm up: ready
    ]

    # ---- the match
    M_AT, M_BY = (-6.8, 6.8, -35), (-3.0, 3.0, -52)
    M_UP = ("portfire", ("b", 1.05, -0.05, -1.0), (0.05, 0.95, -0.3))
    VENT = np.array(g["vent"])
    GRIP = np.array(g["grip"])

    def lit(short):
        d = (VENT - GRIP) / np.linalg.norm(VENT - GRIP)
        return ("portfire", ("f", *(VENT - d * (3.1 + short) + (0, short * 0.5, 0))), tuple(d))

    HOLD = dict(R=("p", 0), L=REST_L)
    MATCH = [
        (0, dict(at=M_BY, prop=lit(0.0), R=("p", 0), L=EARS["L"], look=AHEAD)),
        (0.3, dict(at=(-3.4, 3.7, -40), prop=M_UP, R=("p", 0), L=EARS["L"], **DUCK)),
        (1.0, dict(at=(-4.4, 5.6, -35), prop=M_UP, R=("p", 0), L=EARS["L"], **DUCK)),
        (2.0, dict(at=M_AT, prop=M_UP, **HOLD)),
        (17.7, dict(at=M_AT, prop=M_UP, **HOLD)),
        (19.0, dict(at=M_BY, prop=lit(0.5), look=("f", *VENT), **HOLD)),
        (LOAD, dict(at=M_BY, prop=lit(0.35), look=("f", *VENT), **HOLD)),
    ]

    load = {"chief": CHIEF, "sponge": SPONGE, "spike": HANDSPIKE, "right": bearer(1), "left": bearer(-1), "match": MATCH}

    def fire(keys, wait=0.0):
        """From ready to how "load" begins: hands to the ears just before the shot."""
        return [(0, keys[-1][1]), *([(wait, keys[-1][1])] if wait else []), (SHOT - 0.05, keys[0][1]), (TOUCH, keys[0][1])]

    D.clips = {"load": (LOAD, load), "fire": (TOUCH, {**{m: fire(k) for m, k in load.items()}, "match": [(0, MATCH[-1][1]), (SHOT - 0.08, MATCH[0][1]), (SHOT, MATCH[0][1]), (TOUCH, MATCH[1][1])]})}
    D.shown = {("load", "right"): (7.2, 13.7), ("load", "left"): (7.2, 11.25), ("load", "chief"): (3.5, 17.6)}
    return D


DRILLS = {name: drill(g) for name, g in MORTARS.items()}
