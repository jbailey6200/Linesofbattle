# Campaigns (Dec 25)

Jeremy, Dec 24: "pay to unlock campaigns with the first battle being free and then a one time purchase per campaign". Dec 25: "First campaign battle: build the free one as a test." Design and open picks: the Claude Doc "Lines of Battle: paid campaigns".

## What exists

- `src/shared/Config/Campaigns.luau`: the campaigns. The Valley Road: battle 1 "The Crossings" is built and free; battle 2 "The Rearguard" is built and open to testers only (`Economy.TESTER_FREE`: anyone in Studio, the place's owner on a live server; turn it off before launch and it is locked everywhere, Studio too); battles 3 to 5 are listed as planned. `passId` 0: nothing is sold.
- `src/shared/Campaign/Scenario.luau`: runs a campaign battle on the ordinary Sim through Battle's `ai` hook. Battle, SimpleBots and the rest are unchanged.
- `src/shared/Campaign/CampaignRules.luau`: battle 1 free, later battles need the pass and the one before won; best stars kept; a replay pays half.
- `src/shared/Campaign/Brigade.luau`: which regiments a player commands and which one his orders go to.
- `tools/campaigntest.luau`: `lune run tools/campaigntest valley_road bridge 12` plays whole battles with bots on both sides (the player's regiment too, unless `CAMPAIGN_PLAYER` is set). `CAMPAIGN_TRACE=1` prints every regiment each 15 s.
- `tests/Campaign.spec.luau`, `tests/Brigade.spec.luau`.

## The Crossings (Rivercross)

Hold the stone bridge and the broad ford for 10:00. Your side: your line at the bridge, a bot line at the ford, bot light infantry beside the bridge, and a bot battery (gun_british, in action from the start) on the rise west of the bridge. Reserve 200 men (your side's tickets); wiped-out regiments come back at the hamlet behind the crossings, or at a crossing you hold.
Lost if the reserve is spent, the enemy holds both crossings at once, or he keeps either one for 90 s (`loseIfHeldFor`; the plate counts it down, "Retake Broad ford: 1:12").
Enemy (none come back): a line at each crossing at 0:15, again at 2:45, line and horse at the ford at 5:30, a line at each at 7:30. Enemy line regiments are 27 men (a tired pursuit). They wait out of sight at the north edge until their time.
Stars: the win; lost at most 100 men; neither crossing ever fell.

How hard (Dec 25, 12 seeds each): `CAMPAIGN_PLAYER=idle` (no orders at all) won 0; `CAMPAIGN_PLAYER=fight` (a simple script that goes where it is needed and charges) won 12, 1.3 stars on average. The first version lost only on both crossings at once and sent the second wave to the bridge alone: idle won 11 of 12.
With lines of 30 men the fighting script won 5 of 10. That is the knob for a harder battle.
An enemy battery with the second wave was tried on the first version and lost 11 of 12.

Your side's battery never moves (the camp's bots took it over the bridge). Bot allies stand on their own bank and fire across; they fight as the camp's bots only once an enemy is over on their bank near their post, and walk back to be filled up under 25% of their men.

## The Rearguard (Pinewood) and commanding two regiments

Jeremy, Dec 25: "start with one regiment but maybe you command multiple as it goes on." You command two line regiments, 330 studs apart, with no bot allies. Two stages (`stages` in the config; only the current stage's places can lose the battle):

1. To 4:00: hold the crossroads and the sawmill. The enemy holding both at once, or either for 60 s, loses it.
2. To 9:00: the front is given up. Fall back to the south lodge and hold it; the enemy keeping it 60 s loses it.

Reserve 160. Enemy lines of 27: one at each front place at 0:10 and 0:25, again at 2:10, and two straight for the lodge at 3:20.
How hard (Dec 25, 12 seeds each): `idle` won 2, `one` (the script with only the first regiment) won 6, `fight` (both) won 11, 1.8 stars on average.

Switching: tap the other regiment's men or its button at the left edge, or press 1 to 4, or the right stick on a gamepad. Orders go to that one from then on; the rest keep doing the last thing they were told, and no bot touches them. The officer stays where he is; press the button (or key) of the regiment you already command and he goes to it. Each regiment keeps the enemy it was told to fire on.
Code: `OrderService.brigade` and the `SelectRegiment` remote (server), `BrigadeController` and `UI/BrigadeLayout` (buttons), `InputController` (the tap, keys, pad). `OrderService.regimentOf` is the one commanded now, `regimentsOf` all of them. With one regiment nothing changes.

Studio look, Dec 25: a whole battle at 60 fps, no errors; buttons, keys, the officer, the change of stage and the way back to camp all worked. Not tried: a click on the other regiment's men, a win, a phone.

## Playing it

In camp, the "Campaign" button at the left edge opens the campaign card: the battles, the briefing and Play. In battle the left ribbon is your reserve, and a plate shows the goal and the time to hold. At the end a card shows the result and stars for 12 s, then you are back in camp. Leaving the battle loses it.

- Studio: the battle is played in the same server, because Studio can't travel between servers. The place needs `GameMode` = "TakeAndHold" (the camp). The camp's clock and vote wait meanwhile, for everyone in that server. Changing the map takes a few seconds.
- Live: Play sends the player to a server of his own (`TeleportOptions.ReservedServerId`, a new GUID) with the battle in his teleport data. That server checks him again, plays it, and sends him to a public server afterwards. Never tried: it needs a published place.

Code: `CampaignService` (server), `CampaignController` (screens), `Campaign/CampaignBattle` (the change to the battle's config, and which attributes to clear afterwards), `MatchService.campaign(on, seconds)` (pauses the camp's loop), `BattleService.startBattle`'s third argument (nil for every camp battle: nothing changes). HoldController and the tutorial have a line each for the ribbon and the goal.

| Attribute | On | Meaning |
|---|---|---|
| `MatchMode` = "Campaign" | Workspace | A campaign battle is on |
| `CampaignEndsAt`, `CampaignName`, `CampaignGoal` | Workspace | Server time it is won (or its stage ends), its name, its goal now |
| `Brigade` | Player | His regiments, "1,3", when he commands several; `RegimentId` is the one his orders go to |
| `CampaignFallen`, `CampaignFallenUntil` | Workspace | The crossing the enemy holds, and the server time by which it must be retaken |
| `CampaignResult` | Player | JSON for the result card: campaign, battle, won, reason, stars, lines |

Studio look, Dec 25 (main c044ffa): a whole battle played, no errors, about 60 fps, camp clean afterwards. The battery at the bridge wasn't looked at closely.

## Not done

- The profile's campaigns record, pay, the pass and its check, co-op, battles 3 to 5. Nothing is saved or sold. Kills in a campaign battle don't count or pay.
- The player's regiment is the config's line infantry, not his own unit, weapons or stars.
