# Guns

Jeremy, Dec 24: limber and unlimber on the HUD, round shot or canister, modelled on real 6-pounder horse
artillery; "a crew of 4-5 per, 2-4 on horse around it as carriers and the rest are artillery guards".

- A battery is 20 men and two guns: per gun 5 crew, 2 mounted, 3 guards (`Sim/BatteryDrill`, places in
  studs from the gun). A guard takes a fallen crewman's place first. Fewer than 5 at a gun load slower.
- `formation` is `Limbered` or `Unlimbered`, and changes at the start of the change; `formingTo` (snapshot
  flag `changingFormation`) is set for the 6 s it takes. Limbered it moves and can't fire; unlimbered it
  fires and turns on the spot (12 degrees a second). A move limbers it up first; it stays limbered on arrival.
- Order `Shot` (canister 1, round 0), snapshot flag `canister`. Told canister, guns hold fire beyond
  its reach. A loaded gun takes 5 s to change over. Bots' guns choose by range.
- The guards fire muskets at enemies within musket range.
- Reached by the enemy (Jeremy Dec 24, "what should the riders do?"; my answer, his to change): touching
  or charged, it is a brawl like any other. The 4 riders fight from the saddle with sabres (`BatteryDrill.RIDERS`),
  the 6 guards as foot, the 10 gunners weakly (`brawlCrew`); no gun fires. They never flee by themselves.
  A charging line loses about 8 men and wipes the battery out. With morale off (Jeremy Dec 22, "Troops will stay
  till they're gone") a battery never breaks: it fights to the last man. If morale ever comes back, a broken
  one gallops off with the team and leaves its guns standing until it rallies.
- During and after a brawl the battery's own spot and facing stay at its guns (`BrawlSim`): only the men go.
  A tool is drawn only while its man is at his place with it (`BatteryView`).
- Guns in action refuse to move or follow until told to limber up: "Must limber first" (`Orders.mustLimber`).
  A short move with a facing still turns them where they stand.
- On the road the team pulls limber and gun along like a towed train (`Render/Anim/GunTrain`); it turns at
  `gunTurnDegPerSec`. In action the limber stands behind the gun facing it, so horses and drivers face the
  battle; the guards of both guns stand between them and wait ahead while the trail swings (`GunDrill.guard`).
- HUD: Round Shot (F) and Canister (C) stand where Fire and Charge are for foot; Limber Up / Unlimber is G.
- Numbers: `Balance.artillery`, `roundShot`, `canister`; `lune run tools/guntest` measures them. A gun's
  round shot kills about 1.3 men at any range; canister more, the closer the better (table below). A line that walks right up to a battery alone still beats it: guns need friends beside them.
- Drawn by `Render/BatteryView` (guns, limbers, teams through `Render/Guns` and `Anim/GunDrill`; state in
  `Render/GunState`). The men with a place at a gun walk to it and are then moved by the drill, their
  muskets put by; the guards are ordinary foot. The shot is seen and heard 0.4 s after its event.
- The 50 models and 4 paint pictures are on Jeremy's account, private (`tools/guns/meshids.json`, uploaded once: never
  again). They come in 100 times too big; `Render/Guns` sets each to its size.
- Mortars (`gunType = "mortar"`, `Balance.mortar`): they throw a bomb at 45 degrees at where the target stands, and it
  bursts when it lands (about 3.6 s at 300 studs). Every enemy man within 13 studs can die (60% beside it, 10% at the
  edge, at most 10 a bomb), of any regiment; a regiment that moves off in time is missed. 90 to 380 studs, 22 s to
  load, over anything, but only at an enemy that they or a friendly regiment can see
  (`Visibility.spotted`): the player's pick, else the closest (Jeremy Dec 25). Choosing a target, one only friends see reads
  "Spotted by friendly units" (`MortarMarks` on the player). They have no team: the 10 and 12-inch turn on the spot but never move, and their bar has
  one button, Bombs. A bomb in the air is in `state.bombs`; the `Shell` event tells clients where and when it lands
  (`VfxController.bomb`).
- The small mortar (`royal`) is carried by its crew (Jeremy Dec 25: "make em move"; `GunNames.CARRIED`). It uses the same two
  states: `Limbered` means in their hands. Pick Up and Set Down (G) take 6 s each; on the move it goes 4.1 studs/s
  (`Balance.artillery.carryPace`; foot walk 5.4), can't run and can't fire. It still starts set up forward. Two of its
  crew carry it between them (Jeremy Dec 25: "make it a two man carry"), a third brings the box of shells (`BatteryDrill.Carried`, `tools/guns/drill_royal.py`
  clips `lift`, `carry`, `lower`); if they are attacked on the way they let it down where they are.
- The testing ground's panel also picks the gun for both sides (`Config/GunNames`).

## Guns against mounted men (Dec 25)

Jeremy: "we need to handle artillery hitting horse mounted".

- A horseman is as big a mark as his horse: `Combat.horses` gives it 3 studs before and behind him, for all cavalry and
  for a battery's four drivers. A ball that would have passed the man but meets the horse has half the chance; a bomb is
  measured to the nearest part of the horse. Canister is as before (its balls are counted, not aimed at one man).
- Killed in 60 s by two guns, of 20 horse, before and after: British 6 at 200 studs, from ahead 7.6 and 8.3, from the side
  9.7 and 14.8; mortar at 250, 9.7 and 11.5. A charge at a battery from 115 studs costs what it did (about 8 men).
  Whole battles (camptest, 4): a battery's place kills 53 and 59, a horse regiment's 183 and 164.
- Drawn (`Anim/HorseHit`, clients only): round shot takes the horse's legs away 7 times in 10 and flings the rider on over
  it, else it takes the rider and the horse bolts; a bomb throws both, hardest beside it; canister knocks him back from the gun
  and fells 6 horses in 10. Horses left alive wheel away from the shot. Drivers come off their team horse the same way; it
  lies where it fell, out of the traces, and the next driver takes the other of the pair, which always lives (`Guns.mount`).
- The officer can't be hurt yet: his life points are on Jeremy's list for later.

## Eleven guns, each by its real figures (Dec 25)

Jeremy: "give the bigger cannons their own range and damage instead of firing like 6-pounders, and let bots use guns".

- `Config/GunStats.REAL` holds each piece's yards, canister yards, rounds a minute, shot weight and barrel weight
  (sources in docs/weapon-stats.md). `Sim/Ordnance` turns them into battle numbers by one rule for all, with the scales
  in `Balance.artillery`; `Balance.roundShot`, `canister` and `mortar` stay the base every gun is measured from.
- Reach is 0.6 studs a yard (mortars 0.3), not the muskets' 1.5, or guns would cover the whole map. Canister also reaches
  by its real yards now, thinning out with range. A heavier ball cuts a wider and deeper path; a heavier barrel is slower to
  move and to limber. Loading follows the real rate, softened (`loadByRate`), so a 12-pounder is worth its slowness.
- Men of a standing line of 40 killed in two minutes with the better load (`lune run tools/guntest all <gun>`, 8 runs):

| Gun | 60 | 100 | 150 | 220 | 300 | 400 | 700 | Reach | Canister | Loads |
|---|---|---|---|---|---|---|---|---|---|---|
| British 6 | 38 | 30 | 19 | 19 | 20 | 0 | 0 | 390 | 223 | 15 s |
| French 6 | 37 | 34 | 21 | 20 | 20 | 21 | 0 | 475 | 252 | 15 s |
| British 9 | 38 | 36 | 22 | 23 | 22 | 24 | 0 | 508 | 268 | 15 s |
| French 12 | 36 | 39 | 29 | 19 | 18 | 20 | 0 | 541 | 360 | 23 s |
| Unicorn | 37 | 38 | 29 | 21 | 22 | 22 | 0 | 420 | 331 | 18 s |
| French 12-inch mortar | 7 | 26 | 19 | 18 | 16 | 16 | 0 | 417 | - | 44 s |
| 10-inch mortar | 7 | 21 | 15 | 14 | 12 | 10 | 5 | 760 | - | 44 s |
| 5 1/2-inch mortar | 7 | 20 | 12 | 10 | 7 | 0 | 0 | 352 | - | 22 s |

- Camp: Artillery is the fourth unit type (`unit_artillery`, 10,000 gold, three free battles). Its Weapons tab has one slot,
  the gun: all eleven are free to pick, with five bars and no tiers. `arms.gun` is the item's id (`gun_nine`); `GunNames.of`
  gives the piece. Its men wear the foot uniform.
- A battery takes the field limbered. Mortars have no team, so they start set up forward, on open ground where the middle
  of the field is within 0.8 of its reach (`Ordnance.site`); so do those that come back after a loss.
- Bots: one battery a side when at least three of its line are bots and no player there has guns (`SimpleBots.campRoles`).
  It marches until an enemy in sight is within 0.8 of its reach, unlimbers, and limbers up again after 12 s with nobody to
  shoot at. On the road it keeps 80 studs behind the foremost foot of its side, so it takes no points by itself. Bots pick a light 6-pounder of either side, a 9-pounder or
  the small mortar; it is set down for any enemy in reach that its side can see.
