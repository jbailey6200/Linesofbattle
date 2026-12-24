# Remotes

All remotes are created in `src/shared/Remotes.luau`. The battle remotes are described there and in
Part 6 of [implementation-plan.md](implementation-plan.md).

## Lobby (the camp's panels)

Every request is checked and rate limited on the server (`Util/LobbyRequests`, limits in
`Config/Economy` LIMITS; five bursts in five minutes kick). Each handled request gets one `LobbyReply`.

| Remote | Direction | Payload | Server checks |
|---|---|---|---|
| `ProfileView` | S→one | gold, owned ids, unit, looks, calendar {day, canClaim, next}, kills {total, week}, readOnly, memory, allOpen, testTools | own data only |
| `LobbyReply` | S→one | action, ok, reason, extra | |
| `ClaimReward` | C→S | none | loaded; not claimed this UTC day |
| `ShopBuy` | C→S | item id | known, for sale, not owned (units: not open), gold enough, in camp |
| `SetLook` | C→S | unit type, look | in camp; Looks/LookRules.validate: known ids, the hat fits the unit, palette range, owned or free, unit open, flag not blocked |
| `SetUnit` | C→S | unit type | known, open, in camp |
| `PlaceStar` | C→S | unit type, skill | known, open, in camp, a star earned and not placed, skill below 5 |
| `FetchBoard` | C→S | none | |
| `BoardView` | S→one | week and allTime {top (10 rows: userId, name, kills), rank, kills}, weekEnds, empty | |
| `BattlePay` | S→one | gold, kills, lines {reason, amount} | |
| `LobbyTest` | C→S | "gold" or "day" | Studio, or Config/Economy TEST_TOOLS |

## Hooks for the round loop and the camp

- `ProgressionService.matchEnded({ winner = 0|1|2, pointsHeld = {n1, n2}?, battleKey = string? })`:
  call once when a battle ends. Pays each player who commanded a regiment (finish share, kills,
  points held, win), adds his kills (all time and week), writes his profile, updates the kills
  boards and sends him `BattlePay`. Idempotent per battle. Kills are counted every tick from
  `regiment.killed` and the Player attribute `RegimentId`, so set `RegimentId` on whoever commands.
- Shop buys, look and unit saves are refused outside camp (rule below); the client closes the panels
  when the player leaves camp.
- `ShopService.unitOf(player)`: the unit type he chose (Line, Light, Cavalry) for his regiment.
- `ShopService.lookFor(userId, unit)`: his saved look; `ReplicationService` puts it on each owned
  regiment in the `BattleStart` roster (`.look`), and `RegimentView` dresses the men with it.
- Player attributes `Gold`, `UnitType`, `Looks` (JSON of his three looks), `ProfileLoaded`.
- `LeaderboardService.top()`: the cached top 10 lists, for the camp's most-kills board.
- Client: `LobbyPanels.open("Regiment" | "Shop" | "Reward" | "TopKills")`, `has(name)`, `close()`,
  `isOpen(name?)`, `onChanged(fn)` (CampController already uses these). `SoldierFactory.custom(look,
  unit)` + `SoldierFactory.dress(..., custom)` dress a rig in a player's look (the soldier and flag
  outside his tent).
- `RegimentLook` (S→all, regimentId, look?): sent when a regiment changes hands mid-battle (the march
  out hands the camp's players their regiments after BattleStart); every client re-dresses its men.
- In camp (server and client, the same rule): the Player attribute `InCamp` if set; else with the
  field camp on (Workspace `LobbyOn`) not commanding a regiment (no `RegimentId`); else MatchState is
  not "Battle".
