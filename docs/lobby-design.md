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
  you with your friends when there is room, else on the side with fewer players, with a fresh regiment at that
  side's camp, replacing a wiped-out bot or the weakest. In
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

- **Simple bots, not the shelved AI tree.** March in line to the nearest point their
  side doesn't hold, spread over the points, halt at musket range of an enemy, face it, fire until it is
  gone, move on. Morale is off: they stay until every man is down. No pairs or roles. Since Dec 24
  (approved with the fun audit; numbers in `Balance.bots`):
  - They run to a goal over 120 studs off once they have 60 stamina, down to 25, and walk the rest.
  - One bot a side is light infantry, the last regiment no player has; the others are line. It shoots from
    about 220 studs, steps back from foot nearer than 90 and runs from horse within 160, toward its own
    line. Against a side with horse it plants its stakes wherever it stands to shoot (Jeremy, Dec 25), and
    stays behind them when the horse comes at their front. A bot regiment a player left as something else comes back as line after its next wipe-out
    (or light, if its side has no other light bot).
  - A line bot may charge foot within 50 studs that is loading, worn to 40% or caught from the flank, once
    in 120 s for each side. That came to about 7 charges a match, both sides together.
  - Dec 26: each player's regiment has a line bot of its side go with it (`mates`): it marches and stands beside him
    and shoots at the enemy he does. Line bots form square when horse rides at them and open again 5 s after it is gone.
    They cross rivers by the bridges and fords to reach an enemy, go round their own guns, and close to 55 studs when
    either regiment has 12 men or fewer. Tests: `tests/BotsPlay.spec.luau`.
- **Touching regiments fight** (Dec 24, `Sim/Clash`): two enemy regiments in contact for 3 s go hand to hand
  with no charge ordered, and Charge works in contact at once (no impact: nobody ran in). Horse that
  stands against a square is thrown back.
- **Deathmatch:** a side that has lost 400 men (2 lives x 5 regiments x 40, whatever unit types it has) loses;
  the clock is 15:00.
- **The officer** (Dec 24, `Balance.officer`, `Balance.command`): within 25 studs of his regiment it loads in 9
  tenths of the time (snapshot flag `officerNear`), and a volley held 5 s and fired on his word aims
  x1.25 out to 100 studs. Mounted, he is as fast as his regiment is at that moment.
- **No dead buttons:** anything that can't work yet is left out, not shown greyed or with a placeholder.
- **The unit test panel** is its own place: `build/units.project.json`.
- **Specs:** loop states and times, empty server waiting, side balance, always 5 v 5, late join replaces a
  bot, leave gives a bot, no Play in the last 2 minutes.
- **Check once in Studio with 2 local players:** both march out, one leaves and rejoins, both return to
  camp, no script errors; frame rate in the 5 v 5 (baseline 4 v 4: 46 fps marching, 38 in melee).
