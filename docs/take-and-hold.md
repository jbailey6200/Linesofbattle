# Take and Hold

Jeremy's second mode (Dec 22, 2026). Standard mode is untouched by it.

**Turn it on:** in the place, set the Workspace attribute `GameMode` to `"TakeAndHold"` before play starts. That also switches the camp on, where players vote for the mode (docs/lobby-design.md). Without it every server and client runs Standard mode on HillField as before.

## Rules

| Rule | Whose |
|---|---|
| The main node is worth 2, each other node 1 | Jeremy |
| Only the difference counts: 4 against 2 gives the leader 2, 3 against 3 gives nobody anything | Jeremy |
| Held = the banner was raised to the top by a regiment that stood there. Then it can march off; the node scores until an enemy takes the banner down | Jeremy |
| One regiment raises a banner in 10 s and lowers an enemy's in 10 s | Jeremy |
| Both sides in the circle: the banner stands still and the node scores for neither | Jeremy |
| A regiment comes back only when every man is down, at a camp or at a held node with no enemy near | Jeremy |
| 250 points to win; 25:00 limit, then more points wins | Jeremy, Dec 22 |
| Points every 4.5 s (Dec 24, tuned to the camp's bots: 24 bot matches averaged 13:48, 8:24 to 23:19, none to the clock); 200 studs clear to come back at a node | not confirmed by Jeremy |
| 20 s to come back | Jeremy, Dec 22 (said for deathmatch) |
| Circle radius 60 studs; up to 3 regiments speed a banner up; horse counts half, guns don't move banners but do contest; a regiment under a quarter of its men can't move one, and (Dec 24) one of fewer than 4 men can't contest either | implementation plan 7.6, 7B.17 |
| A banner left half way goes back to how it was, slowly: 30 s for a whole pole | ours |

Every number is in `src/shared/Config/TakeAndHold.luau`. The rules are `Sim/Objectives.luau`, the computer sides `Sim/HoldPlanner.luau`, the map `Maps/Millfield.luau`, its buildings `Maps/BuildingKit.luau` and `server/Util/MapBuilder.luau`, the server's side `server/Util/HoldMode.luau`.

## How the computer sides play

**Shelved Dec 23.** In the camp the bots are `Sim/SimpleBots` (docs/lobby-design.md, "Loop and bot details"). This section describes the older planner, used only with the camp off.

`Sim/HoldPlanner`, since Dec 22 (Jeremy: "you and the AI didn't work together, didn't make lines you could follow", "they just move erratically around doing whatever"; then "minimum 2 ai regiments move and act together. one can charge while the other fires, etc. but it almost splits the map into zones", "well it could be AI + human"). Each general thinks in **pairs**:

- Nobody goes anywhere alone. The foot is cut into pairs at the start, for good. An all-computer side (3 foot, 1 horse): pair A is two foot side by side, pair B is the third foot with the horse, which covers its flank and takes the charge when the foot has worn a regiment down (`HorsePlan`, which gets the partner from `p.partners`). With no horse the odd foot joins the pair beside it.
- On a player's side his regiment gets the AI foot nearest it at the start as his **partner** (pair A = him + it); pair B is the other AI foot and the horse. The odd foot that rides with the horse is the one nearest the horse at the start.
- Horse in a pair raises a banner nobody is near within 320 studs of its foot's line; otherwise it covers its foot (`HorsePlan` chooses when to charge).
- **The pair list** (Dec 23, `docs/ai-decision-tree.md` Step 2, `HoldPlanner.choose`, numbers in `Balance.ai.tree`). Every second each pair works out its Odds (`Sim/Odds`) and goes down seven lines, top first: (1) its two foot more than 80 studs apart (nearest men): close up, the one nearest the enemy stays and the other forms on it; (2) Swamped: a fighting retreat toward the nearest friendly pair, 40-stud steps walked backwards facing the enemy (at the backwards pace, 0.45), 6 s of fire between steps, 100 studs at most, once a minute, only with friends within 300 and not yet within 150; with none it stands as Behind; it stops once Even or at them; (3) Behind: holds ground where it stands, faces the enemy, fires, no charges, and calls for help; (4) a pair Behind or Swamped within 400 calls, and the nearest free pair (Even or better, not calling, not standing by a node of ours with an enemy within 200 of it, no player leading it) goes to help, at the enemy the caller is fighting; (5) enemy foot within 260: drop any march, face them and fight (it goes in to its Odds' stand-off, 80 studs when Ahead, 120 Even, and halts and fires in range); (6) no enemy near and losing on points: the pair nearest a free node (not ours, no enemy within 200) takes it; (7) otherwise walk toward the nearest enemy pair (two within 100 studs of the same distance: the one with the best Odds for us), taking any node not ours within 150 studs of the way (the one it is going for stays on its way to 300, so it doesn't hop). This replaced the old objective choice (40 s commitment, areas), the break-off of a fight going nowhere, and the step-in of two lines halted out of range.
- **Steadiness** (Dec 23, Jeremy: "they moved so erratically couldn't even tell kinda what they were doing"; `Balance.ai.steady`, `Steady.spec`): a regiment that set off keeps on to its place for 7 s unless something real happens (it is charged, enemy foot comes into musket range, its pair goes on to another line of the list or its line is laid for other regiments, a player leads its pair); a place within 18 studs and 20 degrees of the one it was sent to is the same place (`HoldPlanner.keepsOn`, `urgent`). A pair's band changes only once its Odds are 10% past the edge for 4 s, or at once 30% past it (`steadyBand`). A pair stays on its line at least 6 s unless its band goes Behind or Swamped or an enemy comes near it on the march; closing up goes on to 0.75 of `closeUp`, a fight until the enemy foot is 300 off; a pair that closed up as far as a house lets it counts as closed until they drift 18 studs farther apart, and nobody closes up after a partner that charged. A pair going to help keeps on while its caller calls; a regiment keeps its target 6 s while it can hit it. `on = false` (or `HOLD_TUNE="ai.steady.on=false"`) brings back the churn. `tree.takeLevel = 1`: line 6 also when level on points (not only behind), so a quiet pair goes for a free node.
- **Horse commitment** (Dec 23 Studio watch: AI horse faced a new way every few seconds; `Balance.ai.horse` guardDead..watchSquare, `HorseSteady.spec`): its waiting place is figured from where its partner was sent (its march's end, or `lead` 150 studs along the way) and the way it was told to face, not from the planner's slots and the enemy's every step; the place it has is kept while it is a fair place (within 170 of its partner, not out in front, not fallen 40 behind a partner gone forward, not under muskets with a clearly safer place to go) and it keeps to its side unless our other foot stands there. A standing horse turns only to an enemy within 200 studs over 60 degrees off its front. A ride at prey is carried on 8 s unless the prey squares, is gone or out of sight, or the horse is blown; prey that squares is watched from where it reined in (20 s, square trap) instead of a turn straight round. It rides out of a fight straight to its waiting place when that lies away from the fight. A partner back from the camp takes it back only within 200 studs of the foot it guards. Real threats (charged, enemy horse after its partner, a new partner) cut the 7 s commitment (`HoldPlanner.urgent`). 48 matches before and after, a horse a minute: move orders 4.70 and 3.94, to a new place 3.53 from 4.53, reversals 1.92 and 1.60, turns of the front 3.20 and 2.77; standing 39% and 44%; charges 16.5 and 19.4 a match (horse 8.2 and 11.5), musket fire 59% and 55% of deaths, 20:04 and 19:25, south won 26 and 29.
- Horse on its own still picks nodes by worth (`review`, `score`); horse in a pair follows `HorsePlan`.
- What each pair is doing is in `p.brigades` (`step`, `why`, below); `p.bands[id]` is each regiment's pair's band and `p.pairTarget[id]` the pair's shared target (the one most of them fire at, else the nearest enemy in musket reach), for `AIPolicy` and `HorsePlan`.
- A pair is a small line of battle: side by side, facing one way. It forms up out of musket range, goes in together, and halts and fires together; one that gets ahead waits, one that is behind may run. In a fight one that can fire stays put while the other steps up into range; horse in a pair rides at the regiment its foot has thinned.
- The last of a pair still standing (no player with it, no horse beside it) goes to the other pair until its partner is back. A regiment that comes back walks to the nearer end of its pair's line, stopping to fire if an enemy is in range on the way.
- **The player and his partner** ("With you as the partner", Dec 23). He leads. His AI partner stands on his open side (the side it is on, unless another friend stands there), 15 studs off, facing his way, beside where he is going (or where he stands); a second AI regiment in his pair takes his other side. It uses his pair's Odds, fires at what he fires at (`p.pairTarget`), charges with him when its Odds are Even or better (foot in reach, never a square or horse), and falls back when he does. At the start it waits for him up to 30 s of the battle or until he moves off (15 studs, or a march order). When he is farther than 150 studs from it, it stands and waits up to 20 s, then comes to him (phase `"follow"`). His place (`MyPlace`) is beside his partner on its side toward him: never out at the pair's objective (round 2 put it 440 studs ahead). Beyond 700 studs he has left the fight: his partner joins the other pair. They walk unless he runs. The pair's objective is a node he is at or heading for (within 120 studs).
- With his partner down he has a place in the line of the nearest pair while he is within 150 studs of it (400 to leave it).
- Horse works with one foot partner (`HorsePlan`, Dec 22): close off its open flank, 30 to 100 studs back, never out on its own; it strikes only in its partner's fight (an enemy within 200 studs of the partner, or coming at it), and runs ahead only to its partner's node when no enemy foot is there. The caller names the partner in `planner.partners[horseId] = footId` and may give `planner.roles[id] = "fire" / "move" / "charge"` (on `"move"` the horse only meets what comes at its partner); without them it takes the nearest of its own foot. Enemy horse it meets only when that is after our foot (with 0.8 of its men or more), or at its post with 1.4 times its men; never with a handful or blown.

`planner.brigades` (`AIService.planners()` on the server) is the plan as a plain table, for a client that wants to show it. Each entry is a pair (or a horse regiment's own group). Only a player's own place goes to clients (`MyPlace`, below).

| Field | Value |
|---|---|
| `id`, `kind` | `"foot"` (a pair, ids 1, 2, ...) or `"horse"` (100 + the regiment's id) |
| `members` | the regiments in the line now, left to right, a player's too |
| `partners` | the whole pair: `members`, its horse, and those of it that are down |
| `roles` | regiment id to what it does now: `"fire"` (foot standing; it fires at anything in range), `"move"`, `"charge"`, `"cover"` (horse standing off its partner's flank), `"down"` |
| `partnerOf` | horse: the id of the foot pair it rides with, nil on its own |
| `waitingFor` | a player's regiment the pair stands and waits for, else nil |
| `objective` | `{ kind = "take" / "defend" / "cover", node = id or nil, x, z }`, nil when all are down |
| `phase` | `"march"`, `"form"`, `"attack"`, `"fight"`, `"hold"`, `"follow"` (going with its player), `"stand"` (holding ground), `"retreat"` |
| `odds`, `band` | its Odds (our power / theirs; `math.huge` with no enemy near) and band: `"Ahead"`, `"Even"`, `"Behind"`, `"Swamped"` |
| `step`, `why` | the line of the pair list it is on, 1 to 7 (0: its player leads it), and in words: `"fighting the 4th"`, `"retreating to the 5th"`, `"going to help the 5th"`, `"taking the windmill"` |
| `doing` | the same as `{ key, who }`: a key of `HoldPlanner.WORDS` / `Strings.Hold.Doing` and the name in it |
| `helping`, `calling`, `retreating` | the pair it is going to help (id, else nil); Behind or Swamped and calling for help; on a fighting retreat |
| `line` | the line's middle and facing: `{ x, z, facing }` (the tree's line is `step`, since `line` was taken) |
| `slots` | regiment id to its place, `{ x, z, facing }`; a player's regiment in the pair has one too |

## What the client gets

Workspace attributes, twice a second, only in this mode:

| Attribute | Value |
|---|---|
| `Points1`, `Points2`, `PointsToWin` | the score |
| `Worth1`, `Worth2` | what each side's nodes are worth right now; the leader gets the difference every `tickSeconds` |
| `Node<id>` | `"holder,banner,up,rate,contested,open"` |

- `holder` 0, 1 or 2: whose node it is (what scores).
- `banner` 0, 1 or 2: whose cloth is on the pole. It differs from `holder` while a first banner is still going up.
- `up` 0 to 1: how high it hangs.
- `rate`: change of `up` per second, negative on the way down, 0 when still.
- `contested` 1: both sides are in the circle.
- `open` 1: a regiment of the holder could come back here now.

Names, places and which node is the main one: `Maps.Current.NODES` (id 1 to 5). At the end `MatchReason` can also be `"points"`.

`MyPlace` (unreliable, server to one player), about 3 times a second in the Battle: `(x, z, facing, node, kind, band, words)`, his regiment's place beside his partner.

- `x`, `z`: from the map origin, as in snapshots (add `originX`, `originZ` from `BattleStart`). `facing` in radians.
- `node`: his brigade's objective, 0 for none; `kind` `"take"`, `"defend"`, `"cover"`, `"attack"` or `""`.
- `band`, `words`: his own pair's band and a short line of what it is doing (`HoldPlanner.pairWords`, `Strings.Hold.PairLine`): "With the 3rd: Even, firing on the 4th". `""` when he is a guest in another pair's line. The client shows `words` in one small line under the stamina bar (`BrassHud.pairLine`, `BrassLayout.pair`, at least 13 px high), hidden with no pair.
- When he no longer has a place (his regiment is down, out of every brigade, or the Battle is over): one `false`, then nothing until he has one again. The client also drops a place it hasn't heard of for 2 s, in case that `false` was lost.

Testing only (`UIConfig.AI_PLAN_LINE`, off): `HoldController` draws it (`Render/PlaceLine`, `PlaceLine.spec`): a pipeclay strip (Neon, 3 studs wide since Dec 23: 1 stud was about 2 px from the eagle's view; 0.3 transparent off his place, half a stud off the grass) as wide as his regiment, with 5-stud ticks at the ends pointing the way to face, outlined by a `Highlight` drawn on top of everything (`AlwaysOnTop`) so it shows through musket smoke from the eagle's view and on the ground, and a small "Your place" label over its middle (a `BillboardGui`, always on top; `Strings.Hold.YourPlace`). It fades out while he stands within 6 studs of it facing within 30 degrees of its way, and is gone when he has no place, his regiment is down, or it isn't the Battle. The objective's badge, in the row and over its pole, gets a thin gold ring.

## Hooking it up (client and OfficerService)

Done Dec 22: `Controllers/HoldController` reads the attributes, `Render/NodeBanners` hangs the cloths, `UI/HoldModel` has the words and places (`HoldModel.spec`), `UI/HoldHud` shows them. The respawn panel always shows the camp and all five nodes in the same places; the ones that can't be picked are dimmed.

1. **The map.** Replace `require(...Maps.HillField)` by `require(...Maps.Current)` in `RegimentView`, `Horses`, `LabelController`, `SoldierRenderer`, `VfxController` and `OfficerService`. Same interface; in Standard mode it is HillField. `RegimentView` should also give `Steer.world` the map's grid (`Current.grid and Current.grid()`), so shown men walk round houses the way the Sim's do.
2. **The banners.** Each node has a part `Workspace.Village.Node<id>.Flagpole<id>`, standing at the node's centre. The client hangs one cloth on it in the colour of `banner` (none at 0), its middle at `ground + BANNER_LOW + (BANNER_HIGH - BANNER_LOW) * up` (both in BuildingKit, 7 and 29 studs). Between updates carry on with `up + rate * seconds since the update`, clamped to 0..1, so it glides. When `banner` changes, swap the cloth: that only happens at the bottom.
3. **The HUD.** Mock-ups were made for PC and phone: the score on the ribbons instead of the men left, a row of five node badges that fill from below with `up`, an arrow while one moves, crossed lines while it is contested, a marker over each pole, and the nodes on the compass map.
4. **Where to come back.** While the player's regiment is down (`RegimentBack<id>`), show the camp and the nodes his side holds; those with `open` 1 can be picked. Send `Remotes.event("RespawnAt"):FireServer(nodeId)`, 0 for a camp. Without a choice, or if the node is no longer open, the server takes the open node nearest the fighting, else a camp. The choice counts once.
5. **The results.** `MatchReason` `"points"`: "won on points".

A player gets regiments in the order 1, 2, 3...; odd ids are side 1. With the camp off a side has 3 regiments of foot and 1 of horse (`roster`); the computer plays the rest. In the camp it is 5 regiments: up to 4 players' own types, the rest line bots (`LobbyRules.roster`).

## Buildings

`MapBuilder` builds each building from plain parts, or, if `ServerStorage.Buildings` (`src/server-storage/Buildings/`) has a model named `<kind><look>` or `<kind>` (`house2`, `church`), puts that in its place. Such a model faces +z, is anchored and script-free, fits the footprint in `Millfield.BUILDINGS`, and has its pivot on the ground in the middle.

## Ground, trees and plants

Millfield is light rolling country (Jeremy, Dec 22: the first version was "too flat"; then "light rolling hills"). Long swells run over the whole field and through the village; the windmill stands on the highest rise (16 studs at its flagpole, 22 at the mill), the church on the next, three lower hills flank the farms, and a low ridge hides each side's camps. Nothing is steeper than 11 degrees and 1% of the ground is over 10, where men climb at 0.8 of their speed, so the hills give height and cover from sight far more than they slow a march.

`Millfield.TREES` has three looks of tree (oak, apple or thorn, elm): woods with ragged edges, copses, trees in the hedgerows, the farm's orchard. Men walk round the trunks. `Millfield.FOLIAGE` is for the eye only (bush, fern, grass, flowers, rock): nothing bumps into it and the battle never reads it. `MapBuilder.plants` builds both from plain parts, or from models where `ServerStorage.Foliage` has them: `tree1`, `tree2`, `tree3` for the three looks, and `bush1`, `bush2`, ... `fern1`, `grass1`, `flowers1`, `rock1` (any number of each, picked by place). Such a model stands on its pivot, is script-free and is the size of the part-built one at scale 1 (an oak about 24 studs high, a bush 6 wide); the map's `s` scales it.

Free packs chosen for those models, both published by Roblox in the Creator Store and not in the repo yet: Synty Nature Pack 6933438443 (Roblox: "completely free to use in anything you want to create on Roblox") and Forest Pack 6432306802. They need fetching into `src/server-storage/Foliage/` and a row each in docs/licenses.md when they are.

## Checks

- `lune run tests/run`: `Objectives.spec`, `Millfield.spec`.
- `lune run tools/holdtest [seeds] [foot] [horse] [points]`: whole computer matches. The last 96, on the rolling ground with its new trees, to 260 points: average 15:08 (middle 14:50, from 6:50 to 25:00), south won 45 and north 51, 2 went to the clock; the loser ended on 105 on average; 19.1 banners raised a match. To 240 points the same matches averaged 14:09. Jeremy then set 250 points, which lies between the two (not run on its own). With another roster the points to win need tuning again.
- The brigades, Dec 22, 32 matches to 250 points before and after: average 17:33 and 17:40, south won 15 and 19, 48% of the men killed by musket fire both times. A regiment got 2.46 and then 1.35 move orders a minute, was turned back 0.57 and 0.15 times, changed its objective 0.65 and 0.33 times. Foot over 140 studs from any other of its side: 69% and 23% of the time; volleys fired side by side in line: 6% and 44%. 3 and 6 matches went to the clock. Holdtest prints these.
- Studio check, Dec 22, on the flat ground before the hills (local build, PC and the iPhone 14 emulator; pictures in `docs/pics/take-and-hold/`): the village stands on the ground, banners glide (3 s sampled: no jumps back, largest step 0.08 studs a frame) in the right colour, badges, arrows, crosses, the words under the ribbons, the line about my node, far-pole badges and the map marks all show. 0 men inside a footprint over 20 s of sampling. Coming back: the panel replaces the plates, dimmed cards don't react, a picked open node (the windmill) brought the regiment back at it, the camp too, and the plates came back. On the phone the panel covered the thumbstick and jump button: fixed, it keeps to the plates' lane. Frame time with the camera over the village: PC 17.1 ms average (vsync-capped at 60), p99 23 ms; iPhone 14 emulator 18.8 ms, p99 32 ms (the emulator runs on the PC's GPU, so this is not a phone's number). No script errors in either mode.
- Second Studio check, Dec 22, with the hills (6f80f59; pictures `hills-*.jpg`): buildings, walls, posts, hedges, poles, 286 trees and 846 plants all stand on the slopes (0 floating, 0 sunk by script). Men's feet within -0.1 to +0.4 studs of the ground on slopes, horses within -0.4 to +0.7; fallen men lie on it; shot trails stay above it. The officer walked 265 studs over the hills with no snap-back. Coming back more than 60 studs away puts him behind his regiment, on the ground, camera with him (node, camp and Standard mode checked). Render time over the village, PC: CPU 12.6 ms, GPU 7.0 ms, 2,228 draw calls; iPhone 14 emulator: about 12.5 ms CPU, 6.6 ms GPU. The plants cost nothing that can be told from the noise (alternating with and without, emulator: 12.49 against 12.64 ms CPU). Parts: village 1,667, trees 1,224, plants 1,728. No script errors in either mode.
- The horse with a partner, Dec 22, 48 matches before and after (holdtest and cavmatch, seeds 1-48): horse alive and over 200 studs from every friend 8.2% and 18.6% of the time, over 160 from every foot regiment's middle 18% and 23% (the rest of that is node runs; with node runs only to the pair's node it was 1.1%, but matches ran 20:06 with 12 to the clock); horse on horse fights 2.8 and 2.2 a match, men lost in them 53 and 41, ended with one wiped out 1.5 and 0.3; horse charges 8.8 and 8.3 a match, all charges 0.99 and 0.97 a minute; banners raised 5.5 and 10.4; average 16:43 and 17:57; south won 18 and 25; musket fire's share of deaths 54% and 58%.
- The pair list, Dec 23, 48 matches (holdtest seeds 1-48, 3 foot 1 horse, 250 points) before and after: average 19:25 and 19:10 (middle 20:00 and 18:35), 12 and 11 to the clock; south won 20 and 28 (north 27 and 20); charges 13.8 and 19.1 a match (one every 85 and 60 s); musket fire's share of deaths 60% and 50%; moves ordered a regiment a minute 2.48 and 4.26, turned back 0.40 and 1.08; volleys side by side in line 45% and 53%. Pair time on each line: 1 close up 16%, 2 retreat under 1%, 3 hold 15%, 4 help 1%, 5 fight 57%, 6 free node 1%, 7 walk on 9%; Ahead 35%, Even 46%, Behind 13%, Swamped 6%; 2.6 fighting retreats a match; 76.7 calls for help a match (the band flickers across 0.75), 13.6 answered. Charge rules and stand-offs by band are AIPolicy's (feature/ai-tree-foot), still to merge.
- Steadiness, Dec 23, 48 matches (holdtest seeds 1-48, 250 points), the same code with `ai.steady.on` false and true, then with `tree.takeLevel` 1 (shipped). A foot regiment a minute: move orders 2.69, 1.32, 1.48; moves to a new place (over 20 studs from the last) 1.94, 1.04, 1.21; reversals (marching over 90 degrees round within 10 s) 0.87, 0.44, 0.43; settled turns of the front over 45 degrees 1.18, 0.72, 0.88; target switches 1.18, 0.96, 0.87; formation changes 1.83, 1.46, 1.48 (into square 0.29, 0.29, 0.31; the rest is the march's own column through gaps, `Movement.autoColumn`); marching 24%, 20%, 19% of the time. A pair a minute: band flips 4.22, 1.00, 1.16; step changes 4.70, 0.99, 1.16 (within 5 s of the last 2.40, 0.20, 0.20; the close-up loop round a house, 1>5>1 every 10 s, was 2.3 of them). Calls for help 68, 17, 17 a match. Length 19:12, 20:07, 17:13 (middle 17:50, 20:25, 15:50; 7, 10, 7 to the clock); charges 18.8, 18.3, 16.4 a match (one every 61, 66, 63 s); musket fire 54%, 57%, 60% of deaths; south won 22, 23, 26 of 48. Round 2 (feature/feel-2, before the tree), same measure: 0.94 moves to a new place, 0.67 reversals, 0.68 turns, 1.51 formation changes a minute, 19:25 average.
- Marching through villages, Dec 23, 48 matches (holdtest seeds 1-48, 250 points), before and after: an auto-column stays in column while another gap lies within `paths.stretchAhead` (80) studs along the rest of its path and opens into line once; halted on the way it stays a column `paths.autoColumnStand` (6) s, and the AI no longer gives an auto-column a 6 s formation order (`deploy`); an attack laid afresh turns its side of the enemy at most `ai.steady.approachSwing` (45) degrees (the loop round a house: the detour moved the pair's middle, the line was laid round the enemy from there, and the new place sent the regiment back round). A foot regiment a minute: formation changes 1.47, 1.32 (back to the one it had within 30 s 0.91, 0.75); reversals 0.46, 0.36; move orders 1.74, 1.54. Loops (front round over 270 degrees in 30 s on the march, ending within 40 studs of where it began) 84, 47 in 48 matches (walking under 70 studs: 29, 14; most of the rest are generals turning a regiment back). Length 20:04, 19:44; charges 16.5, 17.2 a match; musket fire 59%, 58%; south won 26, 29.
- When a regiment comes back more than 60 studs from its officer, he is moved behind it (both modes).
- Not measured on a real phone yet: how the trees (about 1,280 parts) and plants (about 1,670) run on a phone.
- The 250 points were tuned for 4 v 4 with the shelved planner. In 5 v 5 with `SimpleBots`, 12 computer matches on Dec 24 ran 10:42 to 25:00, average about 19 minutes; Jeremy's aim is about 15.

## Rivercross, and more than one map

`Maps/Rivercross` (Jeremy, Dec 24): a river across the middle with four crossings. The stone bridge and the broad ford are the primary nodes, a hamlet on each bank a secondary one; a plank bridge and a narrow ford near the edges hold no node. The river is `river` cells (nobody crosses), the fords `ford` (half speed), the bridges `bridge`. `Rivercross.ground` is the bed the terrain is built from, `height` what men stand on (a bridge's roadway); `BARRIERS` are unseen walls that keep officers out of deep water. Picture: `docs/pics/maps/rivercross.png`.

What both maps share is in `Maps/MapTools`. The camp votes for a mode on a map (`Config/Lobby.choices`). When the vote closes, `MapService.use` changes `Maps/Current`, builds the new ground and sets the workspace attribute `BattleMap`, which clients follow. Read `Current.NODES` and the rest when needed, or work them out again in `Current.changed`.

Bots, 20 matches (`CAMP_MAP=Rivercross lune run tools/camptest`): 10 wins each side, about 15 minutes, but 12 of the 20 losers scored under 25 points: whoever takes both large crossings runs away with it.

## Ridge, Pinewood, Frozen Lake

Jeremy approved the sketches (`docs/pics/maps`) on Dec 24. The Ridge is line infantry's: one long hill, its three nodes on the crest. Pinewood is light infantry's: lanes a line fits, woods and footpaths between them. The Frozen Lake is cavalry's: open snow, the ice slow (`ford` cells) and bare. A map's `THEME` holds its ground colours and its light; the client puts the light on when he takes the field, for the camp has its own. Tree looks 4 to 8 (firs, autumn oaks, a bare tree) are always built from parts.

## Fresh men at camp, and spawn protection

Jeremy, Dec 25: "Might should implement that in multiplayer matches", then "It should be a number of men spawned back per x seconds. Much cleaner", then "maybe there's a wider circular border around all camps that enemies can't walk or shoot thru. Gives an error 'spawn protection' so they can go back and refill at a standard rate". (Until then a regiment under half its men was filled up at once after standing at its camp for 15 s, and could be shot there.)

**Fresh men** (`Respawn.REFILL`): 2 men of 40, or 1 of 20, join a regiment every 3 s while its middle is inside the circle of one of its own camps, so an almost empty one is whole in about a minute. Any missing men count, not only under half, and it may march. Not while charging or hand to hand. They come up from 10 studs behind. The two fixed mortars can't walk back.

**The circle** (`Sim/SpawnZone`, 110 studs round every camp, `state.spawnZone`):

- No enemy gets in: the circle is solid ground on his side's grid, so marches go round it; an order into it ends 15 studs outside; whoever is pushed in is set back out, man by man in a fight. Unseen walls stop his officer.
- A regiment with its middle inside its own circle is `sheltered`: nobody can shoot, bomb or charge it, and it can't shoot out either. A charge at one that gets home stops. Charging out ends the shelter at once.
- No aimed fire crosses a circle. Bombs and shells fly over it.
- 110 keeps clear of every point's own circle on every map and in every campaign battle (the nearest is the lodge of The Rearguard, by 5 studs; tests/SpawnZone checks it).
- A mortar that can't move sets up outside it (`Ordnance.site`), or it could never fire.
- The clients read the circles from the workspace attribute `SpawnZone` ("110;side,x,z;..."): dashes on the grass in the side's colour (Render/CampRings), and "Spawn protection: ..." when an order goes into an enemy's circle, a target is in one, or the player's own men can't fire from theirs.

The men lost stay lost: each death has already come off the side's limit in a deathmatch. Bots under 30% of their men with no enemy within 130 studs go back (`Balance.bots.refill`) and stay until they have 90%; they leave sheltered enemies alone. The player is told (UI/FreshMen) when he falls under half, when men begin to join and when he is whole; `RegimentFresh<id>` is true while they join.

Measured, whole bot battles over the five maps (`tools/camptest`; `CAMP_ZONE`, `CAMP_REFILL`, `CAMP_SIT`, `CAMP_YOYO`):

| | Battles | Length | Wins | Lost a side |
|---|---|---|---|---|
| Take and Hold | 15 | 14.7 min | 8-7 | 280 |
| Deathmatch | 10 | 15.0 min | 6-4 | 215 |

Before any of this they took 16.3 and 14.8 minutes. A line regiment that goes back under half every time killed 77 and lost 76 a battle, against 80 and 104 for an ordinary bot in its place.
In a deathmatch a side in the lead could sit in its circles until the clock ran out. Since Dec 26 a regiment that has stood whole in its circle for 45 s (`SpawnZone.LINGER`, deathmatch only) is not sheltered again until it has left it; its player is told (`RegimentLapsed<id>`). In Take and Hold sitting there loses the places, so nothing changes.

## The river

Only Rivercross has deep water. Marches go by path and never enter it. Since Dec 26 nothing else does either (Sim/Water): a charge with the river in between is refused ("The river is in the way"), a charge or a pursuit that comes to the bank pulls up, a rout runs for the nearest crossing, men fighting hand to hand stay on the bank (in the Sim and as drawn), and a line whose spots lie in the water stands along the bank. Bots with the river between them and an enemy march round by a crossing.

`lune run tools/wet [bridge | rearguard | hold | standard] [battles] [first seed]` plays whole battles on Rivercross and counts anybody in the water. It should print no kinds (once in 17 battles: one gunner, for one tick).
