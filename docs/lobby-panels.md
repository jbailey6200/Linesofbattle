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
with the result. Test builds only: a "+10,000 gold" and "next login day" button in the Reward panel.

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
- **Left, customization:** Coat, Hat, Kit, Flag and Arms down the side (cavalry: Uniform, Flag and Arms). Each shows its
  pieces as pictures with prices, the parts that take a dye, and the 24 dyes (12 free), then Undo and
  Randomise (owned only). No typed text anywhere.
- **Middle:** your own soldier, large, dressed by the battle's code and standing before your tent
  (`DesignerStage`). Drag to turn. Flag shows the bearer. Under him: what is being tried on, and Save or
  Buy. Tapping a locked piece only puts it on. The big button then names its price, and asks once more
  before it spends the gold. A piece with a Robux product (`Config/Economy` ITEM_PRODUCTS) has that button beside
  it, with Roblox's live price (`UI/Lobby/Products`); every id is 0, so none shows.
- Closing the window, or going to another unit type, with changes not saved asks first: Save, Don't save, Go back.
- **Right, experience:** below.
- On a phone the window also uses the top bar's height, clear of Roblox's own buttons. There the pieces and the dyes
  take turns (Pieces, Colours) and each skill has its words under its name, so that every button is about 44 points.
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
- It earns stars: 100 for the first, 50 more for each after, 20 in all (about 57 battles). The
  player places each on a skill: Aim, Reload, Bayonet, Discipline, Stamina. Cavalry: Charge, Discipline and
  Stamina (riders don't shoot in a battle, so the window has no Aim or Reload for them).
- Stars are `Config/StatTiers` tiers 1 to 5 and count in battle from the next march out. Taking over a
  bot's regiment halfway keeps the bot's skills. Bots have one star in everything.
- Every line infantry regiment has 40 men, light infantry and cavalry 20 (`Config/Catalog` men, Jeremy Dec 23).
  Stars that add men were tried and put off: new against new (`tools/sizetest`), firing, 45 beat 40 about 74% of
  the time and 50 beat 40 about 94%.
- Names by stars earned: Raw, Trained (4), Seasoned (9), Veteran (14), Elite (20).

## Arms: looks only
Jeremy, Dec 24: "everything in the designer is just reskins and should be free to me for testing". So a weapon or a
finish changes no number in battle, and `tests/Arms.spec` checks that no battle code reads `Config/Arms`. (Dec 23, still
true: "equipment will be some of my primary monetization", and "a little exclamation point in that specific equipment
holder" for new ones not seen yet. The "!" is remembered until the player leaves the server.)
- `Config/Arms`: 33 weapons and 7 finishes, each a `Config/Catalog` item of kind "arms". Foot: Musket, Blade, Finish.
  Cavalry: Blade (sabres, swords, lances), Pistol, Finish. The boots, cartridge box and drill book are out: they were
  bonuses and nothing to look at.
- The picks are saved in the look: `look.arms = { musket, blade, finish }`, one item a slot. `Looks/LookRules` checks them
  (known, right slot, right unit, owned, bought or earned). A look saved before has the first of each.
- Open from the start: the first of each slot. Earned by stars, never sold: 9 of them (short musket and light musket at
  Trained, the lances, three pistols, a finish each at Veteran and Elite). Sold for gold: the rest. Prices are guesses.
- The tab (`UI/Lobby/ArmsView`) shows the holders; a tap opens that holder's list, all of it at once, the regiment's own
  first. Your soldier holds what you tap. The pictures are the meshes the men carry (`Render/ArmsKit`).
- In battle every man of the regiment carries them (`SoldierFactory.custom`), a rider his pistol on his right thigh. Riders
  don't draw it in a normal battle: they fire only where the battle hands pistols out (`Sim/Fire`, the unit testing
  ground's "Riders carry"). A regiment with lances uses the lance clips and hits exactly as one with sabres.
- `tools/armstest` and `tools/pistoltest` still measure what a weapon with other numbers would do. Nothing uses them now.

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
