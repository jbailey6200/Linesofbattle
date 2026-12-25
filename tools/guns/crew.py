"""
The gun crews' drills: what each man does from one shot to the next, and how a gun comes off its limber. Poses are
solved on the real soldier rig (tools/anim/rig.py). All in the gun's space, in studs: 0 on the ground under its axle where
it stands, x to its right, y up, z back (the muzzle looks along -z).

    python tools/guns/crew.py [drill]    each clip and how far any hand misses what it reaches for

This file solves; drill_guns.py has the keys of the wheeled guns, drill_mortar.py the big mortars', drill_royal.py the little one's.

A man is a list of keys. at: where he stands and his turn (degrees, 0 looks ahead, 90 to the gun's left). R, L: what
his hands are on: ("f", x, y, z) a place in the field, ("g", x, y, z) one on the gun (it recoils), ("t", x, y, z) one on
the mortar's tube (0 in its trunnions, level), ("c", x, y, z) one on the crate that is carried along, ("b", x, y, z) from his own middle, ("p", u) on what he holds, u studs along
it. prop: where that is: (kind, place, the way it points). His feet step by themselves.
"""

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "anim"))
from rig import T, X, Y, nrm, rot, smooth, solve  # noqa: E402

FPS = 12
HIP = 3.0  # a man's middle above the ground
TOUCH, SHOT = 0.75, 0.4  # how long the "fire" clip is, and when the gun goes off in it

# Hands default to resting at his sides.
REST_R, REST_L = ("b", 1.45, -0.95, -0.1), ("b", -1.45, -0.95, -0.1)
AHEAD = ("f", 0, 4, -20)


class Drill:
    """A piece's crew. clips: {clip: (seconds, {man: keys})}; track(clip, t): how far back the piece is, its turn, its
    trail's lift and its tube's height (degrees); shown: {(clip, man): (from, till)}, when a man's thing is in his hands
    (outside it he has none, or it has gone into the gun)."""

    def __init__(self, track, pivot=(0, 2.7, 0), trunnion=(0, 0, 0), staff=6.83):
        self.track, self.pivot, self.trunnion, self.STAFF = track, np.array(pivot, float), np.array(trunnion, float), staff
        self.clips, self.shown, self.carried, self.paces = {}, {}, {}, {}
        self.sink = 0.5  # how far his hips may drop to reach something: more bends his knees

    def on_gun(self, clip, t, p):
        back, turn, lift, _ = self.track(clip, t)
        q = rot(X, -lift) @ (np.array(p, float) - self.pivot) + self.pivot
        if clip in self.carried:
            up, turn, *_ = self.carried[clip](t)
            return rot(Y, turn) @ q + (0, up, 0)
        return rot(Y, turn) @ q + (0, 0, back)

    def on_crate(self, clip, t, p):
        return np.array(self.carried[clip](t)[2:], float) + p

    def on_tube(self, clip, t, p):
        return self.on_gun(clip, t, rot(X, self.track(clip, t)[3]) @ np.array(p, float) + self.trunnion)


def still(keys, seconds, **change):
    """His last key, held: for the short "fire" clip."""
    last = dict(keys[-1][1])
    return [(0, last), (seconds, {**last, **change})]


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


def spot(D, clip, t, h, B, prop=None):
    if h[0] == "f":
        return np.array(h[1:], float)
    if h[0] == "g":
        return D.on_gun(clip, t, h[1:])
    if h[0] == "t":
        return D.on_tube(clip, t, h[1:])
    if h[0] == "c":
        return D.on_crate(clip, t, h[1:])
    if h[0] == "b":
        return B.pt(h[1:])
    tip, d = prop
    return tip + d * h[1]


def prop_at(D, clip, t, key, B):
    """A held thing's 0 and direction. The staff is given by its sponge end and runs from its rammer's end; a fourth
    number says how far along the thing the place is."""
    kind, place, way, *along = key
    d = np.array(way, float)
    if place[0] == "b":
        d = B.R @ d
    elif place[0] == "g":
        d = rot(Y, D.track(clip, t)[1]) @ d
    d = nrm(d)
    p = spot(D, clip, t, place, B)
    return p - d * (D.STAFF if kind == "staff" else along[0] if along else 0), d


def blend_way(a, b, u):
    if a @ b < -0.9:  # turned end for end: over the top
        a, b = a + np.array((0, 0.25, 0)) * u, b + np.array((0, 0.25, 0)) * (1 - u)
    return nrm(a * (1 - u) + b * u)


FILL = dict(lean=(0, 0, 0), drop=0.0, wide=0.0, R=REST_R, L=REST_L, prop=None, look=None)


def sample(D, clip, keys, t):
    i = max(j for j in range(len(keys)) if keys[j][0] <= t + 1e-9)
    (ta, a), (tb, b) = keys[i], keys[min(i + 1, len(keys) - 1)]
    a, b = {**FILL, **a}, {**FILL, **b}
    u = 0.0 if tb == ta else min(1.0, (t - ta) / (tb - ta))
    e = float(smooth(u)) if tb - ta > 0.2 else u
    turn = (b["at"][2] - a["at"][2] + 180) % 360 - 180
    at = (a["at"][0] + (b["at"][0] - a["at"][0]) * e, a["at"][1] + (b["at"][1] - a["at"][1]) * e, a["at"][2] + turn * e)
    if abs(tb - ta - 3.7 / 8) < 1e-6:  # walking round with the gun: no stopping at each key
        turn_now, turn_a = D.track(clip, t)[1], D.track(clip, ta)[1]
        r = rot(Y, turn_now - turn_a) @ np.array((a["at"][0], 0, a["at"][1]), float)
        at = (r[0], r[2], a["at"][2] + turn_now - turn_a)
    B = body(at)
    s = dict(at=at, B=B, lean=np.array(a["lean"]) * (1 - e) + np.array(b["lean"]) * e, drop=a["drop"] * (1 - e) + b["drop"] * e, wide=a["wide"] * (1 - e) + b["wide"] * e)
    pa = prop_at(D, clip, t, a["prop"], B) if a["prop"] else None
    pb = prop_at(D, clip, t, b["prop"], B) if b["prop"] else None
    prop = None
    if pa and pb:
        d = blend_way(pa[1], pb[1], e)
        kind = a["prop"][0]
        half = D.STAFF / 2 if kind == "staff" else 0  # a staff turns about its middle
        prop = ((pa[0] + pa[1] * half) * (1 - e) + (pb[0] + pb[1] * half) * e - d * half, d)
        s["kind"] = kind
    elif pa or pb:
        prop, s["kind"] = pa or pb, (a["prop"] or b["prop"])[0]
    s["prop"] = prop
    for n in "RL":
        ha, hb = a[n], b[n]
        if ha[0] == "p" and hb[0] == "p" and prop:
            s[n] = spot(D, clip, t, ("p", ha[1] * (1 - e) + hb[1] * e), B, prop)
        else:
            qa, qb = spot(D, clip, t, ha, B, prop), spot(D, clip, t, hb, B, prop)
            s[n] = qa * (1 - e) + qb * e
    la = spot(D, clip, t, a["look"], B) if a["look"] else B.pt((0, 0.9, -6))
    lb = spot(D, clip, t, b["look"], B) if b["look"] else B.pt((0, 0.9, -6))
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


GROUNDED = 0.6  # of a marching step: how long a foot is down


def marching(s, t, seconds, studs):
    """His feet when he marches on the spot, the ground going by under him; the right one first."""
    out, reach = {}, studs * GROUNDED
    for k, start in ((1, 0.0), (-1, 0.5)):
        u = (t / seconds + start) % 1
        if u < GROUNDED:
            z, up, toe = reach * (u / GROUNDED - 0.5), 0, 0
        else:
            v = (u - GROUNDED) / (1 - GROUNDED)
            z, up, toe = reach * (0.5 - float(smooth(v))), 0.35 * np.sin(np.pi * v), -20 * np.sin(np.pi * v)
        home, yaw = foot_home(s, k)
        out[k] = (home + rot(Y, yaw) @ np.array((0, up, z)), yaw, toe)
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


def solved(D, clip, man, fps=FPS):
    """[(his place, his parts in his own space, what he holds in his own space or None, its kind, the misses)...]"""
    seconds, men = D.clips[clip]
    keys = men[man]
    n = round(seconds * fps)
    sub = 5
    fine = [sample(D, clip, keys, min(seconds, i / (fps * sub))) for i in range(n * sub + 1)]
    if clip in D.paces:
        steps = [marching(s, i / (fps * sub), seconds, D.paces[clip]) for i, s in enumerate(fine)]
    else:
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
        push[1] = np.clip(push[1], -D.sink, 0.1)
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
            at0 = tip + d * (D.STAFF * 38.5 / 75.9 if s["kind"] == "staff" else 0)
            z = -(inv.R @ d)
            side = np.cross((0, 1, 0), z) if abs(z[1]) < 0.95 else np.cross((0, 0, 1), z)
            side = nrm(side)
            held = T(np.stack([side, np.cross(z, side), z], 1), inv.pt(at0))
        miss = max(np.linalg.norm(np.array(p[h]) - W[n].p) for h, n in (("rh", "RightHand"), ("lh", "LeftHand")))
        out.append((s["at"], W, held, s.get("kind"), miss))
    return out


def drills():
    import drill_guns
    import drill_mortar
    import drill_royal

    return {**drill_guns.DRILLS, **drill_mortar.DRILLS, "royal": drill_royal.DRILL}


if __name__ == "__main__":
    sys.modules["crew"] = sys.modules["__main__"]
    for name, D in drills().items():
        if sys.argv[1:] and name not in sys.argv[1:]:
            continue
        for clip, (seconds, men) in D.clips.items():
            for man in men:
                f = solved(D, clip, man)
                bad = [(round(i / FPS, 1), round(x[4], 2)) for i, x in enumerate(f) if x[4] > 0.12]
                print(name, clip, man, len(f), "worst reach %.2f" % max(x[4] for x in f), bad[:12])
