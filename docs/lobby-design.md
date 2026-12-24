# The lobby: a field camp (approved by Jeremy, Dec 23, 10:51 AM)

Replaces the earlier draft of this file. Pictures: `docs/pics/lobby/` (layout targets, not final art).

## Rulings

- The lobby is a field camp in the same server as the battlefield. No TeleportService.
- 8 players at most. A battle is ALWAYS 5 regiments against 5: up to 4 players a side, bots fill
  the rest, so each side has at least one bot.
- In camp you are your own Roblox avatar, unchanged.
- New players have line infantry. Light infantry and cavalry unlock with gold or Robux.
- Phone first: nothing under Roblox's top-left menu, the move stick or the jump button; no clipped text.

## The round

1. **Camp, 60 s.** Starts when the last battle ends. For the first 10 s the result shows: winner, your
   kills. An empty server waits.
2. **Vote.** One card for each mode on each map in the build (two today: both modes on Millfield), one vote each, changeable. Closes at 10 s left. Most votes wins,
   ties random.
3. **March out.** At 0 everyone in camp moves to their side, balanced by player count. No 45 s Deploy.
   Someone with the shop or designer open stays in camp and can press Play.
4. **Battle.** Take and Hold up to 25:00, deathmatch up to 15:00.
5. **Back to camp**, all together, next countdown starts.

- **Joining halfway:** arrive in camp; the strip and battle board show map, mode, score, time. Play puts
  you on the side with fewer players, with a fresh regiment at that side's camp, replacing a bot. In
  the last 2 minutes there is no Play, only the time to the next battle.
- **Leaving early:** a button in the battle menu returns you to camp; a bot takes over your regiment.
- Dying or being wiped out keeps today's battle rules; it does not send you to camp.

## The camp (`camp-above.jpg`)

Players arrive at the fire. 1 map table under the big tent (vote), 2 your tent (unit designer) with one
of your soldiers and your flag outside, 3 quartermaster (shop), 4 pay chest (login reward), 5 battle
board, 6 most kills board, 7 gate (same as Play). Far enough from the field that neither is visible
from the other. Low part count: it must not cost battle frames.

## The screen (`countdown-phone.jpg`, `match-phone.jpg`, PC versions)

- Top centre: time plate; during a battle a bar and score for each side beside it, map and mode under it.
- Under that: the vote cards, or one big red Play button while a battle is on.
- Top right: gold, then four labelled icon buttons: Regiment, Shop, Reward, Top kills.
- One panel open at a time; it dims and blocks what is behind it. Skins: the ForgeGUI sheet in the game.

## Build it all together

Jeremy, Dec 23, 10:57 AM: "just do it all together". One build with everything: camp, loop, 5 v 5 with bots,
late join, vote, saving, login reward, leaderboard, unit designer, shop. Details of the panels are in
`docs/lobby-panels.md`. Work in this order so there is always something that runs: loop and camp, vote,
saving, reward and leaderboard, designer, shop.

Every request (play, leave, vote, claim, buy) is checked and rate limited on the server.

## Loop and bot details

- **Simple bots, not the shelved AI tree.** Line infantry only: walk in line to the nearest point their
  side doesn't hold, spread over the points, halt at musket range of an enemy, face it, fire until it is
  gone, move on. Morale is off: they stay until every man is down. No charges, pairs or roles.
- **No dead buttons:** anything that can't work yet is left out, not shown greyed or with a placeholder.
- **The unit test panel** is its own place: `build/units.project.json`.
- **Specs:** loop states and times, empty server waiting, side balance, always 5 v 5, late join replaces a
  bot, leave gives a bot, no Play in the last 2 minutes.
- **Check once in Studio with 2 local players:** both march out, one leaves and rejoins, both return to
  camp, no script errors; frame rate in the 5 v 5 (baseline 4 v 4: 46 fps marching, 38 in melee).
