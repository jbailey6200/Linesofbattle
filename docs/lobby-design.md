# The lobby: a field camp (design, Dec 23)

Jeremy's brief (Dec 23, from his phone): the lobby is a field camp with a few tents. It has a shop,
a unit designer, a login reward, a kills leaderboard, a store button and a physical store, and a map
and game mode vote (majority rules). One battlefield per server, about 8 players. After a match,
everyone goes back to the lobby and a 1-minute countdown runs to the next match. A player who
joins halfway through can press Play. The lobby shows the timer and what is going on in the match.

This replaces nothing that works today: the battle, the unit testing ground and the Take and Hold
rules stay as they are. Most of it is new code on services that are still empty stubs
(ShopService, LeaderboardService, EconomyService, ProgressionService, DataService,
OrdersBoardService, PurchaseService, CampController: 15 lines each).

## 1. One place, no real teleport

"Teleport back to the lobby" is done **inside the same server**, not with TeleportService:

- The camp is built at its own spot on the map, far from the battlefield (the plan already keeps
  each map at its own origin, 10.5). Going "back to the lobby" moves the player's character there.
- Why: a real teleport takes 5 to 15 s, splits the 8 players across servers, loses the countdown,
  and can fail. In one server, the vote, the countdown and joining mid-match all just work.
- Server size: **8 players** (`Players.MaxPlayers = 8`), so up to 4 a side. AI fills the rest of
  each side's regiments as now.

## 2. The server loop

`Camp` (60 s) → `Battle` (up to 25:00, Take and Hold) → `Results` (10 s) → `Camp` ...

| State | Where players are | What the lobby shows |
|---|---|---|
| Camp | walking in the camp | "Next battle in 0:42", the vote, who's ready |
| Battle | on the field, commanding a regiment | (players in camp) live score, clock, Play button |
| Results | on the field, results card | winner, your kills, rewards earned |

- **Camp, 60 s:** the countdown starts when the previous match ends. If every player presses
  Ready, it cuts to 15 s. With nobody in the server, the loop waits.
- **The vote:** during Camp, each player votes for one map and mode pair. When the countdown
  ends, the most votes wins. A tie, or nobody voting, picks at random among the tied ones. You can
  change your vote until the end. With only one map today (Millfield, Take and Hold), the vote
  shows that one option and is ready for more.
- **Battle:** everyone in the camp when the countdown ends is put into the battle (side with fewer
  humans, parties together). The 45 s Deploy phase from the plan is kept as the first part of
  Battle, or dropped if you'd rather start straight away (question 3).
- **Joining halfway:** a new player arrives in the camp. The board shows the live match (score,
  clock, how many players a side). Pressing **Play** puts them into the side with fewer humans,
  taking over an AI regiment where it stands (same men and morale, so joining never heals).
  Play is offered until 5 minutes before the end (question 4).
- **After the match:** Results 10 s on the field, then everyone is moved back to the camp and the
  60 s countdown starts.

## 3. The camp itself

A clearing about 200 x 200 studs with:

- **4 to 6 tents** around a fire. One is the **quartermaster's tent** (the physical store): walk
  up, a ProximityPrompt opens the shop. One is the **barracks tent**: opens the unit designer.
- **The orders board** (a notice board on posts): the daily login reward and the kills leaderboard,
  shown on a SurfaceGui so it's readable in the world, and the same in the lobby UI.
- **The war table** (a map table under an awning): the vote. Walking up shows the map choices; the
  same vote is in the lobby UI, so phone players don't have to walk.
- **The match board** next to it: live score and clock while a match runs.
- Props: stacked muskets, a supply wagon, drums, a flagpole with each side's colour.
- Players walk as their normal Roblox avatar in the camp (or in a plain soldier's coat, question 5).

## 4. The lobby UI (phone first)

Brass style, like the battle HUD. Nothing covers the thumbstick or jump button on phone.

- **Top bar:** "Next battle in 0:42" (or, during a match, "Battle: South 120 v North 96, 14:20
  left"), a **Play** button when a match can be joined, and **Ready** during Camp.
- **Side buttons:** Store, Designer, Rewards, Leaderboard, Vote. Each opens one panel; only one at a
  time.
- **Store:** sections for regiment unlocks, looks (coats, hats, flags), and gold packs for Robux.
  Live prices from MarketplaceService. The store button and the quartermaster's tent open the same
  panel.
- **Unit designer:** pick a regiment type (Line, Light, Cavalry), then its coat, facings, hat,
  plume and flag; a turning preview of one soldier and a row of 12. Saved per regiment type. Only
  owned items can be worn; unowned ones show their price and a Buy button.
- **Login reward:** a 7-day calendar. Day 1 to 7 gives growing gold, day 7 a look item. Missing a
  day restarts the week (question 6). Claimed once per day (UTC), checked on the server.
- **Leaderboard:** top 50 by total kills (all time), plus a weekly board that resets on Monday.
  Your own rank shown even if you're not in the top 50.

## 5. What it needs underneath

- **Saving (DataService):** ProfileStore-style session locking. Per player: gold, owned items,
  each regiment type's look, login streak and last claim day, total and weekly kills.
- **Kills:** counted on the server from the battle (men killed by the player's regiment), added at
  match end. An OrderedDataStore holds the all-time and weekly boards; refreshed every 2 minutes.
- **Shop and Robux (PurchaseService):** ProcessReceipt for gold packs, with the receipt id saved so a
  purchase is never granted twice. Items bought with gold are checked on the server.
- **Security:** every request (vote, buy, wear, claim, play) is checked on the server and rate
  limited; the client never decides what it owns.
- **Testing:** specs for the loop, the vote count, the login streak, buying with gold, and joining
  halfway; Studio checks with 2 test players (Studio's local server).

## 6. Build order

1. Server loop (Camp, Battle, Results), the camp clearing with tents, moving players between
   camp and field, the countdown and the match board. Play for late joiners.
2. The vote (UI and war table).
3. DataService and gold; login reward; leaderboard (kills).
4. Store (gold first, then Robux packs) and the quartermaster's tent.
5. Unit designer, using the uniforms we have now (the new textures slot in later).

Each step ends with a test build, `build\lines-lobby.rbxl`.

## 7. Questions for Jeremy

1. **Camp at its own spot in the same server, instead of a real teleport:** OK?
2. **8 players**, AI filling the rest of each side: OK?
3. **Deploy:** keep the 45 s placing your regiment before the battle, or start straight away?
4. **Late join:** allowed until 5 minutes before the end?
5. **In the camp:** your own Roblox avatar, or everyone in a plain soldier's coat?
6. **Login reward:** a 7-day calendar that restarts if you miss a day, or one that just waits?
7. **Store at launch:** gold packs for Robux only, or also game passes (for example 2x gold)?
8. **What's bought:** regiment types (Light and Cavalry locked at first?), looks, or both?

## ForgeGUI

Not needed. The game already has a ForgeGUI sheet (the navy panels and button skins
the battle HUD uses), and the lobby UI will use the same sheet and the brass style, built in code.
Buy another kit only if you want a different look for the store.
