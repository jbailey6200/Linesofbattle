# Weapon stats: what each weapon really did

Jeremy, Dec 24: "design the actual differences gameplay wise between all the weapons. Maybe things have a scale on
1-100 for different weapon stats and they have differences based on reality ... Range is one, surely. What else? What
weapon would do what?" Then: "Something can be the best. I want it based only in reality."

So no number here is set for balance. Each 1-100 score comes from one real quantity by one fixed rule, and
`tools/arms/weapon_stats.py` does the arithmetic (it also writes `tools/arms/weapon_stats.json`). Where no period figure
for that exact piece was found, the real quantity is an estimate, and the script says "est" beside it. Nothing in the
game reads these yet: weapons are still looks only (Jeremy, Dec 24 1:01 PM).

## The stats

Firearms get seven, blades three. Range is the obvious one; the rest are what period soldiers and tests actually
argued about.

| Stat | What it is in reality | Rule for the 1-100 score |
| --- | --- | --- |
| Range | yards at which a trained man was expected to hit a man | yards / 3 (300 yd = 100) |
| Accuracy | hit chance on a standing man at 50 yards, on a range | the % itself (all estimates, see below) |
| Reload | aimed rounds a minute by a trained man | rounds x 25 (4 a minute = 100) |
| Power | muzzle energy of the shot (ball weight and speed) | Brown Bess = 100 |
| Reliability | shots that go off | 100 - misfires in 100 |
| Handling | weight carried and swung | 5.5 lb / weight (the Paget carbine = 100); pistols 2.2 lb / weight |
| Reach | length in hand with its bayonet fixed | inches / 108 (the 9 ft lance = 100) |
| Kill (blades) | chance a landed blow puts a man out | the % itself (estimates) |
| Speed (blades) | how quick it is to swing | 1.8 lb / weight (the officer's sabre = 100); a bayonet counts the musket under it |

Why these and not others: the period tests (Prussian trials of 1810 and Scharnhorst's book of 1813) compared
muskets by hits at range, and armies chose arms by range, rate of fire, ball weight, misfires and weight to carry.
For blades the long argument of the time was point against edge (the point killed more often, cuts maimed) and the
lance's reach against the sword's quickness.

## Long guns

| In game | Real piece | Range | Accuracy | Reload | Power | Reliability | Handling | Reach |
|---|---|---|---|---|---|---|---|---|
| Line musket | British India Pattern 'Brown Bess' | 33 | 60 | 75 | 100 | 85 | 57 | 67 |
| Fusilier musket | Prussian Potsdam musket, model 1809 | 33 | 66 | 75 | 92 | 88 | 55 | 68 |
| Armoury musket | U.S. Model 1795 Springfield | 33 | 60 | 75 | 84 | 85 | 55 | 67 |
| Long musket | French model 1777 corrected An IX 'Charleville' | 33 | 60 | 75 | 84 | 85 | 55 | 72 |
| Light musket | French An IX dragoon musket | 33 | 58 | 75 | 80 | 85 | 59 | 68 |
| Short musket | British 1796 heavy dragoon carbine | 25 | 50 | 75 | 82 | 85 | 73 | 54 |
| Pioneer musket | Austrian pioneer musket | 25 | 52 | 75 | 69 | 85 | 69 | 63 |
| Horse carbine | British Paget light cavalry carbine | 17 | 40 | 75 | 43 | 85 | 100 | 29 |
| Blunderbuss | Italian blunderbuss, Cominazo barrel | 8 | 35 | 50 | 48 | 85 | 79 | 34 |
| Fowling piece | Flintlock fowler, about 1815 | 27 | 62 | 50 | 63 | 85 | 85 | 49 |
| Desert long gun | North African long gun, miquelet lock | 33 | 62 | 38 | 47 | 85 | 61 | 72 |
| Rifle | British Baker rifle, pattern 1800 | 67 | 95 | 50 | 55 | 82 | 61 | 64 |
| Frontier rifle | U.S. Model 1803 Harpers Ferry rifle | 67 | 95 | 38 | 34 | 82 | 61 | 46 |
| Hunter's rifle | Hessian Jaeger rifle | 50 | 93 | 25 | 51 | 82 | 61 | 34 |
| Long rifle | Kentucky rifle by John Spitzer, about 1810 | 67 | 98 | 25 | 28 | 82 | 65 | 59 |
| Double rifle | American swivel-barrel double rifle | 50 | 93 | 25 | 22 | 82 | 55 | 50 |

What each one is for, and what made it so:

- **Line musket (Brown Bess).** The heaviest ball of any long gun here (.75 bore, about 32 g), so the most Power.
  Otherwise the plain standard: 100 yards, 3 rounds a minute, socket bayonet.
- **Fusilier musket (Potsdam 1809). The best line musket.** It is the only one with a rear sight (a V-notch) and it
  added a pan shield against wet weather (Wikipedia, Potsdam musket), so it aims better and misfires less. Its ball is
  a little lighter than the Bess's.
- **Armoury musket (Springfield 1795)** and **Long musket (Charleville An IX).** The French pattern and its American
  copy: the same .65 ball, lighter than the Bess's. The Charleville is the longest musket here, so the most Reach
  with a bayonet. In the 1810 Prussian test the French musket made the most hits of four at 100 paces (the British one
  did best further out), but that test measures the regulation sights as much as the gun, so Accuracy is left equal.
- **Light musket (An IX dragoon).** A musket a few inches shorter and lighter: the same job, a touch easier to carry.
- **Short musket (1796 heavy dragoon carbine)** and **Pioneer musket.** Short barrels: less range and aim, easier to
  carry. The pioneer musket's own sword bayonet gives it more reach than its length suggests.
- **Horse carbine (Paget).** The lightest gun by far (under 5 1/2 lb) and quick to load from the saddle with its
  swivel ramrod, but a 16 inch barrel: short range, poor aim, no bayonet.
- **Blunderbuss.** A dozen small balls at once: deadly at a few yards, nothing beyond. Its trumpet mouth was to make
  loading easy; it did not spread the shot (Wikipedia, Blunderbuss). No bayonet.
- **Fowling piece.** A light sporting gun: aims as well as a musket, loads slower (no cartridges) and takes no bayonet.
- **Desert long gun.** Very long and slim: a long reach as a club, a musket's range, but a small ball and slow loading.
- **Rifle (Baker). The best all-round rifle.** Twice the musket's range and far better aim, two shots a minute (the
  fastest rifle here), the heaviest ball of the military rifles, and a 23 1/2 inch sword bayonet so it can still fight.
- **Frontier rifle (Harpers Ferry 1803).** Same range and aim as the Baker, a much smaller ball, slower, no bayonet.
- **Hunter's rifle (Jaeger).** Short and heavy-balled: hits hard for a rifle, but the slowest to load and a shorter
  range. No bayonet (Jaegers carried a hanger).
- **Long rifle (Kentucky). The most accurate gun in the game.** The longest rifled barrel; a rifleman could hit a man at
  200 yards or more. But a tiny ball (about .44), a minute a shot, and no bayonet.
- **Double rifle.** Two shots ready, then it must load both: one extra shot at the start of a fight, the same rate after.

## Pistols (horse)

| In game | Real piece | Range | Accuracy | Reload | Power | Reliability | Handling |
|---|---|---|---|---|---|---|---|
| Service pistol | U.S. Model 1816 pistol | 7 | 12 | 50 | 17 | 85 | 69 |
| Sea pistol | British sea service pistol | 7 | 15 | 50 | 22 | 85 | 69 |
| Hussar pistol | French cavalry pistol, year XIII | 5 | 10 | 50 | 27 | 85 | 79 |
| Miquelet pistol | Spanish miquelet pistol, about 1800 | 7 | 12 | 50 | 26 | 85 | 79 |
| Duelling pistol | Saw-handled duelling pistol, Richard Hollis | 8 | 30 | 50 | 15 | 92 | 85 |
| Brass pistol | Brass-barrelled pistol with spring bayonet | 4 | 8 | 50 | 19 | 85 | 100 |

All pistols were weapons of a few yards. The **Duelling pistol is the best shot** (sights, set trigger, the finest
lock: the most accurate and the most reliable) but has the smallest ball. The **Hussar pistol hits hardest** (17 mm
bore) and has the shortest barrel. The **Sea pistol** has the longest barrel, so it aims a little better than the
service pistols. The **Brass pistol** is the lightest and its folding spring bayonet is a last-ditch blade.

## Blades and lances

| In game | Real piece | Reach | Kill | Speed | Use |
|---|---|---|---|---|---|
| Bayonet | Brown Bess socket bayonet | 67 | 70 | 17 | thrust |
| Sword bayonet | Baker sword bayonet | 73 | 70 | 15 | cut and thrust |
| Long bayonet | Austrian pioneer sword bayonet | 73 | 70 | 15 | cut and thrust |
| Plug bayonet | Plug bayonet, ivory grip | 64 | 70 | 17 | thrust |
| Curved sabre | British 1796 light cavalry sabre | 36 | 60 | 85 | cut |
| Hussar sabre | French light cavalry sabre, year XI | 37 | 63 | 75 | cut, some point |
| Heavy sword | British 1796 heavy cavalry sword | 37 | 60 | 69 | cut |
| Cuirassier sword | French cuirassier sword, year XIII | 42 | 85 | 60 | thrust |
| Officer's sabre | American infantry officer's sabre, 1805-15 | 34 | 50 | 100 | cut |
| Lance | French ball lance, model 1807 | 91 | 90 | 30 | thrust, charging |
| Long lance | British lance, 1821 | 100 | 90 | 28 | thrust, charging |

- Bayonet Reach is the line musket's 55 inches plus the blade. A man on foot with a fixed bayonet out-reaches every
  sword here, which is why formed infantry held off horse.
- **Plug bayonet:** it is pushed into the muzzle, so the musket cannot fire while it is fixed. That is its real
  difference, and it should be its rule.
- **Sword bayonets** reach furthest of the bayonets and can cut, but the weight at the muzzle spoils the aim while
  fixed (an estimate from the period complaint, no figure).
- **Curved sabre (1796 light):** "the finest cutting sword ever manufactured in quantity" (Wikipedia). Quick, but cuts
  maim more often than they kill.
- **Cuirassier sword: the deadliest sword.** A long straight thrusting blade (about 37 inches, 3 lb). The thrust killed
  more often; it is slower to recover than a sabre.
- **Heavy sword (1796 heavy):** heavy and a poor thruster (troopers later ground the hatchet point to a spear point).
  On these numbers it is the weakest trooper's sword.
- **Officer's sabre:** the lightest and quickest, the least deadly.
- **Lances:** the longest reach and a deadly point in the charge and against broken or loose foot. Slow and clumsy
  once the fight is a crowd, where a swordsman gets inside the point.

## How each stat would act in a battle

Anchored on today's line musket, which is the Brown Bess (`Balance.weapons.musket`: 150 / 200 studs, 20 s). So
1.5 studs a yard, max range 4/3 of effective (the game's own ratio), reload = 60 / rounds a minute, spread =
60 / Accuracy (so the Baker comes out at 0.63, next to today's rifle at 0.6).

| Stat | In the battle |
| --- | --- |
| Range | `effectiveRange` and `maxRange` |
| Accuracy | `spread`: how wide the balls fly (Sim/Ballistics) |
| Reload | `reload` seconds |
| Power | new: how often a ball carries on through a man (`volley.ball.carry*`) and how well it holds its hit chance at long range (a heavy ball slows less) |
| Reliability | new: each man's shot misfires this often (rain makes it worse) |
| Handling | new and small: stamina used running |
| Reach | new: in a clash, the longer weapon strikes first; a lance or bayonet against a sword wins the first blows |
| Kill | a landed blow's chance to kill (`melee.brawlKill` per weapon) |
| Speed | blows a second in the brawl |

Game numbers each weapon would get:

| In game | effectiveRange | maxRange | reload s | spread | misfire |
|---|---|---|---|---|---|
| Line musket | 150 | 200 | 20.0 | 1.0 | 15% |
| Fusilier musket | 150 | 200 | 20.0 | 0.91 | 12% |
| Armoury musket | 150 | 200 | 20.0 | 1.0 | 15% |
| Long musket | 150 | 200 | 20.0 | 1.0 | 15% |
| Light musket | 150 | 200 | 20.0 | 1.03 | 15% |
| Short musket | 112 | 149 | 20.0 | 1.2 | 15% |
| Pioneer musket | 112 | 149 | 20.0 | 1.15 | 15% |
| Horse carbine | 75 | 100 | 20.0 | 1.5 | 15% |
| Blunderbuss | 38 | 51 | 30.0 | 1.71 | 15% |
| Fowling piece | 120 | 160 | 30.0 | 0.97 | 15% |
| Desert long gun | 150 | 200 | 40.0 | 0.97 | 15% |
| Rifle | 300 | 400 | 30.0 | 0.63 | 18% |
| Frontier rifle | 300 | 400 | 40.0 | 0.63 | 18% |
| Hunter's rifle | 225 | 300 | 60.0 | 0.65 | 18% |
| Long rifle | 300 | 400 | 60.0 | 0.61 | 18% |
| Double rifle | 225 | 300 | 60.0 | 0.65 | 18% |
| Service pistol | 30 | 40 | 30.0 | 5.0 | 15% |
| Sea pistol | 30 | 40 | 30.0 | 4.0 | 15% |
| Hussar pistol | 22 | 29 | 30.0 | 6.0 | 15% |
| Miquelet pistol | 30 | 40 | 30.0 | 5.0 | 15% |
| Duelling pistol | 38 | 51 | 30.0 | 2.0 | 8% |
| Brass pistol | 18 | 24 | 30.0 | 7.5 | 15% |

Three things would change from today's game if these went in as they are:

1. **Rifles reach much further.** On the real ratio a Baker hits out to 300 studs (today's rifle: 220). The Kentucky and
   Harpers Ferry rifles too.
2. **Rifles hit less often a shot than today's rifle.** Today's rifle has an extra `hit = 1.7` added for balance; the
   real numbers have only the tighter spread. The real Baker loads faster (30 s, today 40 s) but kills fewer a minute.
3. **Every flintlock misfires** (15% of shots, rifles 18%), which the game has never had.

Weapons with no bayonet (Paget, blunderbuss, fowler, desert gun, Harpers Ferry, Jaeger, Kentucky, double rifle) would
leave the blade slot empty: their men fight with the butt.

## Tried in the battle sim

`lune run tools/weapontest 12`: 12 battles a row, 180 s of standing fire, no AI, morale off. Each weapon's game numbers
as above; misfires taken off the hit chance. Power, Handling, Reach, Kill and Speed are not in the sim yet, so the line
muskets that differ only there (Bess, Springfield, Charleville) come out the same.

Line 40 against a Brown Bess line of 40 at 100 studs (the Bess against itself: 23.5 lost to 26.9, which is the sim's
own spread):

| Gun | Its line lost | Bess line lost |
| --- | --- | --- |
| Fusilier musket | 26.2 | 26.0 |
| Short musket | 27.2 | 23.7 |
| Pioneer musket | 26.9 | 23.8 |
| Horse carbine, blunderbuss | 38.6 | 0 (out of range) |

The Potsdam's better sight and lock are about one man in this test, inside the noise; the short guns lose about three.

Light 20 against a Brown Bess line of 40 (men killed in the line; the light lost none beyond 150 studs):

| Gun | at 100 studs | at 160 | at 250 |
| --- | --- | --- | --- |
| Today's rifle | 18.3 | 19.7 | 0 |
| Rifle (Baker) | 13.1 | 14.6 | 11.7 |
| Frontier rifle | 9.7 | 11.2 | 8.9 |
| Long rifle | 7.3 | 8.4 | 6.0 |
| Hunter's rifle | 6.6 | 5.9 | 0 |
| Double rifle | 6.6 | 5.9 | 0 |
| Light musket | 15.5 | 0 | 0 |
| Fowling piece | 7.2 | 0 | 0 |
| Desert long gun | 6.9 | 0 | 0 |

Real rifles keep the job of shooting a line from where it cannot reply, now from much further out, but they kill
about a quarter fewer than today's tuned rifle. The Baker is clearly the best rifle in battle: the Kentucky aims
better, but a minute a shot halves its fire.

## Artillery

Guns get their own scales (a musket scores 4 on the artillery Range). `tools/arms/weapon_stats.py` ARTILLERY has every
value with its source or "est".

| Stat | Rule |
| --- | --- |
| Range | effective yards with round shot / 25 (mortars: furthest range in Adye) |
| Canister | canister yards / 7; mortars none |
| Reload | rounds a minute x 25 |
| Power | shot or shell pounds / 145 (the 12-inch shell = 100) |
| Mobility | 672 lb (British light 6-pounder barrel) / barrel weight |

| Gun | Range | Canister | Reload | Power | Mobility |
|---|---|---|---|---|---|
| British light 6-pounder (RHA) | 26 | 53 | 50 | 4 | 100 |
| French Year XI 6-pounder | 32 | 60 | 50 | 4 | 78 |
| Austrian cavalry 6-pounder | 18 | 58 | 50 | 4 | 75 |
| British 9-pounder | 34 | 64 | 50 | 6 | 44 |
| French 12-pounder (Gribeauval) | 39 | 94 | 25 | 9 | 31 |
| Austrian 12-pounder | 28 | 72 | 25 | 8 | 37 |
| Russian 12-pounder, smaller proportion | 32 | 79 | 25 | 7 | 64 |
| Russian half-pood unicorn | 28 | 79 | 38 | 12 | 40 |
| French 12-inch mortar (Gomer) | 56 | 0 | 12 | 100 | 20 |
| British 10-inch iron mortar | 100 | 0 | 12 | 62 | 38 |
| British 5 1/2 inch brass mortar (Royal) | 47 | 0 | 25 | 11 | 100 |

Best field gun: the French 12-pounder (range, canister). Most mobile: the British light 6-pounder. Furthest: the 10-inch
mortar. On the musket's 1.5 studs a yard a 6-pounder would reach ~980 studs (canister ~560); today 400 and 120, maps
~700-1,200 studs across: guns need their own ratio (0.6 studs a yard keeps 400; canister then ~230).
Sources: [napoleonguide range table](https://napoleonguide.com/artillery_ranges.htm),
[Canon de 12 Gribeauval](https://en.wikipedia.org/wiki/Canon_de_12_Gribeauval),
[Adye](https://www.gutenberg.org/cache/epub/73283/pg73283-images.html),
[History of War](https://www.historyofwar.org/articles/weapons_artillery_napoleonic.html).

## How to use this for decisions

1. Pick the ground scale per class: real musket : rifle : 6-pounder ranges are 1 : 2 : 6.5, today 1 : 1.5 : 2.7.
2. Match each weapon's job to its scores (Kentucky sharpshooters, Baker skirmishers, heavy musket + bayonet for the line,
   cuirassier sword for shock horse, curved sabre for light horse); the bots can pick by the same stats.
3. Show the scores as bars in the Arms tab so players see the trade.
4. Price from the scores: upgrades (Potsdam, Baker) vs sidegrades with a real weakness (Kentucky, Jaeger, lance, carbine).
5. Try every change in `tools/weapontest.luau` before Studio.
6. Build rules cheapest first: numbers the Sim has (range, aim, reload), then misfires and plug bayonet, then reach, kill,
   speed and ball carry.

## Open for Jeremy

- Put these in the game (weapons stop being looks only)? Then Power, Reliability, Reach, Kill and Speed need small
  rule changes in the Sim; range, aim and reload are numbers it already has.
- Misfires: a new rule every gun would have. Real, but it makes every volley a little weaker.
- No-bayonet guns emptying the blade slot, and the plug bayonet stopping fire: both real, both new rules.
- Cannons sit off the top of this Range scale (a 6-pounder's round shot carried several hundred yards); their rules
  are in `docs/guns.md`.

## What is an estimate

All Accuracy and Kill figures, every muzzle velocity, and every value marked "est" in `tools/arms/weapon_stats.py`. The
Power scores lean mostly on ball weight, which is known for most pieces, because the speeds are estimated by barrel
length alone. The firmest figures: ranges and rates of fire for the Bess, Charleville, Springfield and Baker;
calibres and weights for the Bess, Potsdam, Springfield, Charleville, Baker, Harpers Ferry, Paget, 1816 and sea
service pistols, the 1796 light sabre and the French heavy sword; misfires of 15-20% (Muir, Tactics and the Experience
of Battle in the Age of Napoleon, p. 78).

## Sources

- Brown Bess: [NPS, "Soldiers stare down the barrel of the Brown Bess"](https://www.nps.gov/articles/brown-bess.htm)
- Charleville: [Wikipedia](https://en.wikipedia.org/wiki/Charleville_musket); Springfield 1795: [Wikipedia](https://en.wikipedia.org/wiki/Model_1795_Musket)
- Potsdam: [Wikipedia](https://en.wikipedia.org/wiki/Potsdam_musket)
- 1810 Prussian test of four foreign muskets: [The Tactical Notebook, "Rating foreign muskets"](https://tacticalnotebook.substack.com/p/rating-foreign-muskets) (Scharnhorst 1813, Paret 1996)
- Misfires: [Palouse Wargaming Journal](https://palousewargamingjournal.blogspot.com/2012/12/musketry-effectiveness-on-early_20.html) citing Muir
- Baker: [Wikipedia](https://en.wikipedia.org/wiki/Baker_rifle); Harpers Ferry 1803: [Wikipedia](https://en.wikipedia.org/wiki/Harpers_Ferry_Model_1803); Long rifle: [Wikipedia](https://en.wikipedia.org/wiki/Long_rifle)
- Paget: [Military Heritage](https://www.militaryheritage.com/carbine1.htm); Blunderbuss: [Wikipedia](https://en.wikipedia.org/wiki/Blunderbuss)
- Pistols: [American Rifleman, sea service](https://www.americanrifleman.org/content/i-have-this-old-gun-british-pattern-1801-sea-service-pistol), [American Rifleman, 1816](https://www.americanrifleman.org/content/this-old-gun-u-s-model-1816-flintlock-pistol)
- Swords: [Wikipedia, 1796 light cavalry sabre](https://en.wikipedia.org/wiki/Pattern_1796_light_cavalry_sabre), [HROARR, cut vs thrust](https://hroarr.com/article/napoleonic-flame-war-cut-vs-thrust/)
- Lances: [History of War, Napoleonic lancers](https://www.historyofwar.org/articles/weapons_lancers.html)
- The pieces themselves: `docs/arms-models.md`
