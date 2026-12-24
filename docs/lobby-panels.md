# Lobby panels: vote, saving, reward, leaderboard, designer, shop

Part of the approved lobby (`lobby-design.md`). Pictures in `docs/pics/lobby/`. Prices, gold and reward
amounts are first guesses and live in one config file.

## Vote
Three cards on screen and at the map table. Real choices only: each mode with each map that is in the
build. Fewer than three possible choices means fewer cards.

## Saving
Per player: gold, owned items, look per unit type, chosen unit type, login day and last claim (UTC day),
kills this week and all time. Session locked, saved on leave, on shutdown and every few minutes.
A local file has no data store: fall back to memory, say so in the log, never throw. If a load fails in a
live server, the player can play but nothing is overwritten. No uploads or publishing to test this.

## Gold
About 200 a battle: finishing, kills, points held, winning. Paid on the server at the end, shown in camp
with the result. Test builds only: a "+10,000 gold" and "next login day" button in the test panel.

## Login reward (`reward-phone.jpg`)
Day 1 to 7: 100, 150, 200 gold, a flag emblem, 300, 400 gold, a coat dye. Then again from day 1. One claim per
UTC day. A missed day waits; it does not reset. An item already owned becomes 500 gold. Opens by itself
once when a reward is waiting, only in camp.

## Leaderboard
Enemy soldiers killed by your regiment while you command it. Two lists: this week (starts Monday UTC) and all
time. Top 10 plus your own place, or your own count if you're outside the stored list. Panel and camp board.

## Regiment window (Dec 24, replaces the designer panel at the lower right)
Jeremy: "needs to be its own popup frame", with "experience and customization". One window over the
camp, `UI/Lobby/DesignerPanel`; the camp round it is darkened and the camp's own buttons are hidden.
- **Top:** the unit types (a locked one has a padlock; its price is on the big button), gold, close.
- **Left, customization:** Coat, Hat, Kit and Flag down the side (cavalry: Uniform and Flag). Each shows its
  pieces as pictures with prices, the parts that take a dye, and the 24 dyes (12 free), then Undo and
  Randomise (owned only). No typed text anywhere.
- **Middle:** your own soldier, large, dressed by the battle's code and standing before your tent
  (`DesignerStage`). Drag to turn. Flag shows the bearer. Under him: what is being tried on, and Save or
  Buy. Tapping a locked piece only puts it on; the second tap, on the big button, buys.
- **Right, experience:** below.
- On a phone the window also uses the top bar's height, clear of Roblox's own buttons.
- The look shows in battle on every man, for every player, and on the soldier and flag outside your tent.
  Sides stay readable through today's side markers.
- The new uniform set (Dec 24, `tools/uniforms`, `Config/UniformKit`): foot pick a coat cut (lapelled,
  closed one row, closed two rows, greatcoat with its skirts), one of 12 hats, and worn kit (cross-belts,
  knapsack, sash or double sash, never both). Coat / Hat / Kit chips choose what the sideways-scrolling
  strip shows; the dye slots scroll the same way, one per dyed piece actually worn (`LookRules.slots`).
  The cuirass is left out for foot: it covers the chest and back where belts, sashes and knapsack sit.
  Cavalry keep their two pack uniforms. Bots wear the set in their side's colours (`LookRules.sideLook`).
  Switches: `UIConfig.NEW_UNIFORMS`, `UIConfig.BOTS_LIGHTER` (Workspace attributes `NewUniforms`,
  `BotsLighter` override them; `build/lobby-uniforms.project.json`).
- Server checks every save: known ids, owned or free, allowed for that unit, in camp, rate limited.
- Block flag combinations that look like hate symbols or real extremist flags.

## Experience
`Lobby/Experience`, numbers in `Config/Experience`. First guesses.
- Each unit type gains its own: 100 for a whole battle (by the share commanded), 1 a kill up to 100, 50 for
  a win. Paid once with the battle's gold.
- It earns stars: 100 for the first, 35 more for each after, 22 in all (about 51 battles). The
  player places each on a skill: Size, Aim, Reload, Bayonet (cavalry: Charge), Discipline, Stamina.
- Stars are `Config/StatTiers` tiers 1 to 5 and count in battle from the next march out. Taking over a
  bot's regiment halfway keeps the bot's skills. Bots have one star in everything.
- Size adds men (`Config/Experience.men`, Jeremy's numbers) and has 3 stars: line infantry 25, 40, 60; light
  infantry and cavalry 10, 20, 30. Bots take the marching players' average Size. A late joiner gets his own.
- The men Size adds are levies (Jeremy): every man in a bigger regiment shoots wider, loads slower and fights
  worse (`Config/StatTiers` Levies). Tested with `tools/levytest`, new against new: 40 beat 25 about 60% of the
  time shooting, 60 beat 25 about 77%; bayonet to bayonet it is about even.
- Names by stars earned: Raw, Trained (5), Seasoned (10), Veteran (16), Elite (22).

## Shop (`shop-*.jpg`)
- Tabs: Regiments, Dyes, Coats, Hats, Kit, Flag pieces (coats, hats and kit each on a turning soldier). The quartermaster and the Shop button open the same panel.
- Gold: light infantry 8,000, cavalry 20,000, dye 1,500, hat 4,000, coat 4,000, kit 4,000, emblem 1,000.
  Free: lapelled coat, flared shako, field cap, cross-belts, knapsack (`Config/Economy`, `Config/Catalog`).
- Robux: write the purchase code (receipt handled on the server, receipt id saved, never granted twice,
  prices read live), with every product id empty. An item with no product id shows only its gold price.
  Do NOT create products or passes on Roblox: Jeremy does that or says yes first.
- No random boxes, nothing sold during a battle, no pop-up offers.

## Specs
Vote count and ties, save and load, claim once a day and missed days, weekly reset, gold can't go negative, buying
twice, wearing something not owned, bad ids from the client, receipt replay.
