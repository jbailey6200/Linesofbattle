# Remotes

All remotes are created in `src/shared/Remotes.luau`. The battle remotes are described there and in
Part 6 of [implementation-plan.md](implementation-plan.md).

## Lobby (the camp's panels)

Every request is checked and rate limited on the server (`Util/LobbyRequests`, limits in
`Config/Economy` LIMITS). Every request gets one `LobbyReply`, refused or not. Requests over the limit are
dropped, never kicked for; the first one dropped in a burst is answered with the reason `slow`.

| Remote | Direction | Payload | Server checks |
|---|---|---|---|
| `ProfileView` | S→one | gold, owned ids, unit, looks, regiments, calendar {day, canClaim, next}, kills {total, week}, readOnly, loading, tester, trials, settings, firstWinToday, memory, allOpen, testTools (below) | own data only |
| `LobbyReply` | S→one | action, ok, reason, extra | |
| `ClaimReward` | C→S | none | loaded; not claimed this UTC day |
| `ShopBuy` | C→S | item id or bundle id (`Economy.BUNDLES`) | known, for sale, not owned (units: not open), gold enough, in camp |
| `SetLook` | C→S | unit type, look | in camp; Looks/LookRules.validate: known ids, the hat fits the unit, palette range, owned or free, unit open, flag not blocked |
| `SetUnit` | C→S | unit type | known, open, in camp |
| `PlaceStar` | C→S | unit type, skill | known, open, in camp, a star earned and not placed, skill below 5 |
| `Armoury` | C→S | "open", pack id; or "combine", "sell", "buy", weapon id, tier | in camp; known; gold, copies and spares enough; `open` only if PolicyService allows paid random items, `buy` only if it doesn't. `LobbyReply` "armoury", extra {action, id, tier, gold} |
| `PackOpened` | S→one | pack id, cards { {id, tier?, gold?} } | already in his profile when it is sent |
| `FetchBoard` | C→S | none | |
| `BoardView` | S→one | week and allTime {top (10 rows: userId, name, kills), rank, kills}, weekEnds, empty | |
| `BattlePay` | S→one | gold, kills, lines {reason, amount, xp}, xp, unit, result (below) | |
| `SetSetting` | C→S | key, value | `Config/Settings.clean`; anywhere, also in battle |
| `Lobby` | C→S | action, arg (below) | |
| `Campaign` | C→S | "start", campaign id, battle id | in camp, commanding nothing, at any time (in one server only while no player commands); a built battle he may play (`CampaignRules.open`); 1 per 2 s. From his result card too: plays again or the next one at once |
| `Campaign` | C→S | "leave" | his result card is up: back to camp now; same rate |
| `Campaign` | C→S | "ready" | his opening scene is over or skipped: his battle goes on; counts once, no rate |
| `Campaign` | S→one | "refused", why (`Strings.Campaign.Refused`) | |
| `SelectRegiment` | C→S | regiment id | one of his own, when he commands several; 8 per 2 s. His orders go to it; the one they already go to: his officer goes to it |
| `Seen` | C→S | a list of up to 40 ids he has looked at (Lobby/Seen) | 6 per 3 s |
| `LobbyTest` | C→S | "gold" or "day" | Studio, or Config/Economy TEST_TOOLS |

**ProfileView, the newer fields**

| Field | Meaning |
|---|---|
| `tester` | Everything is his for testing (`Economy.TESTER_FREE`, `Util/Tester`). `owned` then lists every catalog item. |
| `readOnly` | Nothing he does is saved. Hide the Robux buttons: a receipt would be refused until his real save loads. |
| `loading` | `readOnly`, and the server is still trying to load his save. A new view with both false comes when it does. |
| `armoury`, `pity` | His weapons by tier, and his packs in a row without a Fine one (docs/schema.md). |
| `restricted` | Packs can't be offered to him: weapons are sold one by one. |
| `trials` | `{ unit_light = 3, ... }`: free battles left with each unit type he doesn't own. An owned one is left out. |
| `settings` | Every key of `Config/Settings` with his value or the default. The live values are the `Setting<Key>` attributes. |
| `firstWinToday` | True while today's first win still pays its extra gold (`Economy.PAY.firstWin`). |

While `readOnly`, buying, looks, unit, stars and the reward are refused with `loading` (or `readOnly` when no
retry will help), so nothing is spent on a copy that is thrown away.

**BattlePay.result**

| Field | Meaning |
|---|---|
| `won`, `draw` | His side won; nobody won. `won` is false in a draw. |
| `mode` | `TakeAndHold` or `Standard` |
| `seconds` | How long the battle lasted |
| `reason` | How it ended: `points`, `tickets`, `time`, `routed` |
| `kills`, `lost` | Enemy soldiers his regiment killed, and his own men who fell, while he commanded it |
| `bestVolley` | Most enemies one volley of his killed. Left out if none did. |
| `pointsTaken` | Banners raised with his regiment in the circle. Take and Hold only. |
| `starsEarned` | Stars this battle's experience earned |
| `xp`, `xpNext` | Experience from this battle; what the next star still needs after it (left out with all 20) |
| `unit` | Line, Light or Cavalry |
| `lines` | `{ { name = "Victory", gold = 60 }, ... }`, in words for the screen. Empty when he commanded under 2 minutes. |

**The `Lobby` remote** (3 per 2 s). Its replies are `LobbyReply(action, ok, reason, extra)` too, and the reason of a
refusal is also the Player attribute `LobbyRefused`.

| Action | Arg | Reasons for a refusal |
|---|---|---|
| `play` | | `notBattle`, `inBattle`, `late`, `full`, `wait` (he left this battle: attribute `PlayAgainAt`) |
| `leave` | | `notInBattle` |
| `vote` | choice id | `vote` |
| `march` | true or nothing: march now. false: take it back | `notCamp` |
| `busy` | true or false: a panel is open; "campaign": the campaign card is | (no reply) |

When everyone in camp has pressed `march`, the countdown drops to 5 s.

**LobbyReply words.** `buy`, `look`, `unit`, `star`, `claim`: `loading`, `readOnly`, `battle`, `unknown`, `notForSale`,
`owned`, `open`, `gold`, `unit`, `unitLocked`, `notOwned`, `flagBlocked`, `hat`, `coat`, `extra`, `combo`, `colour`, `pattern`,
`emblem`, `shape`, `stat`, `noStar`, `maxed`, `claimed`. `setting`: `setting` (extra: the key). Any: `slow`. The server also sends
two nobody asked for, with the action `camp`: `idle` (his regiment had no orders for a minute, a bot has it, he can
press Play) and `busy` (the regiments marched while he had a panel open).

**Attributes**

| Attribute | On | Meaning |
|---|---|---|
| `MarchVotes`, `MarchNeeded` | Workspace | Who has pressed "march now", of how many in camp. Nil in a battle. |
| `WantsMarch` | Player | He has pressed it |
| `MarchSoon` | Player | True in the last 15 s for a player with a panel open: close it or miss the march |
| `Side` | Player | 1 or 2 while he commands a regiment |
| `IdleAt` | Player | Server time at which he is sent to camp, from 15 s before; nil again once he does something |
| `Setting<Key>` | Player | `Config/Settings`, set at load and on every change |

**Bundles.** `Economy.BUNDLES = { { id, name, blurb, items, price, productId, once? } }`.
`Shop.bundlePrice(data, id)` gives `price, reason, missing`: a price with no reason can be bought, with `gold` he is short
of gold, and no price means `owned` or `unknown`. `data` is `{ gold, owned }`. Buy with `ShopBuy(bundle id)`.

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
- `RegimentLook` (S→all, regimentId, look?, role?, slots?, arms?, armTiers?): sent when a regiment changes hands mid-battle (the march
  out hands the camp's players their regiments after BattleStart); every client re-dresses its men.
- In camp (server and client, the same rule): the Player attribute `InCamp` if set; else with the
  field camp on (Workspace `LobbyOn`) not commanding a regiment (no `RegimentId`); else MatchState is
  not "Battle".
