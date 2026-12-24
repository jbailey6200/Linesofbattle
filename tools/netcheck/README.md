# Two-client check (M1 task 1.3)

> All runs below are from Dec 21, before the camp, 5 v 5 and the R15 soldiers. Run it again before trusting them.

A place with the whole game plus a small harness, to check that two clients see the same battle.

```
rojo build tools/netcheck/default.project.json -o build/netcheck.rbxl
```

Open `build/netcheck.rbxl` in Studio (Edit mode) and run in the command bar:

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "NetCheck"))
```

It starts a server and 2 clients. The server records its own battle for ticks 400..440, each client reports what it decoded from the snapshots in that window, and the result is `PASS ...` when both clients got snapshots and every regiment's position (within the 0.05-stud step) and strength matches. The harness scripts do nothing unless the test arguments are `"NetCheck"`.

Last run: 2026-12-21, PASS (41 of 41 ticks compared on each client, 0 mismatches).

## Order check (M1 task 1.5)

Same place, other arguments:

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(2, "OrderCheck"))
```

Each client presses context-bar orders through the game's own InputController and the Order remote
(player 1: Formation Column, Hold fire, a Move; player 2: Hold facing, a Wedge the server must refuse,
then 30 orders in a second). Each also reports its bar (8 buttons, at least 56 px, visible). The
server checks each player commands a regiment of their own, the orders landed on the right regiment,
the bad formation was refused and the flood was capped.

Last run: 2026-12-21, PASS (player 1: 3 accepted; player 2: 11 accepted, 20 dropped by the rate
limiter, 1 refused as badEnum; both bars 8 buttons, 56 px, at 1096x660).

## AI check (M1 task 1.6)

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "AICheck"))
```

One player holds regiment 1 and gives no orders; the AI general plays regiment 2. Passes when, 60 s
in, regiment 2 has closed to musket range and targets regiment 1.

Last run: 2026-12-21, PASS (tick 603, regiment 2 at 77 studs, targeting regiment 1). OrderCheck
rerun with the AI on: PASS.

## Word check (7B.20)

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "WordCheck"))
```

At tick 100 the server disorders regiment 2 and breaks regiment 1; passes when the client floated
DISORDERED over 2 and ROUTING over 1 (it reports every word it saw, with its label count).

Last run: 2026-12-21, PASS ("1:Routing 2:Disordered 1:Rallied", 3 labels). The first run that day
reported no words and no stats line from an older build; the rerun on the current build passed.

## Officer check (8.7)

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "OfficerCheck"))
```

Checks the officer stands anchored at regiment 1's center rear and is the player's Character; the
client presses Follow, gets the chase camera and walks him sideways for 4 s, and the regiment
follows; Follow again goes back to Command (anchored) and the command camera. A mounted officer
built on the server must have the horse's hooves on the ground and the seat on the saddle.

Last run: 2026-12-21, PASS (regiment followed 45.4 → 74.0 studs; hooves at 0.00, seat 4.85 on a
4.85 saddle). Two harness bugs found on the way: the place lacked `CharacterAutoLoads = false`,
so Roblox spawned its own character over the officer; and the horse fell off (a WeldConstraint
made before parenting doesn't hold the offset, a Weld does). NetCheck, OrderCheck and AICheck
pass again on the same build.

## Look check (uniforms, far blocks, card, sounds, poses)

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "LookCheck"))
```

The client reports what the game drew 20 s into the battle: rigs wearing coats and their pieces,
where every musket points (up / level / down), the regiment card as drawn by the game's own loop,
the sound ids that played, and the far blocks with the camera pinned 900 studs away. It fails on
any client script error (ScriptContext.Error).

Last run: 2026-12-21, PASS: 186 rigs with coats (27 pieces on average), muskets up 165 / level 21 /
down 0, card "72 men | Morale 97 · Steady | Reload" (54 draws), volley sound playing, 165 far blocks,
no errors. Its first runs caught the card crashing every frame. The same build passes NetCheck,
OrderCheck, AICheck, WordCheck (now also "2:Enfilade 3:Flanked") and OfficerCheck.

## Match check (the match loop, 10.1)

```lua
print(game:GetService("StudioTestService"):ExecuteMultiplayerTestAsync(1, "MatchCheck"))
```

Short rounds (Deploy 25 s, Battle 60 s, Results 6 s): the client presses Ready, which must start
the battle early; the server ends it on tickets; the client must show Victory with the reason and
losses; a second round must start a new battle that the client follows, with no client errors.

Last run: 2026-12-21, PASS (Ready started it 7.9 s in; "Victory / The enemy ran out of tickets";
round 2 on battle 2; no errors). On the same build LookCheck (muskets up 162 / level 24 / down 0,
card drawn 71 times, 151 far blocks), NetCheck (41 ticks, 0 mismatches), OrderCheck, AICheck and
WordCheck PASS. NetCheck first failed by one tick on the moving battery: the client set SnapTick
before SnapSummary, so the check paired each tick with the last tick's positions (hidden while
nothing moved); fixed, and the server now prints the first mismatch. OfficerCheck FAILS on one
step: in Follow the regiment does not follow the officer sideways (x 0.0 → 0.0); not explained yet. Note: every Look check
needs the Studio window restored (not minimized), or nothing renders and it fails.
