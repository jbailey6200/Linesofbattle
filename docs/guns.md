# Guns

Jeremy, Dec 24: limber and unlimber on the HUD, round shot or canister, modelled on real 6-pounder horse
artillery; "a crew of 4-5 per, 2-4 on horse around it as carriers and the rest are artillery guards".

- A battery is 20 men and two guns: per gun 5 crew, 2 mounted, 3 guards (`Sim/BatteryDrill`, places in
  studs from the gun). A guard takes a fallen crewman's place first. Fewer than 5 at a gun load slower.
- `formation` is `Limbered` or `Unlimbered`, and changes at the start of the change; `formingTo` (snapshot
  flag `changingFormation`) is set for the 6 s it takes. Limbered it moves and can't fire; unlimbered it
  fires and turns on the spot (12 degrees a second). A move limbers it up first; it stays limbered on arrival.
- Order `Shot` (canister 1, round 0), snapshot flag `canister`. Told canister, guns hold fire beyond 120
  studs. A loaded gun takes 5 s to change over. Bots' guns choose by range.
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
  round shot kills about 1.3 men at any range; canister about 3.5 at 30 studs, 2.6 at 60, 1.7 at 90 and
  1.1 at 115. A line that walks right up to a battery alone still beats it: guns need friends beside them.
- Drawn by `Render/BatteryView` (guns, limbers, teams through `Render/Guns` and `Anim/GunDrill`; state in
  `Render/GunState`). The men with a place at a gun walk to it and are then moved by the drill, their
  muskets put by; the guards are ordinary foot. The shot is seen and heard 0.4 s after its event.
- The 50 models and 4 paint pictures are on Jeremy's account, private (`tools/guns/meshids.json`, uploaded once: never
  again). They come in 100 times too big; `Render/Guns` sets each to its size.
- Mortars (`gunType = "mortar"`, `Balance.mortar`): they throw a bomb at 45 degrees at where the target stands, and it
  bursts when it lands (about 3.6 s at 300 studs). Every enemy man within 13 studs can die (60% beside it, 10% at the
  edge, at most 10 a bomb), of any regiment; a regiment that moves off in time is missed. 90 to 380 studs, 22 s to
  load, no line of sight needed. They have no team: they turn on the spot but never limber or move, and their bar has
  one button, Bombs. A bomb in the air is in `state.bombs`; the `Shell` event tells clients where and when it lands
  (`VfxController.bomb`).
- The testing ground's panel picks the gun for both sides (`Config/GunNames`).
- Not yet: guns in the camp's choice of unit, bots with guns, own rules for the bigger cannons (they fire as 6-pounders).
