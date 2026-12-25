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
- HUD: Round Shot (F) and Canister (C) stand where Fire and Charge are for foot; Limber Up / Unlimber is G.
- Numbers: `Balance.artillery`, `roundShot`, `canister`; `lune run tools/guntest` measures them. A gun's
  round shot kills about 1.3 men at any range; canister about 3.5 at 30 studs, 2.6 at 60, 1.7 at 90 and
  1.1 at 115. A line that walks right up to a battery alone still beats it: guns need friends beside them.
- Drawn by `Render/BatteryView` (guns, limbers, teams through `Render/Guns` and `Anim/GunDrill`; state in
  `Render/GunState`). The men with a place at a gun walk to it and are then moved by the drill, their
  muskets put by; the guards are ordinary foot. The shot is seen and heard 0.4 s after its event.
- Not yet: the gun meshes' ids (`Config/GunKit`, until the upload is approved only horses, harness and men
  show), a choice of gun, guns in the camp's choice of unit, bots with guns.
