# Take and Hold

Jeremy's second mode (Dec 22, 2026). Standard mode is untouched by it.

**Turn it on:** in the place, set the Workspace attribute `GameMode` to `"TakeAndHold"` before play starts. Without it every server and client runs Standard mode on HillField as before.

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
| Points every 5 s; 200 studs clear to come back at a node; 20 s to come back | proposed |
| Circle radius 60 studs; up to 3 regiments speed a banner up; horse counts half, guns don't move banners but do contest; a regiment under a quarter of its men can't move one | implementation plan 7.6, 7B.17 |
| A banner left half way goes back to how it was, slowly: 30 s for a whole pole | ours |

Every number is in `src/shared/Config/TakeAndHold.luau`. The rules are `Sim/Objectives.luau`, the computer sides `Sim/HoldPlanner.luau`, the map `Maps/Millfield.luau`, its buildings `Maps/BuildingKit.luau` and `server/Util/MapBuilder.luau`, the server's side `server/Util/HoldMode.luau`.

## How the computer sides play

`Sim/HoldPlanner`, since Dec 22 (Jeremy: "you and the AI didn't work together, didn't make lines you could follow", "they just move erratically around doing whatever"). Each general thinks in brigades:

- The foot is one brigade (three regiments; a bigger side has more, on different nodes). Each horse regiment is a group of its own.
- A group has one objective, a node to take or to defend, and keeps it until that is done or clearly lost. For 40 s nothing else changes its mind; after that only a much better one does.
- The brigade is a line of battle: side by side, facing one way, in the order they stand. It forms up out of musket range, goes in together, and halts and fires together. One that gets ahead waits; one that is behind may run.
- A player's regiment within 150 studs of a brigade has a place in its line. When he halts, the others form on him. If he goes off alone (200 studs) the brigade carries on. A node he is at or heading for counts for a little more.
- Horse works with one foot partner (`HorsePlan`, Dec 22): close off its open flank, 30 to 100 studs back, never out on its own; it strikes only in its partner's fight (an enemy within 200 studs of the partner, or coming at it), and runs ahead only to its partner's node when no enemy foot is there. The caller names the partner in `planner.partners[horseId] = footId` and may give `planner.roles[id] = "fire" / "move" / "charge"` (on `"move"` the horse only meets what comes at its partner); without them it takes the nearest of its own foot. Enemy horse it meets only when that is after our foot (with 0.8 of its men or more), or at its post with 1.4 times its men; never with a handful or blown.

`planner.brigades` (`AIService.planners()` on the server) is the plan as a plain table, for a client that wants to show it. Only a player's own place goes to clients (`MyPlace`, below).

| Field | Value |
|---|---|
| `id`, `kind` | `"foot"` or `"horse"` |
| `members` | regiment ids, left to right |
| `objective` | `{ kind = "take" / "defend" / "cover", node = id or nil, x, z }`, nil when all are down |
| `phase` | `"march"`, `"form"`, `"attack"`, `"fight"`, `"hold"` |
| `line` | the line's middle and facing: `{ x, z, facing }` |
| `slots` | regiment id to its place, `{ x, z, facing }`; a player's regiment in the line has one too |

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

`MyPlace` (unreliable, server to one player), about 3 times a second in the Battle: `(x, z, facing, node, kind)`, his regiment's place in the line of his side's general.

- `x`, `z`: from the map origin, as in snapshots (add `originX`, `originZ` from `BattleStart`). `facing` in radians.
- `node`: his brigade's objective, 0 for none; `kind` `"take"`, `"defend"`, `"cover"` or `""`.
- When he no longer has a place (his regiment is down, out of every brigade, or the Battle is over): one `false`, then nothing until he has one again. The client also drops a place it hasn't heard of for 2 s, in case that `false` was lost.

`HoldController` draws it (`Render/PlaceLine`, `PlaceLine.spec`): a thin pipeclay line on the grass as wide as his regiment, with short ticks at the ends pointing the way to face, about 0.7 see-through. It fades out while he stands within 6 studs of it facing within 30 degrees of its way, and is gone when he has no place, his regiment is down, or it isn't the Battle. The objective's badge, in the row and over its pole, gets a thin gold ring.

## Hooking it up (client and OfficerService)

Done Dec 22: `Controllers/HoldController` reads the attributes, `Render/NodeBanners` hangs the cloths, `UI/HoldModel` has the words and places (`HoldModel.spec`), `UI/HoldHud` shows them. The respawn panel always shows the camp and all five nodes in the same places; the ones that can't be picked are dimmed.

1. **The map.** Replace `require(...Maps.HillField)` by `require(...Maps.Current)` in `RegimentView`, `Horses`, `LabelController`, `SoldierRenderer`, `VfxController` and `OfficerService`. Same interface; in Standard mode it is HillField. `RegimentView` should also give `Steer.world` the map's grid (`Current.grid and Current.grid()`), so shown men walk round houses the way the Sim's do.
2. **The banners.** Each node has a part `Workspace.Village.Node<id>.Flagpole<id>`, standing at the node's centre. The client hangs one cloth on it in the colour of `banner` (none at 0), its middle at `ground + BANNER_LOW + (BANNER_HIGH - BANNER_LOW) * up` (both in BuildingKit, 7 and 29 studs). Between updates carry on with `up + rate * seconds since the update`, clamped to 0..1, so it glides. When `banner` changes, swap the cloth: that only happens at the bottom.
3. **The HUD.** Mock-ups were made for PC and phone: the score on the ribbons instead of the men left, a row of five node badges that fill from below with `up`, an arrow while one moves, crossed lines while it is contested, a marker over each pole, and the nodes on the compass map.
4. **Where to come back.** While the player's regiment is down (`RegimentBack<id>`), show the camp and the nodes his side holds; those with `open` 1 can be picked. Send `Remotes.event("RespawnAt"):FireServer(nodeId)`, 0 for a camp. Without a choice, or if the node is no longer open, the server takes the open node nearest the fighting, else a camp. The choice counts once.
5. **The results.** `MatchReason` `"points"`: "won on points".

A player gets regiments in the order 1, 2, 3...; odd ids are side 1. A side has 3 regiments of foot and 1 of horse (`roster`); the computer plays the rest.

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
- When a regiment comes back more than 60 studs from its officer, he is moved behind it (both modes).
- Not seen in Studio yet: the hills, and how the trees (about 1,280 parts) and plants (about 1,670) run on a phone.
