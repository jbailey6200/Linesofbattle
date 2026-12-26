# Campaigns (Dec 25)

Jeremy, Dec 24: "pay to unlock campaigns with the first battle being free and then a one time purchase per campaign". Dec 25: "First campaign battle: build the free one as a test." Design and open picks: the Claude Doc "Lines of Battle: paid campaigns".

## What exists

- `src/shared/Config/Campaigns.luau`: the campaigns. The Valley Road: battle 1 "The Crossings" is built and free; battle 2 "The Rearguard" is built and opens when battle 1 is won, for as long as there is no pass to buy (`passId` 0). Testers (`Economy.TESTER_FREE`: anyone in Studio, the place's owner on a live server, nobody else) have it at once; battles 3 to 5 are listed as planned. `passId` 0: nothing is sold.
- `src/shared/Campaign/Scenario.luau`: runs a campaign battle on the ordinary Sim through Battle's `ai` hook. Battle, SimpleBots and the rest are unchanged.
- `src/shared/Campaign/CampaignRules.luau`: battle 1 free, later battles need the one before won, and the pass once there is one; best stars kept; a replay pays half.
- `src/shared/Campaign/Brigade.luau`: which regiments a player commands and which one his orders go to.
- `tools/campaigntest.luau`: `lune run tools/campaigntest valley_road bridge 12` plays whole battles with bots on both sides (the player's regiment too, unless `CAMPAIGN_PLAYER` is set). `CAMPAIGN_TRACE=1` prints every regiment each 15 s.
- `tests/Campaign.spec.luau`, `tests/Brigade.spec.luau`.

## The Crossings (Rivercross)

Hold the stone bridge and the broad ford for 10:00. Your side: your line at the bridge, a bot line at the ford, bot light infantry beside the bridge, and a bot battery (gun_british, in action from the start) on the rise west of the bridge. Reserve 200 men (your side's tickets); wiped-out regiments come back at the hamlet behind the crossings, or at a crossing you hold.
Lost if the reserve is spent, the enemy holds both crossings at once, or he keeps either one for 90 s (`loseIfHeldFor`; the plate counts it down, "Retake Broad ford: 1:12").
Enemy (none come back): a line at each crossing at once (contact at about 0:38), again at 1:45, line and 14 horse at the ford at 5:00, a line at each at 7:20. Enemy line regiments are 27 men (a tired pursuit) at first, 24 from 1:45 on. Later waves wait out of sight at the north edge until their time.
Stars: the win; lost at most 120 men (`keepShare` of the reserve); neither crossing ever fell.

How hard (Dec 25 evening, 12 seeds each): `CAMPAIGN_PLAYER=idle` (no orders at all) won 0; `CAMPAIGN_PLAYER=fight` (a simple script that goes where it is needed, charges, and goes back to be filled up) won 11, 1.3 stars on average. The first version lost only on both crossings at once and sent the second wave to the bridge alone: idle won 11 of 12.
On Dec 26, after the bots learned to form square and finish remnants, that script won only 16 of 24, so the last two attacks were made smaller: now 22 of 24, 2.0 stars, and idle none of 12.

Later on Dec 26 the river became a real obstacle (see docs/take-and-hold.md, "The river") and bots stopped dithering on the bank: 16 of 24 again, so the 1:45 attack went from 27 to 24 men a regiment: now 19 of 24, 1.8 stars, idle 1 of 12.
With lines of 30 men the fighting script won 5 of 10. That is the knob for a harder battle.
An enemy battery with the second wave was tried on the first version and lost 11 of 12.

Your side's battery never moves (the camp's bots took it over the bridge). Bot allies stand on their own bank and fire across; they fight as the camp's bots only once an enemy is over on their bank near their post, and walk back to be filled up under 25% of their men.

## The Rearguard (Pinewood) and commanding two regiments

Jeremy, Dec 25: "start with one regiment but maybe you command multiple as it goes on." You command two line regiments, 330 studs apart, with no bot allies. Two stages (`stages` in the config; only the current stage's places can lose the battle):

1. To 4:00: hold the crossroads and the sawmill. The enemy holding both at once, or either for 60 s, loses it.
2. To 9:00: the front is given up. Fall back to the south lodge and hold it; the enemy keeping it 60 s loses it.

Reserve 200. Enemy lines of 27 at each front place at once and again at 1:15; then lines of 30: two straight for the lodge at 3:20 and one more at 4:50.
At a new stage, the places no later stage needs go to the enemy (`giveUp`): his regiments march on instead of standing there, and none of yours comes back to life there.
How hard (Dec 25 evening, 12 seeds each): `idle` won 2, `one` (the script with only the first regiment) won 9, 1.4 stars; `fight` (both) won 10, 1.8 stars. So using both mostly earns stars, not the win; it was 6 against 11 before worn regiments could be filled up. With fresh men a few at a time and spawn protection (Dec 25, 12 seeds each): `fight` won 9 at the bridge and 11 here, `idle` none.
Dec 26, with the new bots and lines of 30 at the lodge, 12 seeds each: `fight` won 12, 1.7 stars; `one` won 5; `idle` won 1. Now the second regiment earns the win.
Dec 26, later: the advance guard sets out at once (for the opening scene), from 30 studs farther back. 24 seeds each: `fight` won 18, `one` 14, `idle` 2.

## Fresh men and spawn protection (campaign battles)

As in every match (docs/take-and-hold.md, "Fresh men at camp, and spawn protection"): 2 men of 40 every 3 s join a player's regiment inside the circle of one of his camps, where no enemy can walk, shoot or charge. At a later stage's place (the lodge) they join too, within 60 studs, but it has no circle: he can be shot there. The men lost still count against the reserve. A note tells the player once each time a regiment falls under half (`Scenario.REFIT`); `refit` in the config is the place in words. Before, a player worn to a handful had no way back but to be wiped out, while bot allies were filled up at camp.

## Attacks

Enemy regiments with the same `release` are one attack (`Campaign/Waves`). When it sets out the player gets a drum roll (`attack`; a bugle, `fallen`, when the enemy holds a place) and a note, "Attack 2 of 4: Stone bridge and Broad ford", and the plate shows the count.

Switching: tap the other regiment's men or its button at the left edge, or press 1 to 4, or the right stick on a gamepad. Orders go to that one from then on; the rest keep doing the last thing they were told, and no bot touches them. The officer stays where he is; press the button (or key) of the regiment you already command and he goes to it. Each regiment keeps the enemy it was told to fire on.
Code: `OrderService.brigade` and the `SelectRegiment` remote (server), `BrigadeController` and `UI/BrigadeLayout` (buttons), `InputController` (the tap, keys, pad). `OrderService.regimentOf` is the one commanded now, `regimentsOf` all of them. With one regiment nothing changes.

Studio look, Dec 25: a whole battle at 60 fps, no errors; buttons, keys, the officer, the change of stage and the way back to camp all worked. Not tried: a click on the other regiment's men, a win, a phone.

## Characters

`Config/People`: Hale, Pike, Ward (and Ward as a lieutenant), each with a name, a look made of pieces already in the
game, and a face of his own. Whoever speaks appears beside his words in an ornate frame (`UI/Speaker`), in the scenes and
in battle: the game's own soldier, live in a ViewportFrame, so nothing is uploaded. At most one is drawn at a time.
Ward is the only man without a moustache.

A battle can name its regiments (`name` in `Config/Campaigns`): Hale's Regiment is the light infantry beside the stone
bridge, Ward's the line at the ford, and the second regiment in The Rearguard. The others go by their number
(`Lobby/RegimentNames`, the one place that makes those words). Plates over regiments, in every battle: yours gold on a
navy plaque, the one your orders go to on brass, your friends' green (white with the colour-blind setting), the enemy's
in his side's colour.

A battle can also put one of its people with a regiment (`man` in `Config/Campaigns`): Ward is with Ward's Regiment at
the ford, and a lieutenant with the second regiment in The Rearguard (Jeremy, Dec 26: "there needs to be a model for ward
specifically. Maybe he can't die and is added to the 40"). `Render/NamedMan` draws him, `Render/Anim/NamedClips` decides
what he does, and any other named man could stand with any regiment the same way.
- He is one more than the 40 and only drawn: the Sim never hears of him, so he is in no count, takes no order, is no
  target and can't die. The battle goes exactly the same with or without him (`tests/NamedMan.spec.luau`).
- He stands 3 studs before the colours with his sword (in the middle of a square), waves the men on, points and shouts
  into a charge, gives the word for each volley, fights whoever comes near hand to hand, and cheers when it is won.
- With all 40 gone he walks back toward camp, and comes out again with the fresh men.
- His clips, and those of the walking wounded and others in the scenes: `tools/anim/officer.py`.
- Not decided: whether Ward is ever lost. If so, in a scene of the story, never by a stray shot.

## Scenes and voices (Dec 25)

Jeremy: "We should probably do cutscenes and voices and stuff for the campaign." The Crossings and The Rearguard have them. The scripts for people: the Claude Docs "The Crossings: script and scenes" and "The Rearguard: script and scenes". The Rearguard's clips are made (`voices/rearguard/`) but not uploaded: subtitles alone until Jeremy says yes. There the player is "Captain" and Ward a lieutenant.

- `Config/CampaignScenes`: the lines (who, words, seconds, clip), the shots of the opening and the endings, and which line belongs to which moment. A line with no `clip` is a subtitle alone.
- `Campaign/Moments` (pure): what just happened that somebody speaks of. `UI/Film`: plays a scene, or one line in battle.
- The opening: the server runs 5 ticks, holds the battle still and sets `CampaignScene`; the client plays it and sends "ready" at the shot marked `go`, or when it is skipped. With no word the battle starts by itself 8 s after the scene's length. Its clock starts then. "Play again" on the same battle has no opening.
- The endings play before the result card, by the reason it ended; none when the player left. The card's time is 20 s and the ending's.
- Skip: the button, Space, Enter, or B on a gamepad. It skips the whole scene.
- In battle one line plays at a time; a newer one waits up to 5 s. While somebody speaks the music is at 30%.
- The voices are made with Kokoro (Apache 2.0). Clips, script and maker: the project folder `war-game/campaign/voices/`. The Crossings' 18 were uploaded privately on Dec 25 with Jeremy's yes: never again. A new or changed line needs a new clip and a new yes; its number goes in `clip`, its row in docs/licenses.md.

## How the scenes are built (Dec 26)

Jeremy: "It needs to feel truly epic", "Do all of them", "Make the animations elsewhere if you have to wait on me for so much". All of this only draws: the Sim knows none of it.

- **The cast** (`Config/SceneCasts`, `Render/SceneCast`): the army's column on the road (wagons, wounded, townspeople) through the opening and the battle; mist that lifts; watch fires and torches; birds; enemy regiments on the march with drummers and a colonel; the battle's own light from its start to its end (`Render/SceneLight`): dawn to morning at the river, evening to dusk in the woods. On a phone: a shorter column, half the mist, no light from the torches.
- **Shots** (`Campaign/Shots`, pure): `along` sets a shot out by a regiment's front, `count` counts his men, `order` shows the order of battle, `title` the title card, `drums` how loud the drums are. An ending's shot is of a regiment, wherever it stands: `Shots.fit` films it from the other side or from nearer when a tree or a house is in the way.
- **In battle** (`Campaign/FirstVolley`, `Campaign/Moments`, `UI/TurnBanner`): the music stops as the enemy comes near and starts again with the first volley; a banner, a horn and a slow moment when a place falls; a cheer when it is retaken; lines when Ward's men are nearly overrun, and at the lodge's last stand.
- **Endings**: won, costly (the second star missed) and lost. The camera goes past the men who are left while the card counts them (all his regiments together). Won: the colours go up the pole (`hoist`) and they cheer. Costly and lost: the colours are lowered.
- **The letter** (`UI/Letter`): after the first win of The Crossings, General Hale's promotion; again from the campaign card ("Read the letter").
- **The campaign card** is a map (`UI/CampaignMap`): the road red as far as he has won, a seal and stars on each battle. `road`, `at` and `land` in `Config/Campaigns` say where things lie. No real place or date.
- **Films outside Studio** (`tools/film`): `lune run tools/film/film <campaign> <battle> <scene> <folder> [from] [to] [fps]` plays the scene with the game's own code and data; `shoot.js` draws the frames, `sound.py` makes the sound. Light and smoke are its own reading of Roblox's, and music, drums and guns are stand-ins: Roblox's library clips can't be had outside it.

Not uploaded, so subtitles alone: The Rearguard's clips and ten new ones (pressed, relieved, won3, costly1, costly2, letter; the Rearguard's won3, costly1, costly2, lastStand), in `voices/`. Nothing here has been seen in Studio yet.

## Playing it

In camp, also while others fight, the "Campaign" button at the left edge opens the campaign card: the battles, the briefing and Play. In battle the left ribbon is your reserve, and a plate shows the goal and the time to hold. At the end a card shows the result, why, and what each star was for, with two buttons: "Next battle" (after a win, if he may play it) or "Play again", and "To camp". After 20 s it goes to camp by itself (3 s if he left). Leaving the battle loses it.

- Studio: the battle is played in the same server, because Studio can't travel between servers. The place needs `GameMode` = "TakeAndHold" (the camp). The camp's clock and vote wait meanwhile, for everyone in that server. Changing the map takes a few seconds.
- In one server (Studio) a battle that only bots are fighting is ended for it; while a player commands there, it has to wait.
- Live: Play sends the player to a server of his own (`TeleportOptions.ReservedServerId`, a new GUID) with the battle in his teleport data. That server checks him again, plays it, and sends him to a public server afterwards. Never tried: it needs a published place.

Code: `CampaignService` (server), `CampaignController` (screens), `Campaign/CampaignBattle` (the change to the battle's config, and which attributes to clear afterwards), `MatchService.campaign(on, seconds)` (pauses the camp's loop), `BattleService.startBattle`'s third argument (nil for every camp battle: nothing changes). HoldController and the tutorial have a line each for the ribbon and the goal.

| Attribute | On | Meaning |
|---|---|---|
| `MatchMode` = "Campaign" | Workspace | A campaign battle is on |
| `CampaignEndsAt`, `CampaignName`, `CampaignGoal` | Workspace | Server time it is won (or its stage ends), its name, its goal now |
| `Brigade` | Player | His regiments, "1,3", when he commands several; `RegimentId` is the one his orders go to |
| `CampaignFallen`, `CampaignFallenUntil` | Workspace | The crossing the enemy holds, and the server time by which it must be retaken |
| `CampaignTimer` | Workspace | The words around the time, when the stage has its own ("Fall back in {time}") |
| `CampaignWave` | Workspace | The attack that has set out: "2\|4\|Stone bridge,Broad ford" |
| `CampaignRefit` | Workspace | Where a worn regiment is filled up, in words |
| `CampaignBattle` | Workspace | "valley_road/bridge": which battle, for its scenes |
| `CampaignScene` = "opening" | Workspace | The battle waits for the opening scene |
| `CampaignResult` | Player | JSON for the result card: campaign, battle, won, reason, stars, lines, place (which one fell) |

Studio look, Dec 25 (main c044ffa): a whole battle played, no errors, about 60 fps, camp clean afterwards. The battery at the bridge wasn't looked at closely.

## Not done

- The pass and its check, co-op, battles 3 to 5. Nothing is sold.

## What it saves and pays (Dec 26)

- `campaigns` in the profile: won, and the best stars, for each battle (docs/schema.md). Shown on the card beside each battle and as a total.
- Pay is the ordinary battle pay (`ProgressionService.campaignEnded`), reason `campaign_pay`: a battle's first win in full, a replay of a won battle half (`CampaignRules.REPLAY_RATE`), a loss in full. Nothing for leaving. Its kills don't count for the kills boards.
- The player's regiments are always line infantry, with the weapons and stars of his own line regiment (`Scenario.Mine`).
