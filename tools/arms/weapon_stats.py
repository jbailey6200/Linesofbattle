"""
Weapon stats from the real pieces (Jeremy, Dec 24: "Maybe things have a scale on 1-100 for different weapon stats and
they have differences based on reality", then "Something can be the best. I want it based only in reality").

Every 1-100 score is worked out from one real quantity by one fixed rule (RULES below), so no number is set by hand
for balance. Each real quantity carries a note: a source, or "est" when no period figure for that piece was found and
the value is a reasoned estimate. docs/weapon-stats.md explains the scales and how each would act in a battle.

    python3 tools/arms/weapon_stats.py          # writes tools/arms/weapon_stats.json and prints the tables

Nothing in the game reads this yet: weapons are looks only (Jeremy, Dec 24 1:01 PM).
"""

import json
import math
import os

LEAD = 11.34  # g/cm3


def ball_g(inches):
    """Mass of a round lead ball of this diameter."""
    d = inches * 2.54
    return LEAD * math.pi / 6 * d ** 3


# ---------------------------------------------------------------------------------------------------------------------
# Long guns. Fields (value, note): note "est" = estimate.
#   rng: yards at which a trained man was expected to hit a man (his "effective" range)
#   acc: hit chance in % on a standing man at 50 yards, a trained man shooting on a range (no battle) - all est
#        from the type: smoothbore, carbine, rifle, sights (the period tests used other targets, see the doc)
#   rpm: aimed rounds a minute by a trained man
#   ball: ball diameter in inches; balls: how many (blunderbuss)
#   v: muzzle velocity m/s - all est from barrel length (tests of the time: 300-450 m/s for full muskets)
#   mis: misfires in 100 shots
#   lb: weight in pounds
#   length: overall inches (docs/arms-models.md, the traced piece)
#   bayonet: inches the standard bayonet adds; 0 = takes none
# ---------------------------------------------------------------------------------------------------------------------
GUNS = [
    dict(id="wpn_musket_line", name="Line musket", piece="British India Pattern 'Brown Bess'",
         rng=(100, "NPS: 50-100 yd by experienced soldiers"), acc=(60, "est; Prussian test at 160 yd: 116 of 200"), rpm=(2.5, "2-3 a minute: NPS; Prussian trials of 1810 gave 2 to 2 1/2"),
         ball=(0.69, ".75 bore, 14.5 balls to the pound"), v=(430, "est: tests run from 377 (Prussian) to 476 m/s (Mordecai 1840, English musket)"), mis=(15, "Muir: 15-20% (est for this piece)"),
         lb=(9.1, "Wikipedia: 9.11 lb"), length=55.25, bayonet=(17, "socket bayonet, 17 in blade")),
    dict(id="wpn_line_potsdam", name="Fusilier musket", piece="Prussian Potsdam musket, model 1809",
         rng=(100, "Wikipedia: reasonably accurate to about 100 yd"), acc=(60, "est, as the Bess: Prussian test at 160 yd gave 113 of 200, the Bess 116"),
         rpm=(2.5, "Prussian trials of 1810: 2 to 2 1/2"), ball=(0.659, "all4shooters: 16.74 mm, 27.5 g, in a .731 bore"), v=(377, "all4shooters: nominal; 331 measured in a replica"),
         mis=(15, "est: its pan shield helped in the wet, no figure found"), lb=(8.7, "all4shooters: 3.94 kg"), length=57,
         bayonet=(17, "est: socket bayonet like the others")),
    dict(id="wpn_line_springfield", name="Armoury musket", piece="U.S. Model 1795 Springfield",
         rng=(100, "Wikipedia: 50-100 yd"), acc=(60, "est (Wikipedia credits it slightly more than the Brown Bess)"),
         rpm=(2.5, "Wikipedia: 2-3"), ball=(0.65, ".69 bore, Charleville ball"), v=(430, "est"), mis=(15, "est"),
         lb=(10, "Wikipedia: 10 lb"), length=58, bayonet=(15, "est: socket bayonet")),
    dict(id="wpn_musket_long", name="Long musket", piece="French model 1777 corrected An IX 'Charleville'",
         rng=(100, "Wikipedia: effective 100 yd"), acc=(60, "est; Prussian test: most hits at 100 paces, 99 of 200 at 160 yd (the Bess 116)"),
         rpm=(2.5, "Wikipedia: 2-3"), ball=(0.65, "Wikipedia: ball about .65 in a .69 bore"), v=(420, "Wikipedia, Musket Model 1777"),
         mis=(15, "est"), lb=(10.1, "fr.wikipedia: 4.6 kg"), length=59.6, bayonet=(16, "fr.wikipedia: 0.406 m, blade 0.38 m")),
    dict(id="wpn_musket_light", name="Light musket", piece="French An IX dragoon musket",
         rng=(100, "est: a musket barrel a few inches short"), acc=(58, "est"), rpm=(2.5, "est"),
         ball=(0.65, "Charleville ball"), v=(410, "est"), mis=(15, "est"), lb=(9.4, "Musee Wellington: 4.27 kg"), length=55.8,
         bayonet=(16, "Musee Wellington: the infantry bayonet")),
    dict(id="wpn_musket_short", name="Short musket", piece="British 1796 heavy dragoon carbine",
         rng=(75, "est: 26 in barrel"), acc=(50, "est"), rpm=(2.5, "est"), ball=(0.69, "est: full .75 bore"),
         v=(390, "est"), mis=(15, "est"), lb=(7.5, "est"), length=41, bayonet=(15, "Guns and Ammo: 15 in blade")),
    dict(id="wpn_short_pioneer", name="Pioneer musket", piece="Austrian pioneer musket",
         rng=(75, "est: 29 in barrel"), acc=(52, "est"), rpm=(2.5, "est"), ball=(0.65, "est: Austrian .69 bore"),
         v=(390, "est"), mis=(15, "est"), lb=(8, "est"), length=44.3,
         bayonet=(24, "est: its own sword bayonet, 28 in overall")),
    dict(id="wpn_short_paget", name="Horse carbine", piece="British Paget light cavalry carbine",
         rng=(50, "est: 16 in barrel ('reduced range', militaryheritage.com)"), acc=(40, "est"),
         rpm=(2.5, "est: swivel ramrod, quick to load (militaryheritage.com)"), ball=(0.62, "militaryheritage.com: .62 ball"),
         v=(330, "est"), mis=(15, "est"), lb=(5.1, "an original: 5 lb 1 1/2 oz (British Militaria Forums)"), length=31,
         bayonet=(0, "takes none")),
    dict(id="wpn_short_blunderbuss", name="Blunderbuss", piece="Italian blunderbuss, Cominazo barrel",
         rng=(25, "est: Wikipedia, effective only at short range"), acc=(35, "est: chance one of its balls hits"),
         rpm=(2, "est: loose shot, no cartridge"), ball=(0.30, "Wikipedia: a dozen or so balls of 6.4-8.9 mm"), balls=12,
         v=(300, "est"), mis=(15, "est"), lb=(7, "est"), length=37.25, bayonet=(0, "takes none")),
    dict(id="wpn_light_fowler", name="Fowling piece", piece="Flintlock fowler, about 1815",
         rng=(80, "est: smoothbore"), acc=(62, "est: long sighting plane"), rpm=(2, "est: loose powder and ball"),
         ball=(0.60, "est: about 20 bore"), v=(420, "est"), mis=(15, "est"), lb=(6.5, "est"), length=53,
         bayonet=(0, "est: a sporting gun, no bayonet lug")),
    dict(id="wpn_long_jezail", name="Desert long gun", piece="North African long gun, miquelet lock",
         rng=(100, "est: smoothbore, very long barrel"), acc=(62, "est"), rpm=(1.5, "est: loose powder and ball"),
         ball=(0.53, "est"), v=(440, "est"), mis=(15, "est: miquelet lock, no figure found"), lb=(9, "est"),
         length=77.5, bayonet=(0, "takes none")),
    dict(id="wpn_rifle", name="Rifle", piece="British Baker rifle, pattern 1800",
         rng=(200, "Wikipedia: expected to hit reliably up to 200 yd"), acc=(95, "est: rifled, patched ball"),
         rpm=(1.5, "est between two sources: Wikipedia 2 aimed shots, American Rifleman about 1 with a patched ball"), ball=(0.615, ".625 bore, 20 to the pound"), v=(380, "est"),
         mis=(18, "est: rifles foul (Wikipedia, Long rifle)"), lb=(9, "Wikipedia: almost 9 lb"), length=45.75,
         bayonet=(23.5, "Wikipedia: 23 1/2 in sword bayonet")),
    dict(id="wpn_rifle_harpers", name="Frontier rifle", piece="U.S. Model 1803 Harpers Ferry rifle",
         rng=(200, "est: as other military rifles"), acc=(95, "est"), rpm=(1.5, "est"),
         ball=(0.525, "Wikipedia: .54 bore, .525 cartridge ball"), v=(380, "est"), mis=(18, "est"),
         lb=(9, "Wikipedia: 9 lb"), length=50, bayonet=(0, "est: issued without one")),
    dict(id="wpn_rifle_jaeger", name="Hunter's rifle", piece="Hessian Jaeger rifle",
         rng=(150, "est: short barrel, heavy ball"), acc=(93, "est"), rpm=(1, "est: tight patched ball"),
         ball=(0.62, "est: big bore, .60-.70 is usual"), v=(360, "est"), mis=(18, "est"), lb=(9, "est"),
         length=37.25, bayonet=(0, "est: carried a hanger, not a bayonet")),
    dict(id="wpn_rifle_long", name="Long rifle", piece="Kentucky rifle by John Spitzer, about 1810",
         rng=(200, "Wikipedia: a rifleman could hit a man at 200 yd or more"), acc=(98, "est: longest rifled barrel"),
         rpm=(1, "Wikipedia: much slower than the musket's 20 s"), ball=(0.44, "Wikipedia: .40-.48 most common"),
         v=(450, "est: long barrel, light ball"), mis=(18, "est"), lb=(8.5, "est"), length=63.9,
         bayonet=(0, "takes none")),
    dict(id="wpn_rifle_long_double", name="Double rifle", piece="American swivel-barrel double rifle",
         rng=(150, "est"), acc=(93, "est"), rpm=(1, "est: each barrel; two shots before it must load"),
         ball=(0.44, "est"), v=(400, "est"), mis=(18, "est"), lb=(10, "est: two barrels"), length=54.25,
         bayonet=(0, "takes none"), shots=2),
]

PISTOLS = [
    dict(id="pist_american", name="Service pistol", piece="U.S. Model 1816 pistol",
         rng=(20, "est: pistols were fired at a few yards"), acc=(12, "est"), rpm=(2, "est, on foot"),
         ball=(0.525, "American Rifleman: .54 bore"), v=(270, "est: 9 in barrel"), mis=(15, "est"),
         lb=(3.2, "American Rifleman: 3 lb 3 oz"), length=15.75, bayonet=(0, "")),
    dict(id="pist_sea", name="Sea pistol", piece="British sea service pistol",
         rng=(20, "est"), acc=(12, "est: 15.5 in overall is the short pattern, about 9 in of barrel"), rpm=(2, "est"), ball=(0.54, "American Rifleman: .56 bore"),
         v=(270, "est"), mis=(15, "est"), lb=(3, "est"), length=15.5, bayonet=(0, "has a belt hook, no holster needed")),
    dict(id="pist_french", name="Hussar pistol", piece="French cavalry pistol, year XIII",
         rng=(10, "Wikipedia: effective 5-10 m"), acc=(10, "est"), rpm=(2, "est"), ball=(0.64, "est: 17.1 mm bore"),
         v=(168, "Wikipedia"), mis=(15, "est"), lb=(2.8, "Wikipedia: 1.27 kg"), length=13.8, bayonet=(0, "")),
    dict(id="pist_spanish", name="Miquelet pistol", piece="Spanish miquelet pistol, about 1800",
         rng=(20, "est"), acc=(12, "est"), rpm=(2, "est"), ball=(0.60, "est"), v=(270, "est"),
         mis=(15, "est: miquelet lock, no figure found"), lb=(2.8, "est"), length=15.75, bayonet=(0, "")),
    dict(id="pist_duelling", name="Duelling pistol", piece="Saw-handled duelling pistol, Richard Hollis",
         rng=(25, "est: duels at 10-20 paces"), acc=(30, "est: sights, set trigger, best barrels"), rpm=(2, "est"),
         ball=(0.49, "est: about .50 bore"), v=(280, "est"), mis=(8, "est: the finest locks"), lb=(2.6, "est"),
         length=15.25, bayonet=(0, "")),
    dict(id="pist_brass", name="Brass pistol", piece="Brass-barrelled pistol with spring bayonet",
         rng=(12, "est: 11.75 in overall, short barrel"), acc=(8, "est"), rpm=(2, "est"), ball=(0.58, "est"),
         v=(240, "est"), mis=(15, "est"), lb=(2.2, "est"), length=11.75, bayonet=(5, "est: folding spring bayonet")),
]

# Blades. blade/length in inches (docs/arms-models.md), lb weight, kill: chance a landed blow puts a man out, all est
# from what each blade does best (period opinion: the point kills more often than the edge; cuts maim).
BLADES = [
    dict(id="side_bayonet", name="Bayonet", piece="Brown Bess socket bayonet", adds=17, use="thrust", lb=(0.9, "est"),
         kill=(70, "est: a point, thrust only"), fire=True),
    dict(id="side_sword_bayonet", name="Sword bayonet", piece="Baker sword bayonet", adds=23.5, use="cut and thrust",
         lb=(2.0, "est: heavy brass-hilted sword"), kill=(70, "est"), fire=True,
         note="est: the weight at the muzzle spoils the aim while fixed"),
    dict(id="side_pioneer_bayonet", name="Long bayonet", piece="Austrian pioneer sword bayonet", adds=24,
         use="cut and thrust", lb=(2.0, "est"), kill=(70, "est"), fire=True),
    dict(id="side_plug_bayonet", name="Plug bayonet", piece="Plug bayonet, ivory grip", adds=14, use="thrust",
         lb=(0.8, "est"), kill=(70, "est"), fire=False,
         note="it is pushed into the muzzle: the musket cannot fire while it is fixed"),
    dict(id="side_briquet", name="Foot sabre", piece="French infantry sabre (briquet), year IX/XI", length=28.8, use="chop",
         lb=(1.87, "sevenswords.uk: 0.8-0.9 kg"), kill=(50, "est: a short hatchet point, less cut against heavy cloth"),
         note="held instead of a bayonet"),
    dict(id="side_sabre", name="Curved sabre", piece="British 1796 light cavalry sabre", length=38.5, use="cut",
         lb=(2.13, "Wikipedia: nearly 2 lb 2 oz"), kill=(60, "est: the finest cutter; cuts maim more than they kill")),
    dict(id="side_sabre_french", name="Hussar sabre", piece="French light cavalry sabre, year XI", length=40,
         use="cut, some point", lb=(2.4, "est"), kill=(63, "est")),
    dict(id="side_heavy_sword", name="Heavy sword", piece="British 1796 heavy cavalry sword", length=40.5, use="cut",
         lb=(2.6, "est: heavier than the light sabre (Wikipedia)"), kill=(60, "est: hatchet point, a poor thruster")),
    dict(id="side_cuirassier", name="Cuirassier sword", piece="French cuirassier sword, year XIII", length=44.75,
         use="thrust", lb=(3.0, "Yallop, Royal Armouries: 1.34 kg, 38 1/4 in blade"), kill=(85, "est: the point kills more often")),
    dict(id="side_sabre_officer", name="Officer's sabre", piece="American infantry officer's sabre, 1805-15",
         length=36.6, use="cut", lb=(1.8, "est: officers' swords were lighter (Wikipedia, 1796)"), kill=(50, "est")),
    dict(id="lance_french", name="Lance", piece="French ball lance, model 1807", length=98.8, use="thrust, charging",
         lb=(6.6, "est: 3.3 kg for a 2.76 m one (forum, no source named)"), kill=(90, "est: the charge's point")),
    dict(id="lance_british", name="Long lance", piece="British lance, 1821", length=108.3, use="thrust, charging",
         lb=(7.2, "est: as the French, longer"), kill=(90, "est")),
]

# The scales: one fixed rule each, from the real quantity.
RULES = {
    "Range": "effective yards / 3 (300 yd = 100)",
    "Accuracy": "% hit chance on a man at 50 yd",
    "Reload": "aimed rounds a minute x 25 (4 a minute = 100)",
    "Power": "muzzle energy of the shot, Brown Bess = 100",
    "Reliability": "100 - misfires in 100 shots",
    "Handling": "5.1 lb / weight x 100 (the 5.1 lb Paget = 100); pistols 2.2 lb / weight",
    "Reach": "length with its bayonet, inches / 108 (the long lance = 100)",
    "Kill": "% chance a landed blow puts a man out",
    "Speed": "1.8 lb / weight x 100 (the officer's sabre = 100); a bayonet counts the musket under it",
}


# Artillery (Dec 25, Jeremy: "Append and add artillery"). Its own scales: guns reach far past the musket's.
#   rng: yards, effective with round shot (mortars: furthest range in Adye's tables, no "effective" for them)
#   can: yards, canister (mortars fire none)
#   rpm: rounds a minute; lb: weight of the shot or shell in English pounds; tube: barrel weight in pounds
M = 1.0936  # yards a metre
ARTILLERY = [
    dict(id="six", name="British light 6-pounder (RHA)", rng=(595 * M, "napoleonguide: 550-640 m"),
         can=(340 * M, "napoleonguide: 320-360"), rpm=(2, "historyofwar: 2 round shot or 3 canister a minute"),
         lb=(6, "6 lb shot"), tube=(672, "6 cwt (docs/guns-models.md)")),
    dict(id="french6", name="French Year XI 6-pounder", rng=(725 * M, "napoleonguide: 725 m"),
         can=(385 * M, "napoleonguide: 360-410"), rpm=(2, "historyofwar"), lb=(6.5, "6 French lb (est in English lb)"),
         tube=(860, "Wikipedia: 390 kg")),
    dict(id="austrian6", name="Austrian cavalry 6-pounder", rng=(420 * M, "napoleonguide: 370-470 m"),
         can=(370 * M, "napoleonguide: 370"), rpm=(2, "historyofwar"), lb=(6, "est"), tube=(900, "est")),
    dict(id="nine", name="British 9-pounder", rng=(775 * M, "napoleonguide: 725-825 m"),
         can=(410 * M, "napoleonguide: 410"), rpm=(2, "historyofwar"), lb=(9, "9 lb shot"),
         tube=(1512, "13.5 cwt (docs/guns-models.md)")),
    dict(id="twelve", name="French 12-pounder (Gribeauval)", rng=(825 * M, "napoleonguide: 825 m (Wikipedia 900)"),
         can=(550 * M, "napoleonguide: 550 m (Wikipedia 600)"), rpm=(1, "Wikipedia: one round a minute"),
         lb=(12.9, "Wikipedia: nearly 13 English lb"), tube=(2172, "Wikipedia: 985 kg")),
    dict(id="austrian12", name="Austrian 12-pounder", rng=(640 * M, "napoleonguide: 640 m"),
         can=(460 * M, "napoleonguide: 460"), rpm=(1, "est, as the French 12"), lb=(12.1, "worked out from its 11.4 cm shot"),
         tube=(1795, "814 kg (docs/guns-models.md)")),
    dict(id="russian12", name="Russian 12-pounder, smaller proportion", rng=(640 * M, "napoleonguide 640-825 m for the Russian 12s: low end for the short gun"),
         can=(460 * M, "napoleonguide 460-550: low end"), rpm=(1, "est"), lb=(13, "est: its bore (121 mm) is the French 12's, so about the same shot"),
         tube=(1056, "479 kg (docs/guns-models.md)")),
    dict(id="unicorn", name="Russian half-pood unicorn", rng=(640 * M, "napoleonguide: 640 m (max 1,600-2,250)"),
         can=(505 * M, "napoleonguide: 460-550"), rpm=(1.5, "est"), lb=(18, "half a pood = 8.2 kg shell"),
         tube=(1680, "762 kg")),
    dict(id="mortar", name="French 12-inch mortar (Gomer)", rng=(1390, "Adye: 1,390 yd at 3 1/2 lb, 45 degrees"),
         can=(0, "fires no canister"), rpm=(0.5, "est"), lb=(162, "Adye: 150 French lb"), tube=(2967, "Adye: 12-inch Gomer, 2,750 French lb")),
    dict(id="teninch", name="British 10-inch iron mortar", rng=(2536, "Adye 1798: 2,536 yd at 4 1/2 lb"),
         can=(0, "fires no canister"), rpm=(0.5, "est"), lb=(93, "Adye: 3 qr 9 lb"), tube=(1798, "Adye: 16 cwt 6 lb")),
    dict(id="royal", name="British 5 1/2 inch brass mortar (Royal)", rng=(1175, "Adye: 1,175 yd at 6 oz"),
         can=(0, "fires no canister"), rpm=(1, "est: one shell by hand"), lb=(15.25, "Adye: 15 1/4 lb"), tube=(132, "Adye: 1 cwt 20 lb")),
]

ART_RULES = {
    "Range": "effective yards with round shot / 25 (2,500 yd = 100; mortars: furthest range); a musket is 4",
    "Canister": "canister yards / 7 (700 yd = 100); mortars none",
    "Reload": "rounds a minute x 25, as for muskets",
    "Power": "weight of shot or shell / 162 lb (the 12-inch shell = 100)",
    "Mobility": "672 lb (the British light 6-pounder's barrel) / barrel weight",
}


def art_scores(a):
    return {
        "Range": clamp(a["rng"][0] / 25),
        "Canister": clamp(a["can"][0] / 7) if a["can"][0] else 0,
        "Reload": clamp(a["rpm"][0] * 25),
        "Power": clamp(a["lb"][0] / 162 * 100),
        "Mobility": clamp(672 / a["tube"][0] * 100),
    }


def clamp(x):
    return max(1, min(100, round(x)))


def energy(g):
    m = ball_g(g["ball"][0]) * g.get("balls", 1) / 1000
    return 0.5 * m * g["v"][0] ** 2


BESS = energy(GUNS[0])


def gun_scores(g, handling_base=5.1):
    return {
        "Range": clamp(g["rng"][0] / 3),
        "Accuracy": clamp(g["acc"][0]),
        "Reload": clamp(g["rpm"][0] * 25),
        "Power": clamp(energy(g) / BESS * 100),
        "Reliability": clamp(100 - g["mis"][0]),
        "Handling": clamp(handling_base / g["lb"][0] * 100),
        "Reach": clamp((g["length"] + g["bayonet"][0]) / 108.3 * 100),
    }


def blade_scores(b):
    length = b.get("length") or (55.25 + b["adds"])  # a bayonet on the line musket
    return {
        "Reach": clamp(length / 108.3 * 100),
        "Kill": clamp(b["kill"][0]),
        # A bayonet is swung with the musket under it: the line musket's 9.1 lb counts.
        "Speed": clamp(1.8 / (b["lb"][0] + (9.1 if "adds" in b else 0)) * 100),
    }


# In the game's own units, anchored on today's line musket (Balance.weapons.musket: 150 / 200 studs, 20 s), which is
# the Brown Bess: 1.5 studs a yard, max = 4/3 of effective, reload = 50 / rpm (2.5 a minute = 20 s), spread = 60 / Accuracy (rifle 0.6 today).
def game(g):
    eff = round(g["rng"][0] * 1.5)
    return {
        "effectiveRange": eff,
        "maxRange": round(eff * 4 / 3),
        "reload": round(50 / g["rpm"][0], 1),
        "spread": round(60 / g["acc"][0], 2),
        "misfire": round(g["mis"][0] / 100, 2),
        "shots": g.get("shots", 1),
    }


def main():
    out = {"rules": RULES, "guns": [], "pistols": [], "blades": []}
    for kind, rows in (("guns", GUNS), ("pistols", PISTOLS)):
        for g in rows:
            s = gun_scores(g, 2.2 if kind == "pistols" else 5.1)
            if kind == "pistols":
                s["Reach"] = None
            out[kind].append({
                "id": g["id"], "name": g["name"], "piece": g["piece"], "scores": s, "game": game(g),
                "real": {k: g[k] for k in ("rng", "acc", "rpm", "ball", "v", "mis", "lb", "bayonet")},
                "ball_g": round(ball_g(g["ball"][0]) * g.get("balls", 1), 1), "shots": g.get("shots", 1),
            })
    for b in BLADES:
        out["blades"].append({
            "id": b["id"], "name": b["name"], "piece": b["piece"], "use": b["use"], "scores": blade_scores(b),
            "fire": b.get("fire"), "note": b.get("note"), "real": {"lb": b["lb"], "kill": b["kill"]},
        })
    out["artillery_rules"] = ART_RULES
    out["artillery"] = [
        {"id": a["id"], "name": a["name"], "scores": art_scores(a), "real": {k: a[k] for k in ("rng", "can", "rpm", "lb", "tube")},
         "game": {"range": round(a["rng"][0] * 1.5), "canister": round(a["can"][0] * 1.5), "interval": round(60 / a["rpm"][0])}}
        for a in ARTILLERY
    ]
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, "weapon_stats.json"), "w") as f:
        json.dump(out, f, indent=1)
    for kind in ("guns", "pistols"):
        print(f"\n{kind}")
        print(f"{'name':18} {'Rng':>4} {'Acc':>4} {'Rld':>4} {'Pow':>4} {'Rel':>4} {'Hnd':>4} {'Rch':>4}  game")
        for r in out[kind]:
            s = r["scores"]
            print(f"{r['name']:18} {s['Range']:4} {s['Accuracy']:4} {s['Reload']:4} {s['Power']:4} {s['Reliability']:4} "
                  f"{s['Handling']:4} {str(s['Reach'] or '-'):>4}  {r['game']}  ball {r['ball_g']} g")
    print("\nartillery")
    for r in out["artillery"]:
        print(r["name"], r["scores"], r["game"])
    print("\nblades")
    for r in out["blades"]:
        s = r["scores"]
        print(f"{r['name']:18} reach {s['Reach']:3} kill {s['Kill']:3} speed {s['Speed']:3}  {r['use']}")


if __name__ == "__main__":
    main()
