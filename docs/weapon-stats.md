# Lines of Battle: weapon stats from the real pieces

2026-12-24 · Jeremy

Every weapon gets 1-100 scores worked out from one real quantity each (yards, rounds a minute, ball weight, misfires, pounds, inches), by one fixed rule, with no number set for balance. On that record the full-length line muskets are too close to rank, the Baker is the best all-round rifle, the Kentucky long rifle is the most accurate gun, the duelling pistol the best-aimed pistol and the cuirassier sword the deadliest sword. Values with no period figure for that exact piece are marked as estimates. These are in the game since Dec 25 (docs/lobby-panels.md "Arms").

## What the re-audit changed

Every section was checked again on Dec 25. These were wrong and are now corrected below:

- **The Prussian musket is not the best line musket.** In the Prussian army’s own test at 160 yards it hit 113 of 200, the British musket 116 and the French 99. It is also lighter (8.7 lb, not 10) and slower-shooting than first written.
- **Three rounds a minute was the top, not the norm.** Two to three is what trained men managed, so muskets now score 2.5.
- **The Baker loads slower than written.** One source says two aimed shots a minute, another about one with a patched ball. It now sits between them at 1.5.
- **The sea pistol is the short pattern,** so it does not aim better than the others, and the French pistol does not hit hardest.
- **The dragoon musket was also issued to French light companies and foot artillery,** so it goes back on the infantry list as well.
- **Mortar shell weights were guesses.** The gunner’s handbook of the time gives them, and they are now used.
- **Kills a battle were guessed at 20.** Eleven full bot battles gave 111 for a line regiment and 26 for light infantry, so the old pay of 8 a kill would have filled every star in under 20 battles.
- **The Reload stars were far too strong.** A full-Reload line beat a raw one 96% of the time, and a raw regiment with a Masterwork musket almost always lost to a veteran one with a Cracked musket. That broke your rule that a good gun should help new troops.

## The stats

Firearms get seven stats and blades three. Range is the obvious one; the rest are what period tests and armies actually compared: hits at range, rate of fire, ball weight, misfires, weight to carry, and for blades the old argument of point against edge and the lance’s reach against the sword’s quickness.

| Stat | What it is in reality | Rule for the 1-100 score |
|---|---|---|
| Range | yards at which a trained man was expected to hit a man | yards / 3 (300 yd = 100) |
| Accuracy | hit chance on a standing man at 50 yards, on a range | the % itself (all estimates) |
| Reload | aimed rounds a minute by a trained man | rounds x 25 (4 a minute = 100) |
| Power | muzzle energy of the shot (ball weight and speed) | Brown Bess = 100 |
| Reliability | shots that go off | 100 - misfires in 100 |
| Handling | weight carried and swung | 5.1 lb / weight (the Paget carbine = 100); pistols 2.2 lb / weight |
| Reach | length in hand with its bayonet fixed | inches / 108 (the 9 ft lance = 100) |
| Kill (blades) | chance a landed blow puts a man out | the % itself (estimates) |
| Speed (blades) | how quick it is to swing | 1.8 lb / weight (the officer’s sabre = 100); a bayonet counts the musket under it |

The arithmetic is in tools/arms/weapon_stats.py on main, with a source or “est” beside every real value.

## Long guns

| In game | Real piece | Range | Accuracy | Reload | Power | Reliability | Handling | Reach |
|---|---|---|---|---|---|---|---|---|
| Line musket | British India Pattern ‘Brown Bess’ | 33 | 60 | 62 | 100 | 85 | 56 | 67 |
| Fusilier musket | Prussian Potsdam musket, model 1809 | 33 | 60 | 62 | 67 | 85 | 59 | 68 |
| Armoury musket | U.S. Model 1795 Springfield | 33 | 60 | 62 | 84 | 85 | 51 | 67 |
| Long musket | French 1777 corrected An IX ‘Charleville’ | 33 | 60 | 62 | 80 | 85 | 50 | 70 |
| Light musket | French An IX dragoon musket | 33 | 58 | 62 | 76 | 85 | 54 | 66 |
| Short musket | British 1796 heavy dragoon carbine | 25 | 50 | 62 | 82 | 85 | 68 | 52 |
| Pioneer musket | Austrian pioneer musket | 25 | 52 | 62 | 69 | 85 | 64 | 63 |
| Horse carbine | British Paget light cavalry carbine | 17 | 40 | 62 | 43 | 85 | 100 | 29 |
| Blunderbuss | Italian blunderbuss, Cominazo barrel | 8 | 35 | 50 | 48 | 85 | 73 | 34 |
| Fowling piece | Flintlock fowler, about 1815 | 27 | 62 | 50 | 63 | 85 | 78 | 49 |
| Desert long gun | North African long gun, miquelet lock | 33 | 62 | 38 | 47 | 85 | 57 | 72 |
| Rifle | British Baker rifle, pattern 1800 | 67 | 95 | 38 | 55 | 82 | 57 | 64 |
| Frontier rifle | U.S. Model 1803 Harpers Ferry rifle | 67 | 95 | 38 | 34 | 82 | 57 | 46 |
| Hunter’s rifle | Hessian Jaeger rifle | 50 | 93 | 25 | 51 | 82 | 57 | 34 |
| Long rifle | Kentucky rifle by John Spitzer, about 1810 | 67 | 98 | 25 | 28 | 82 | 60 | 59 |
| Double rifle | American swivel-barrel double rifle | 50 | 93 | 25 | 22 | 82 | 51 | 50 |

The Power order among the full-length muskets is the least safe part of this table. Measured musket speeds run from 377 m/s (the Prussian gun) to 476 m/s (Mordecai’s 1840 test of an English musket), and the French cartridge held more powder than the British one.

- **Line musket (Brown Bess).** The heaviest ball of any long gun here (.75 bore, about 32 g), so the most Power. Otherwise the standard: 100 yards, 2 to 3 rounds a minute, socket bayonet. It hit most often of the muskets in the Prussian test at 160 yards (116 of 200).
- **Fusilier musket (Potsdam 1809).** The lightest full-length musket (8.7 lb). It had a rear notch and a pan shield against wet weather, but the Prussian test put it level with the British musket (113 of 200), so neither gets a bonus here. Its ball is lighter and slower than the Bess’s.
- **Armoury musket (Springfield 1795) and Long musket (Charleville An IX).** The French pattern and its American copy, with the same .65 ball, lighter than the Bess’s. The Charleville is the longest line musket, so it has the most Reach of them with a bayonet. In the Prussian tests the French musket hit most often at 100 paces and less than the Bess at 160 yards (99 of 200), so Accuracy is left equal.
- **Light musket (An IX dragoon).** A musket about 11 cm shorter in the barrel and a little lighter (9.4 lb). Dragoons, foot artillery and the light companies (voltigeurs) all carried it.
- **Short musket (1796 heavy dragoon carbine) and Pioneer musket.** Short barrels: less range and aim, easier to carry. The pioneer musket’s own sword bayonet gives it more reach than its length suggests.
- **Horse carbine (Paget).** The lightest gun by far (5 lb 1 1/2 oz for an original) and quick to load with its swivel ramrod, but a 16 inch barrel: short range, poor aim, no bayonet.
- **Blunderbuss.** A dozen small balls at once: deadly at a few yards, nothing beyond. The trumpet mouth made loading easy; whether it spread the shot is disputed. No bayonet.
- **Fowling piece.** A light sporting gun: aims as well as a musket, loads slower (no cartridges), takes no bayonet.
- **Desert long gun.** Very long and slim: a long reach as a club and a musket’s range, but a small ball and slow loading.
- **Rifle (Baker): the best all-round rifle.** Twice the musket’s range and far better aim. Its maker’s own words were that 200 yards was the range he could fire at with certainty. About one shot a minute with a patched ball and two at best, the most Power of the rifles, and a 23 1/2 inch sword bayonet so it can still fight.
- **Frontier rifle (Harpers Ferry 1803).** The Baker’s range, aim and loading time (all estimates for this piece) with a much smaller ball and no bayonet.
- **Hunter’s rifle (Jaeger).** Short and heavy-balled: hits hard for a rifle, but the slowest to load and a shorter range. No bayonet (Jaegers carried a hanger).
- **Long rifle (Kentucky): the most accurate gun in the game.** The longest rifled barrel; a rifleman could hit a man at 200 yards or more. But a tiny ball (about .44), a minute a shot, and no bayonet.
- **Double rifle.** Two shots ready, then it must load both: one extra shot at the start of a fight, the same rate after.

## Pistols

All pistols were weapons of a few yards, so Range and Accuracy sit near the bottom of the scale.

| In game | Real piece | Range | Accuracy | Reload | Power | Reliability | Handling |
|---|---|---|---|---|---|---|---|
| Service pistol | U.S. Model 1816 pistol | 7 | 12 | 50 | 17 | 85 | 69 |
| Sea pistol | British sea service pistol, short pattern | 7 | 12 | 50 | 19 | 85 | 73 |
| Hussar pistol | French cavalry pistol, year XIII | 3 | 10 | 50 | 12 | 85 | 79 |
| Miquelet pistol | Spanish miquelet pistol, about 1800 | 7 | 12 | 50 | 26 | 85 | 79 |
| Duelling pistol | Saw-handled duelling pistol, Richard Hollis | 8 | 30 | 50 | 15 | 92 | 85 |
| Brass pistol | Brass-barrelled pistol with spring bayonet | 4 | 8 | 50 | 19 | 85 | 100 |

- **Duelling pistol: the best shot.** Sights, a set trigger and a fine lock make it the most accurate and the most reliable (both estimates), but it has the smallest ball.
- **Hussar pistol.** The biggest ball (a 17.1 mm bore), but the only published figures give it a slow 168 m/s and 5 to 10 metres of useful range. The other pistols’ speeds are estimates, so do not rank pistols by Power.
- **Sea pistol.** Our model is 15.5 inches long, which is the short pattern with about 9 inches of barrel, so it shoots like the service pistol. Its difference is the belt hook instead of a holster.
- **Brass pistol.** The lightest; its folding spring bayonet is a last-ditch blade.

## Blades and lances

| In game | Real piece | Reach | Kill | Speed | Use |
|---|---|---|---|---|---|
| Bayonet | Brown Bess socket bayonet | 67 | 70 | 18 | thrust |
| Sword bayonet | Baker sword bayonet | 73 | 70 | 16 | cut and thrust |
| Long bayonet | Austrian pioneer sword bayonet | 73 | 70 | 16 | cut and thrust |
| Plug bayonet | Plug bayonet, ivory grip | 64 | 70 | 18 | thrust |
| Foot sabre | French infantry sabre (briquet), year IX/XI | 27 | 50 | 96 | chop |
| Curved sabre | British 1796 light cavalry sabre | 36 | 60 | 85 | cut |
| Hussar sabre | French light cavalry sabre, year XI | 37 | 63 | 75 | cut, some point |
| Heavy sword | British 1796 heavy cavalry sword | 37 | 60 | 69 | cut |
| Cuirassier sword | French cuirassier sword, year XIII | 41 | 85 | 60 | thrust |
| Officer’s sabre | American infantry officer’s sabre, 1805-15 | 34 | 50 | 100 | cut |
| Lance | French ball lance, model 1807 | 91 | 90 | 27 | thrust, charging |
| Long lance | British lance, 1821 | 100 | 90 | 25 | thrust, charging |

Every Kill score is an estimate. The writers of the time agreed that the point killed more often than the edge, but no count of deaths by weapon turned up.

- **Bayonets.** Reach is the line musket’s 55 inches plus the blade, so a man on foot with a fixed bayonet out-reaches every sword. That is why formed infantry held off horse.
- **Plug bayonet.** It is pushed into the muzzle, so the musket cannot fire while it is fixed. That is its real difference, and it should be its rule.
- **Sword bayonets.** The longest bayonets and they can cut, but the weight at the muzzle spoils the aim while fixed (an estimate from the period complaint, no figure).
- **Foot sabre (briquet).** 28.8 inches overall and under 2 lb, with a short hatchet point. Its owners used it mostly to cut brush. It is carried instead of a bayonet: a musket line charged with sabres in hand wins 2 fights in 100 against 22 with bayonets, but riflemen whose gun takes no bayonet do a little better with it than with the butt (40 fights each). Sources: [measurements](https://sevenswords.uk/french-briquet/).
- **Curved sabre (1796 light).** “The finest cutting sword ever manufactured in quantity”: quick, but cuts maim more often than they kill.
- **Cuirassier sword: the deadliest sword.** A long straight thrusting blade (38 1/4 inches, just under 3 lb). The thrust killed more often; it is slower than a sabre.
- **Heavy sword (1796 heavy).** Heavy and a poor thruster (troopers later ground its hatchet point to a spear point). On these numbers it is the weakest trooper’s sword.
- **Officer’s sabre.** The lightest and quickest, the least deadly.
- **Lances.** The longest reach and a deadly point in the charge and against broken or loose foot. Slow once the fight is a crowd, where a swordsman gets inside the point.

## Artillery

Guns get their own scales because they reach far past any musket: on the artillery Range scale a musket scores 4. On the record the French 12-pounder is the best field gun (the longest range and deadliest canister), the British light 6-pounder the most mobile, and the British 10-inch mortar has the furthest measured range.

| Stat | What it is in reality | Rule for the 1-100 score |
|---|---|---|
| Range | effective yards with round shot (mortars: the furthest range in Adye’s tables) | yards / 25 (2,500 yd = 100) |
| Canister | yards canister was used out to | yards / 7 (700 yd = 100); mortars fire none |
| Reload | rounds a minute | rounds x 25, as for muskets |
| Power | weight of the shot or shell | pounds / 162 (the 12-inch shell = 100) |
| Mobility | barrel weight | 672 lb (the British light 6-pounder) / weight |

| Gun | Range | Canister | Reload | Power | Mobility |
|---|---|---|---|---|---|
| British light 6-pounder (Royal Horse Artillery) | 26 | 53 | 50 | 4 | 100 |
| French Year XI 6-pounder | 32 | 60 | 50 | 4 | 78 |
| Austrian cavalry 6-pounder | 18 | 58 | 50 | 4 | 75 |
| British 9-pounder | 34 | 64 | 50 | 6 | 44 |
| French 12-pounder (Gribeauval) | 36 | 86 | 25 | 8 | 31 |
| Austrian 12-pounder | 28 | 72 | 25 | 7 | 37 |
| Russian 12-pounder, smaller proportion | 28 | 72 | 25 | 8 | 64 |
| Russian half-pood unicorn | 28 | 79 | 38 | 11 | 40 |
| French 12-inch mortar (Gomer) | 56 | 0 | 12 | 100 | 23 |
| British 10-inch iron mortar | 100 | 0 | 12 | 57 | 37 |
| British 5 1/2 inch brass mortar (Royal) | 47 | 0 | 25 | 9 | 100 |

The French mortar’s Range is for a small charge (3 1/2 lb). The same handbook lists the Gomer pattern at 2,700 with a full 12 lb, which would make it the furthest, but its two French tables disagree with each other, so the measured one is used.

- **6-pounders.** Two rounds a minute and light enough to gallop. The French one outranges the British; the Austrian cavalry gun is the shortest-ranged gun here.
- **British 9-pounder.** The 6-pounder’s rate of fire with 50% more shot and longer reach, at twice the weight.
- **12-pounders.** Half the rate of fire (one round a minute) but the heaviest shot and the deadliest canister. The Russian lighter pattern moves almost like a 9-pounder.
- **Unicorn.** A gun-howitzer: an 18 lb shell, canister like a 12-pounder, a little quicker to load.
- **Mortars.** Huge shells lobbed over walls and hills, no canister, about one round in two minutes (estimate). The little Royal mortar can be carried by its crew.

On the musket’s own ratio of 1.5 studs a yard, a British 6-pounder would reach about 980 studs with round shot and 560 with canister. The maps are roughly 700-1,200 studs across, so guns cannot use the infantry’s ratio without outranging the whole map. In the game since Dec 25 at 0.6 studs a yard, mortars 0.3 (docs/guns.md).

Estimates here: the Russian 12-pounder’s shot and its range for the short gun, the Austrian 6-pounder’s barrel weight, and every reload rate for mortars, the unicorn and the 12-pounders except the French one. The 12-pounder now uses the same range table as the other guns. Ranges come from [napoleonguide.com’s range table](https://napoleonguide.com/artillery_ranges.htm), [Wikipedia on the Gribeauval 12-pounder](https://en.wikipedia.org/wiki/Canon_de_12_Gribeauval) and [Adye’s Bombardier and Pocket Gunner](https://www.gutenberg.org/cache/epub/73283/pg73283-images.html); rate of fire from [History of War](https://www.historyofwar.org/articles/weapons_artillery_napoleonic.html).

## In a battle

The game numbers are anchored on today’s line musket, which is the Brown Bess (150 studs effective, 200 max, 20 s reload). That makes 1.5 studs a yard, max range 4/3 of effective (the game’s own ratio), reload 50 / rounds a minute (so 2.5 a minute is today’s 20 s), and spread 60 / Accuracy, which puts the Baker at 0.63, next to today’s rifle at 0.6.

| Stat | What it would do in the battle |
|---|---|
| Range | effective and max range |
| Accuracy | how wide the balls fly |
| Reload | seconds to load |
| Power | new: how often a ball carries on through a man, and how well it keeps its hit chance far out (a heavy ball slows less) |
| Reliability | new: each man’s shot misfires this often, more in rain |
| Handling | new and small: stamina used running |
| Reach | new: in a clash the longer weapon strikes first |
| Kill | a landed blow’s chance to kill |
| Speed | blows a second in hand to hand |

| In game | Effective range (studs) | Max range (studs) | Reload (s) | Spread | Misfires |
|---|---|---|---|---|---|
| Line, Fusilier, Armoury and Long muskets | 150 | 200 | 20 | 1.0 | 15% |
| Light musket | 150 | 200 | 20 | 1.03 | 15% |
| Short musket | 112 | 149 | 20 | 1.2 | 15% |
| Pioneer musket | 112 | 149 | 20 | 1.15 | 15% |
| Horse carbine | 75 | 100 | 20 | 1.5 | 15% |
| Blunderbuss | 38 | 51 | 25 | 1.71 | 15% |
| Fowling piece | 120 | 160 | 25 | 0.97 | 15% |
| Desert long gun | 150 | 200 | 33 | 0.97 | 15% |
| Rifle, Frontier rifle | 300 | 400 | 33 | 0.63 | 18% |
| Hunter’s rifle, Double rifle | 225 | 300 | 50 | 0.65 | 18% |
| Long rifle | 300 | 400 | 50 | 0.61 | 18% |
| Service, Sea and Miquelet pistols | 30 | 40 | 25 | 5.0 | 15% |
| Hussar pistol | 15 | 20 | 25 | 6.0 | 15% |
| Duelling pistol | 38 | 51 | 25 | 2.0 | 8% |
| Brass pistol | 18 | 24 | 25 | 7.5 | 15% |

Three things would change from today’s game:

1. **Rifles reach much further.** On the real ratio a Baker hits out to 300 studs (today’s rifle: 220), and so do the Kentucky and Harpers Ferry rifles.
2. **Rifles hit less often a shot than today’s rifle.** Today’s rifle has an extra hit bonus of 1.7 added for balance; the real numbers have only the tighter spread. The real Baker loads a little faster (33 s against today’s 40 s) but kills fewer a minute, partly because misfires are new.
3. **Every flintlock misfires,** 15% of shots and 18% for rifles, which the game has never had.

Guns that took no bayonet (Paget, blunderbuss, fowler, desert gun, Harpers Ferry, Jaeger, Kentucky, double rifle) would leave the blade slot empty: their men fight with the butt.

## Tried in the battle sim

On the real numbers the Baker and the Harpers Ferry are the best rifles in battle. They kill a quarter to a third fewer men than today’s tuned rifle at the ranges both reach, but shoot from much further out. Each row is 100 battles (the first version used 12, too few to trust) of 180 s standing fire, no AI, morale off, with misfires taken off the hit chance (tools/weapontest.luau). Today’s rifle has no misfires. Power, Handling, Reach, Kill and Speed are not in the sim yet, so guns that differ only there come out the same.

Line of 40 against a Brown Bess line of 40 at 100 studs (the Bess against itself lost 25.1 to 26.7, which is the sim’s own noise):

| Gun | Its line lost | Bess line lost |
|---|---|---|
| Fusilier, Armoury and Long muskets | 25.1 | 26.7 |
| Short musket | 27.0 | 23.6 |
| Pioneer musket | 27.0 | 23.7 |
| Horse carbine, blunderbuss | 38.0 | 0 (out of range) |

Light infantry of 20 against a Brown Bess line of 40: men killed in the line. The light lost none beyond 150 studs.

| Gun | At 100 studs | At 160 studs | At 250 studs |
|---|---|---|---|
| Today’s rifle | 18.2 | 18.9 | 0 |
| Rifle (Baker), Frontier rifle | 11.9 | 13.8 | 10.6 |
| Long rifle | 8.1 | 9.4 | 7.3 |
| Hunter’s rifle, Double rifle | 7.6 | 8.1 | 0 |
| Light musket | 14.7 | 0 | 0 |
| Fowling piece | 10.9 | 0 | 0 |
| Desert long gun | 9.3 | 0 | 0 |

All four full-length muskets fight the same. The short guns lose about two men more and kill about three fewer. The Kentucky aims better than the Baker, but a minute a shot costs it about a third of the Baker’s kills.

## How to use this for decisions

The scores settle what is better than what. They do not settle how many studs or seconds the game uses: that is the ground scale, one choice per class.

1. **Pick the ground scale per class.** In reality musket, rifle and 6-pounder ranges run 1 : 2 : 6.5. Today the game runs 1 : 1.5 : 2.7 (150, 220, 400 studs). Keep the real ratio for infantry (1.5 studs a yard: rifles to 300 studs), and give guns their own, smaller ratio so they fit the maps. For example 0.6 studs a yard keeps the 6-pounder at today’s 400 studs and puts its canister at about 230 instead of 120.
2. **Make each weapon’s job match its scores.** Sharpshooters get the Kentucky (Accuracy 98), skirmish lines the Baker (Range and Reload), line regiments a heavy musket and bayonet (Power and Reach), shock cavalry the cuirassier sword (Kill), and light horse the curved sabre (Speed). The same stats tell the bots what to pick and when to close.
3. **Show the scores in the Arms tab** as bars, so a player sees the trade before buying: the Kentucky beats the Baker on Accuracy and loses on Reload and Power.
4. **Price from the scores.** Few real weapons are better everywhere: the Baker over the Harpers Ferry (more Power and a bayonet) is the clearest. The full-length muskets are equals, so they sell on looks. Sidegrades with a real weakness (Kentucky, Jaeger, lance, carbine) sell on taste and playstyle. Which upgrades go for gold, Robux or stars is the call to make here.
5. **Test every change in the sim before Studio.** tools/weapontest.luau answers “what happens if” in a few minutes, as it did for the rifle rows above.
6. **Build the rules cheapest first.** Range, aim and reload are only numbers the Sim already has. Misfires and the plug bayonet are small rules. Reach, Kill and Speed in hand to hand, and Power in ball carry, are bigger. The artillery scores slot into the gun choice the camp does not have yet.

## Implementation plan: weapons, stars and experience

The weapon decides range, accuracy and misfires. The stars decide how fast the men load, how well they drill, march and fight. Any regiment may carry any weapon on its unit type’s list, whatever its stars (Jeremy, Dec 24 10:48 PM: “if you have a relatively unseasoned regiment, but you give them a good gun, that should be allowed”).

### Who can carry what

| Unit type | Long arm | Blade | Sidearm |
|---|---|---|---|
| Line and light infantry (one shared list) | every musket and rifle: Bess, Potsdam, Springfield, Charleville, An IX dragoon musket, pioneer musket, blunderbuss, fowler, desert gun, Baker, Harpers Ferry, Jaeger, Kentucky, double rifle | the four bayonets, plus a short infantry sabre (a new model: the French An IX briquet carried by grenadiers and light infantry) | none |
| Cavalry | carbines: Paget, 1796 heavy dragoon carbine, An IX dragoon musket (on both lists: French dragoons and light companies both carried it) | the five swords and two lances | the six pistols |
| Artillery | the eleven guns, one per battery | crew carry a short sword (looks only) | none |

Line and light differ by formation and drill (close order or loose), not by the gun. A gun with no bayonet leaves that regiment’s blade slot empty.

### Reload comes from stars, aim from the weapon

The weapon keeps one fixed fact about loading, its load type, because a patched rifle ball really did take longer to ram than a musket cartridge. Every improvement in speed comes from the Reload stars.

| Load type | Weapons | x musket time |
|---|---|---|
| Cartridge | all muskets, carbines, pioneer musket | 1 |
| Loose powder | blunderbuss, fowler, all pistols | 1.25 |
| Military rifle | Baker, Harpers Ferry (and the desert gun’s long barrel) | 1.67 |
| Patched rifle | Jaeger, Kentucky, double rifle | 2.5 |

These now match the game numbers above; the first version did not.

### What each star does

Each skill takes 0 to 4 stars, and 5 skills x 4 = 20 stars. Each star gives less than the one before (the curve flattens), like real drill: the first weeks teach the most.

| Skill (line, light) | 0 stars | 1 | 2 | 3 | 4 | What it changes |
|---|---|---|---|---|---|---|
| Reload (drill) | 21 s | 20.4 s | 19.8 s | 19.4 s | 19 s | a musket’s load; x load type for other guns |
| Discipline | x1 | x0.90 | x0.82 | x0.76 | x0.72 | time to change formation, turn and step off |
| Stamina | x1 | x0.90 | x0.82 | x0.76 | x0.72 | stamina spent running and fighting |
| Bayonet (melee) | x1 | x1.15 | x1.26 | x1.34 | x1.40 | blows landed hand to hand, on top of the blade’s Kill and Speed |
| Aim (small) | x1 | x1.04 | x1.07 | x1.09 | x1.10 | spread; the weapon does the rest. Your call whether to drop it |

Reload looks small but is not. In a standing firefight every second counts twice, because the side that loses men first also shoots less:

| Reload, 0 stars to 4 | Full Reload beats none | Raw men with a Masterwork musket against 4-star men with a Cracked one |
|---|---|---|
| 30 s to 15 s (first version) | 96% | win 6% |
| 25 s to 17 s (the real 2 to 3 a minute) | 96% | win 26% |
| 22 s to 18 s | 81% | win 48% |
| 21 s to 19 s (used above) | 70% | win 59% |

The last row is the first where a good gun beats good drill, which is what you asked for.

| Skill (cavalry) | 0 stars | 1 | 2 | 3 | 4 |
|---|---|---|---|---|---|
| Reload (pistol and carbine) | x1.05 | x1.02 | x0.99 | x0.97 | x0.95 |
| Charge | x1 | x1.15 | x1.26 | x1.34 | x1.40 |
| Discipline, Stamina | as the foot |  |  |  |  |
| Aim (small) | as the foot |  |  |  |  |

| Skill (artillery) | 0 stars | 1 | 2 | 3 | 4 |
|---|---|---|---|---|---|
| Reload (gun drill) | x1.05 | x1.02 | x0.99 | x0.97 | x0.95 |
| Laying (aim) | x1 | x1.12 | x1.20 | x1.26 | x1.30 |
| Discipline, Stamina, Bayonet | as the foot |  |  |  |  |

Gun laying is the crew’s skill, so artillery keeps a real aim skill. Only the infantry Reload row has been tried in the sim; the other rows are estimates to test before they go in.

### How experience is earned

Each unit type has its own experience and stars, earned by the type the player commanded in that battle.

| Task | Experience | Gold | Today |
|---|---|---|---|
| Each enemy killed, commanding line infantry | +1.5 | +1.5 | +1 each, up to 100 |
| Each enemy killed, commanding light infantry | +5 | +5 | +1 each, up to 100 |
| Each enemy killed, cavalry or artillery | +0.6 cavalry, +1.5 cannon, +3 mortars | the same | +1 each, up to 100 |
| Win | +30 | +30 | +50 experience, +60 gold |
| Take an objective (Take and Hold) | +10 each | +10 each | +20 gold for each point held at the end |
| Finish the battle (by share commanded) | +20 | +20 | +100 experience, +100 gold |
| First win of the day | +50 | +100 | +100 gold |

Kills are most of it, as Jeremy asked (Dec 24 11:12 PM: “based on kills mostly”). In 11 full bot battles, 5 regiments a side and about 15 minutes each, a line regiment killed 111 and a light one 26, so one price for every unit would starve light infantry. At these prices both earn about 160 from kills and 20 to 70 from the rest. Kill pay stops at 300 a battle so nobody farms a stuck enemy, and under 2 minutes commanded pays nothing, as today. Real players will kill more or fewer than bots, so check this again after playtests.

A usual battle pays about 180 to 240 of each, so the star costs below still hold.

### What a star costs

Each star costs 15% more than the last. That is the “logarithmic” feel: early stars come fast and each later one takes longer.

| Stars | Cost of that star | Total so far | Battles at ~225 a battle |
|---|---|---|---|
| 1 | 100 | 100 | under 1 |
| 4 (Trained) | 150 | 490 | 2 |
| 9 (Seasoned) | 310 | 1,670 | 7 |
| 14 (Veteran) | 620 | 4,050 | 18 |
| 20 (Elite) | 1,420 | 10,250 | 46 |

Today’s rule (each star 50 more than the last) needs 11,500 in all, so this is a little cheaper overall. 46 battles is about 12 hours of fighting for one unit type.

### Weapon tiers from packs

Tiers change only what condition really changes: aim and the lock for guns, edge and balance for blades. Range and load type never change.

| Tier | Gun accuracy | Gun misfires | Gun power | Blade Kill and Speed | Combine |
|---|---|---|---|---|---|
| Cracked | x0.80 | x2 | x0.90 | x0.80 | 2 make a Standard |
| Standard | the tables above | the tables above | the tables above | the tables above | 2 make a Fine |
| Fine | x1.10 | x0.70 | x1.05 | x1.10 | 2 make a Masterwork |
| Masterwork | x1.25 | x0.40 | x1.10 | x1.25 |  |

A Masterwork line musket aims at 75 against the Standard’s 60 and misfires about 1 shot in 17; a Cracked one aims at 48 and misfires 3 in 10. As built, a tier tightens the aim and raises the chance that a ball on target strikes. In the sim (150 to 200 fights, line musket, 100 studs) Standard beats Cracked 85% of the time, Fine beats Standard 64%, and Masterwork beats Standard 83% (62% before) and Fine 71%. Power moves because a worn bore leaks gas past the ball and a gunsmith’s tight bore does not.

The tier sizes are estimates set to feel clearly different (Jeremy, Dec 24 11:12 PM: “masterwork is noticeably better”); the direction of each is real, the size is not from any test. Range and load type never change with tier. One weapon item arms one regiment, so arming line, light and horse alike takes three. Every pack lists each item’s odds before opening, players Roblox marks as restricted can buy items directly instead, and selling is back to the game for gold, never player to player (Roblox’s paid random items rules).

### Build order

| Step | What | Where | Size |
|---|---|---|---|
| 1 | Equipment lists by unit type; carbines to cavalry (the dragoon musket on both lists); drop star-unlocks on weapons | Config/Arms | small |
| 2 | Each picked weapon’s range, spread and load type used in battle | Balance, Sim/Fire, Sim/Ballistics | medium |
| 3 | New star curves (Reload, Discipline, Stamina, Bayonet, small Aim) | Config/StatTiers | small |
| 4 | Experience sources and the 15% star cost | Config/Experience, the end-of-battle award | small |
| 5 | Misfires | Sim/Combat | small |
| 6 | Plug bayonet stops fire; no-bayonet guns empty the blade slot | Sim/Fire, LookRules | small |
| 7 | Blade Reach, Kill and Speed in the brawl; Power as ball carry | Sim/Melee, Sim/Brawl, Sim/Combat | medium |
| 8 | Scores as bars in the Arms tab | Render/ArmsView | medium |
| 9 | Tiers, packs, duplicates, combining, selling, odds screen, restricted-player shop | new Packs service, profile version 6 | large |
| 10 | Bots pick weapons by their job | SimpleBots | small |

Every step is checked in the battle sim before Studio, and tools/tiertest is run again after step 3 (today a full-star line beats a raw one about 80% of the time).

## UI: fitting this into the regiment window and shop

Everything goes into screens we already have, in the same ForgeGUI style: navy panels with gold borders, red primary buttons, navy secondary buttons, the parchment experience panel with gold stars, and item tiles that say Yours, Trying or New with the red “!” badge. No new window is needed except the pack opening.

### Regiment window, Arms tab (left)

| Today | With tiers and stats |
|---|---|
| Slot titled “Musket” | “Long arm” for foot (muskets and rifles in one list); cavalry gets Blade, Pistol, Carbine, Finish |
| Tile bottom line: Yours / Trying / New | “Yours x2 · Fine”, or “Not owned” greyed; New keeps the “!” |
| One gold border on every tile | Border by tier: Cracked dull iron with a hairline crack, Standard today’s gold, Fine bright steel, Masterwork polished gold with a small laurel. Colour plus a word, never colour alone |
| Price on unowned pieces | No price: weapons come from packs. A greyed tile says “From packs” and opens its odds |

### Regiment window, middle (the soldier)

- Replace the one-line description under the soldier with a parchment stat strip: Range, Accuracy, Power, Reliability, Handling, Reach as short gold bars with the number, and the load type as a word (Cartridge, Patched rifle). Blades show Reach, Kill, Speed.
- While trying a piece, each bar shows the change against what the regiment carries now: a green “+6” or red “-12” beside it. That is where a player sees the trade (Kentucky: Accuracy +38, Power -72).
- Under the strip, the red primary button stays Save. Two navy buttons appear when they apply: “Combine 2 → Masterwork” when two of a tier are owned, and “Sell for 300 gold”. Both ask once in today’s “changes not saved” style of box.
- If arming another unit type with the same piece needs another copy, the tile says “In use by Light infantry” and the Save button says “Need another copy”.

### Regiment window, right (experience)

- Same parchment panel and five star rows. The help line under each skill gives real numbers instead of percentages: “Loads in 20.4 s. Next star: 19.8 s.” for Reload, “Forms and turns 10% quicker” for Discipline.
- The bar at the top follows the new star cost: “80 of 110 to the next star”.
- Cavalry shows all five rows now (Reload and Aim mean pistol and carbine), so no greyed rows.

### Shop: a Packs tab

| Part | How it looks |
|---|---|
| Tab | “Packs” first in the Quartermaster’s tabs, before Regiments and Dyes |
| Pack cards | Navy cards with gold frames, one per pack (Armoury, Colours, Colours of the Regiment for flag pieces), gold price on the red button |
| Odds | A navy “Odds” button on every card opens the full list with each item’s % (Roblox requires this before buying; a bare (i) is not enough) |
| Pity | A thin gold bar under each card: “A Fine weapon within 4 packs”. Roblox requires the number of packs that triggers it to be shown, and if odds move with every pack, that player’s current odds before each one |
| Opening | A short reveal in the window: a wooden crate lid lifts, cards turn over one by one, each flashing its tier colour; a Fine one gets a longer flash |
| Duplicates | A 1-of-1 colour or emblem already owned shows stamped “Already yours” with “+250 gold” counting up |
| Restricted players | Roblox flags some players; for them the Packs tab shows each item for direct purchase at its average pack cost instead |
| Get more gold | The gold counter at the top gets a small red “+” that opens gold packs (Robux); nothing pops up by itself |

The shop’s written rule today is “No random boxes”. Packs reverse that by your choice; the rest stays: nothing sold in battle, no pop-up offers.

### Battle and results

- The regiment card in the battle HUD shows the weapon’s small icon and a tier pip.
- A misfire shows as a flash in the pan with no shot and no ball: a real sight, and it tells the player why fewer fell.
- The results screen lists the experience by line (finish, win, kills, objectives, men brought home, first win of the day) and the gold, then “Enough gold for a pack” when it is.

### Phone

As today: Pieces and Colours chips become Pieces and Stats, so the stat strip takes its own page; every button stays about 44 points; the pack reveal fills the window.

## As built (Dec 25)

- Jeremy: “build corrected”. Weapons, blades, tiers, misfires, no-bayonet guns, the plug bayonet, star curves, pay, the shared equipment list, packs, combining, selling and the screens are in the game.
- A weapon’s numbers lie over the experience panel on the right while a weapon list is open, instead of under the soldier: there the bars fit on a phone and he stays in view.
- Cavalry earns 0.6 a kill, because in eight bot battles a horse regiment brought down about 290 men against a line’s 134.
- Cannon earn 1.5 a kill and mortars 3: in bot battles on three maps a battery of cannon brought down about 100 men a battle (42 battles) and one of mortars about 56 (33 battles).
- Light infantry earns 5 a kill (6 until its bots learned to stand, plant stakes and shoot): about 27 kills a battle now.
- Rifles on line infantry (30 fights each): standing at 200 studs a line of rifles beats a line of muskets every time without losing a man; at 100 studs it loses 9 in 10; a musket line that marches in to 90 studs wins nearly every time.
- Not built: the real cannon’s numbers (artillery keeps the rules in docs/guns.md).

- Pack odds (Jeremy, Dec 25): 30% Cracked, 65% Standard, 5% Fine, no Masterwork. A Masterwork is only made by combining: from packs alone about 19 packs for a line musket, 38 for a Baker and 75 for the double rifle, or 8 for whichever weapon gets there first. A Fine weapon is guaranteed within 5 packs, which lifts the real Fine rate to about 9%.

## What is an estimate

All Accuracy and Kill figures, most muzzle velocities, and every value marked “est” in tools/arms/weapon_stats.py. The lance weights rest on one forum figure with no source named, and the whole weight of the fowler, desert gun, Jaeger, Kentucky, double rifle and pioneer musket is a guess. The firmest figures are the Prussian musket trials, the ranges and rates of fire for the Bess, Charleville, Springfield and Baker, the weights of the Potsdam, Charleville, dragoon musket, Paget, French pistol, 1796 light sabre and cuirassier sword, the mortar shells and ranges, and misfires of 15-20% (Muir, Tactics and the Experience of Battle in the Age of Napoleon, p. 78).

## Sources

Added in the re-audit: (the trial figures are quoted second-hand, not from the original reports) [Prussian trial at 160 yards](https://www.napolun.com/mirror/napoleonistyka.atspace.com/infantry_tactics_2.htm), [measured musket speeds (Cranfield)](https://dspace.lib.cranfield.ac.uk/server/api/core/bitstreams/8d48da01-b4dd-4be7-880b-aeea06d9640c/content), [Riflemen at Waterloo (American Rifleman)](https://www.americanrifleman.org/content/riflemen-at-waterloo/), [Dragoon musket (Musée Wellington)](https://www.museewellington.be/fusil-dragon-1777/), [Fusil modèle 1777](https://fr.wikipedia.org/wiki/Fusil_Mod%C3%A8le_1777), [French pistol An XIII](https://en.wikipedia.org/wiki/Pistolet_mod%C3%A8le_An_XIII), [1796 heavy dragoon carbine](https://www.gunsandammo.com/editorial/british-pattern-1796-heavy-dragoon-carbine/392360), [an original Paget carbine](https://www.tapatalk.com/groups/britishmilitariaforums/paget-carbine-full-description-t15029.html), [cuirassier sword](https://sbg-sword-forum.forums.net/thread/67115/french-xiii-cuirassier-pallasch), [lance figures (forum)](http://theminiaturespage.com/boards/msg.mv?id=535420), [Roblox paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items).

- [NPS: Soldiers stare down the barrel of the Brown Bess](https://www.nps.gov/articles/brown-bess.htm)
- [Wikipedia: Charleville musket](https://en.wikipedia.org/wiki/Charleville_musket) and [Model 1795 Musket](https://en.wikipedia.org/wiki/Model_1795_Musket)
- [Wikipedia: Potsdam musket](https://en.wikipedia.org/wiki/Potsdam_musket)
- [The Tactical Notebook: Rating foreign muskets](https://tacticalnotebook.substack.com/p/rating-foreign-muskets) (the 1810 Prussian test; Scharnhorst 1813)
- [Palouse Wargaming Journal: musketry effectiveness](https://palousewargamingjournal.blogspot.com/2012/12/musketry-effectiveness-on-early_20.html) (misfires, citing Muir)
- [Wikipedia: Baker rifle](https://en.wikipedia.org/wiki/Baker_rifle), [Harpers Ferry Model 1803](https://en.wikipedia.org/wiki/Harpers_Ferry_Model_1803), [Long rifle](https://en.wikipedia.org/wiki/Long_rifle)
- [Military Heritage: Paget carbine](https://www.militaryheritage.com/carbine1.htm); [Wikipedia: Blunderbuss](https://en.wikipedia.org/wiki/Blunderbuss)
- [American Rifleman: sea service pistol](https://www.americanrifleman.org/content/i-have-this-old-gun-british-pattern-1801-sea-service-pistol) and [Model 1816 pistol](https://www.americanrifleman.org/content/this-old-gun-u-s-model-1816-flintlock-pistol)
- [Wikipedia: Pattern 1796 light cavalry sabre](https://en.wikipedia.org/wiki/Pattern_1796_light_cavalry_sabre); [HROARR: cut vs thrust](https://hroarr.com/article/napoleonic-flame-war-cut-vs-thrust/)
- [History of War: Napoleonic lancers](https://www.historyofwar.org/articles/weapons_lancers.html)
- The pieces themselves: docs/arms-models.md in the repo
