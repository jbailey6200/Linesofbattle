# Campaigns (Dec 25)

Jeremy, Dec 24: "pay to unlock campaigns with the first battle being free and then a one time purchase per campaign". Dec 25: "First campaign battle: build the free one as a test." Design and open picks: the Claude Doc "Lines of Battle: paid campaigns".

## What exists (branch feature/campaign-battle1)

- `src/shared/Config/Campaigns.luau`: the campaigns. The Valley Road: battle 1 "The Crossings" is built and free; battles 2 to 5 are listed as planned. `passId` 0: nothing is sold.
- `src/shared/Campaign/Scenario.luau`: runs a campaign battle on the ordinary Sim through Battle's `ai` hook. Battle, SimpleBots and the rest are unchanged.
- `src/shared/Campaign/CampaignRules.luau`: battle 1 free, later battles need the pass and the one before won; best stars kept; a replay pays half.
- `tools/campaigntest.luau`: `lune run tools/campaigntest valley_road bridge 12` plays whole battles with bots on both sides (the player's regiment too). `CAMPAIGN_TRACE=1` prints every regiment each 15 s.
- `tests/Campaign.spec.luau`.

## The Crossings (Rivercross)

Hold the stone bridge and the broad ford for 10:00. Your side: your line at the bridge, a bot line at the ford, bot light infantry beside the bridge, and a bot battery (gun_british, in action from the start) on the rise west of the bridge. Reserve 200 men (your side's tickets); wiped-out regiments come back at the hamlet behind the crossings, or at a crossing you hold. Lost if the reserve is spent or the enemy holds both crossings at once.
Enemy (none come back): 2 line at 0:15, 2 line at the bridge at 2:45, line and horse at the ford at 5:30, a line at each at 7:30. Enemy line regiments are 30 men (a tired pursuit). They wait out of sight at the north edge until their time.
Stars: the win; lost at most 100 men; neither crossing ever fell.

Bots as the player, 12 seeds (Dec 25, on main 1b1daf7 with artillery): won 11, all on the clock; the crossings usually first fall at about 7:20, during the last push. Stars average 1.0 (2 stars once). A person should do better than the bot.
Tried and left out: an enemy battery with the second wave lost 11 of 12 with our battery, 12 of 12 without it.

Your side's battery never moves (the camp's bots took it over the bridge). Bot allies stand on their own bank and fire across; they fight as the camp's bots only once an enemy is over on their bank near their post, and walk back to be filled up under 25% of their men.

## Not done

- Server and camp: a Campaign board, starting the battle on its own reserved server, the profile's campaigns record, the pass check, Results with stars. Needs a small hook in BattleService or MatchService (main Lines thread's files).
- Not seen in Studio.
