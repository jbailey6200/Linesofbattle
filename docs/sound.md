# Sound and music

Every sound is a named slot in `src/client/Sound/SoundBank.luau`, every tune a line in `src/client/Sound/MusicBank.luau`. To replace one, change its number; several ids take turns at random. An empty list is silent and safe. Each clip has its row in `docs/licenses.md`.

**Nobody has listened to these clips yet.** They were chosen from the store by title and description. All load in Studio (2026-12-25), and each was measured there with `tools/soundcheck.luau`.

**Volume:** a slot says how loud it plays (`loud`; a volley near by is 250, a gun 450, a click 80), `src/client/Sound/Loudness.luau` how loud each clip was recorded, and the player works out the rest, so a slot's clips come out even. For a new clip, run the check and add its line.

Take new clips from APM Music and Pro Sound Effects (search the store by those creators): Roblox licenses them for every game. A clip from another player needs his permission for "lines", or Studio refuses to save the place. Only the two musket shots and the marching feet are such clips: free in the Creator Store for every game, but nothing says who recorded them.

**To take their place, once somebody can listen** (Pro Sound Effects, found 2026-12-26; not heard, not measured): "Pistol Single Shots" 4 to 17, single shots of about 3 s each (9117400413, 9117400597, 9117400666, 9117400892, 9117400889, 9117400967, 9117401200, 9117401411, 9117401258, 9117401421), slowed to about 0.75 for a musket and as they are for a pistol; "12 Gauge Shotgun" 101 and 102 (9112912936, 9112912379); "Gun Retort, Distant" 1 to 3 (9114725082, 9114725318, 9114725314) for musketMid and musketFar. `tools/soundcheck.luau` measures them with the rest. Neither library has marching feet: if that clip has to go, empty its `ids` and the drum plays alone.

## How it works

- `SoundPlayer`: 28 sounds at once (14 on a touch device), each with its own limit, shortest gap and reach. A more important sound takes the place of a less important one. A `cut` clip is faded out after its `seconds`. An unknown name, an empty slot or a clip that won't load is silent; clips that won't load are named once in the output.
- Volume: SoundGroups "Battle", "Music" and "Buttons" follow the player's settings of those names (Battle: Sound); 0 is mute.
- From the overhead view, the player hears from 70 studs over the field, not from up at the camera.
- `SoundRules`, `MusicRules`: how many, how often, which. Tested in `tests/Sound.spec.luau`.
- `BattleSound`: the hooks. `UiSound.play(name)`: buttons and panels.
- **Every button clicks by itself** (`UiSound.watch`); one that plays its own sound keeps only that. New buttons need no code.

## Music

| Mood | When | What |
|---|---|---|
| camp | in camp, or watching | fiddle, whistle and folk tunes, 8 to 20 s apart |
| muster | deploying | fife and drum |
| battle | you have a regiment on the field | quiet marches and tension, from 12 s in, 20 to 45 s apart |
| closing | the last minute | two urgent pieces |
| dawn, none, stand, triumph | a campaign scene (`music` of a shot) | quiet before the battle; silence; the few in their way; a win. `sceneDrums` runs under a scene as loud as the shot's `drums` |
| victory, defeat | after the fanfare or the sting, for 50 s, on into camp | British Grenadiers or Rule Britannia; a slow piece with a bugle |

A change of mood fades the old tune out. While a marching regiment's drum is heard close by, the music drops to a third. With the setting at 0, no music is loaded.

## Every sound

| Slot | Plays when |
|---|---|
| musketNear / Mid / Far | a volley: 1 crack for one aimed shot, up to 6 for a full line (4 on a phone); by distance: under 150, 400, beyond |
| pistolNear | riders' pistols, under 150 studs (beyond: musketMid) |
| cannonNear / Mid / Far | a gun fires round shot |
| canister, mortar | a gun fires canister; a mortar throws its bomb |
| bombBurst, debris | the bomb bursts, and earth comes down |
| shotDirt | a round shot strikes the ground, at its graze and after its skip |
| ballWhiz, ballDirt | a ball passes within 6 studs of the camera; a miss strikes the ground close by |
| reload | a regiment within 60 studs is loading: a quiet click now and then |
| gunLoad, gunRam | a gun's crew within 130 studs, 4 to 8 s after its shot |
| limber, gunWheels | a battery limbers up or unlimbers; loop at the nearest moving guns |
| marchDrum, marchFeet | loops at the nearest marching foot, within 160 studs |
| hoofWalk / Trot / Gallop, hoofBeat | loops at the nearest moving horse, by its speed, with single steps over them |
| horseFall, horseCry | a rider or his horse goes down |
| steel, thrust, butt, shout | a blow lands in a fight within 170 studs: uneven, more often with more men |
| fall, cry | about one in three of the men who fall near you; about one in seven cries out |
| chargeFoot, chargeHorse, unsheath | foot or horse is ordered to charge; the officer's sword |
| impact | a charge strikes home (with dust, and a shake when near) |
| callDrum, callBugle | your order to halt, follow, change formation or set stakes: drum for foot and guns, bugle for cavalry and light infantry |
| killTick | with each kill skull |
| attack, fallen | a campaign battle: an attack has set out (a drum roll); the enemy holds one of your places (a quick bugle) |
| countdown | each of the last 5 seconds: before the march out, of deployment, of the battle |
| battleStart, respawn | the battle begins; your regiment is back on the field |
| victory (with cheer), defeat | the result, for a player who fought, and of a campaign battle |
| stake | light infantry's stakes go in: four knocks |
| flagUp, flagDown | at a point's pole, as its banner starts to move |
| pointTaken, pointLost | your banner reaches the top; your banner comes off the pole |
| wind; campAir, campFire | loops: on the field; in camp |
| campWork, horseSnort | in camp, every 12 to 32 s, somewhere past the fire |
| uiClick | any button without a sound of its own |
| uiConfirm, uiDeny, uiCoin, uiReward, uiStar, uiOpen, uiClose | `UiSound.play("click")` and so on, from the panels |
| uiRank, uiCrate | a promotion on the results card; a pack is opened |
| uiNote, uiOrder | a short message comes up; a small order in battle (pace, fire at will) |

Not done: a real horse's neigh and a real troop at the gallop (neither library has one: a donkey's steps and pitched-up grunts stand in), spoken orders, vibration.

## Effects that come with them

- Charge: brown dust along the clash (8 puffs, 4 on a phone) and a camera shake of up to 0.4 studs for half a second within 130 studs. Off with the Shake setting, and with Roblox's reduced motion.
- Hoof dust from a trot up, within 180 studs; a puff of dust and a few sparks with blows that are heard.
- Smoke setting off: 40% of the smoke, gone in under half the time.
- Particles born per second are capped: 700, or 200 on a phone (`src/client/Render/VfxRules.luau`). The banks of smoke have their own pool of 40.
- SideColors setting on: the red side's banners at the points are orange.
