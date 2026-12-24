# Lobby panels: vote, saving, reward, leaderboard, designer, shop

Part of the approved lobby (`lobby-design.md`). Pictures in `docs/pics/lobby/`. Prices, gold and reward
amounts are first guesses and live in one config file.

## Vote
Three cards on screen and at the map table. Real choices only: each mode with each map that is in the
build. Fewer than three possible choices means fewer cards.

## Saving
Per player: gold, owned items, look per unit type, chosen unit type, login day and last claim (UTC day),
kills this week and all time. Session locked, saved on leave, on shutdown and every few minutes.
A local file has no data store: fall back to memory, say so in the log, never throw. No uploads or publishing
to test this.

If a load fails in a live server (another server still holds the save, or the DataStore is down), he plays on an
empty stand-in that is never saved and can't buy, claim or change anything. The server tries again every 10 s in
camp and every 30 s in a battle, and swaps his real save in when it comes. A crashed server's lock runs out
after 400 s.

The settings panel's choices (`Config/Settings`) are saved here too.

## Gold
A new profile starts with 4,000, enough for one hat or coat. About 200 a battle: finishing, kills, points
held, winning, each scaled by the share of the battle he commanded. Under 2 minutes commanded pays nothing. The
first win of a UTC day pays 100 more. A private server pays half and writes nothing to the leaderboard. Paid on
the server at the end, shown in camp with the result. Test builds only: a "+10,000 gold" and "next login day" button in the Reward panel.

## Login reward (`reward-phone.jpg`)
Day 1 to 7: 100, 150, 200 gold, a flag emblem, 300, 400 gold, a coat dye. Then again from day 1. One claim per
UTC day. A missed day waits; it does not reset. An item already owned becomes 500 gold. Opens by itself
once when a reward is waiting, only in camp.

## Idle players
No order and no step from his officer for 60 s: a bot takes the regiment, he is back in camp with a message, and
he can press Play. The idle time doesn't count as commanded. From 15 s before, the attribute `IdleAt` says when.
Time spent wiped out doesn't count. In Studio, Workspace `DevNoIdle` = true turns it off.

## Testing with everything open
Jeremy, Dec 24: everything in the designer "should be free to me for testing". `Economy.TESTER_FREE` gives every
catalog item to anyone in Studio and, in a live server, to the place's owner only (a group's place: rank 255).
Nobody else gets anything, and nothing is written to the owner's saved items. A look saved that way stays saved;
if he stops being a tester it is worn with free pieces in place of the ones he doesn't own. In Studio, Workspace
`DevOrdinary` = true shows the game as an ordinary player gets it. Turn the switch off before launch.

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
- Block flag combinations that look like hate symbols or real extremist flags, and blue, white and red upright
  thirds (a real country's flag, from either side). Other countries' colours are not checked.

## Experience
`Lobby/Experience`, numbers in `Config/Experience`. First guesses.
- Each unit type gains its own: 100 for a whole battle (by the share commanded), 1 a kill up to 100, 50 for
  a win. Paid once with the battle's gold.
- It earns stars: 100 for the first, 50 more for each after, 20 in all (about 57 battles). The
  player places each on a skill: Aim, Reload, Bayonet (cavalry: Charge), Discipline, Stamina.
- Cavalry places its stars on Charge, Discipline and Stamina only: nothing a rider does reads Aim or Reload. It can
  place 12 of its 20.
- Under 2 minutes commanded gives none. The win's 50 is by the share commanded too.
- Stars are `Config/StatTiers` tiers 1 to 5 and count in battle from the next march out. Taking over a
  bot's regiment halfway keeps the bot's skills. Bots have one star in everything.
- Every line infantry regiment has 40 men, light infantry and cavalry 20 (`Config/Catalog` men, Jeremy Dec 23).
  Stars that add men were tried and put off: new against new (`tools/sizetest`), firing, 45 beat 40 about 74% of
  the time and 50 beat 40 about 94%.
- Names by stars earned: Raw, Trained (4), Seasoned (9), Veteran (14), Elite (20).

## Arms (a draft, hidden: `Config/Arms.ON` = false)
Jeremy, Dec 23: yes to the screens, with "a little exclamation point in that specific equipment holder" for new
ones not seen yet; then "I think equipment will be some of my primary monetization". Items, numbers and prices are
guesses for Jeremy to rule on; `robux` in the config is only for the pictures (the game reads the product's price).
- The Arms tab (`UI/Lobby/ArmsView`) shows holders: Musket, Blade, Extra and Finish (cavalry: Pistol in place of Musket). A tap opens that
  holder's list, the regiment's own first. A tap on any item tries it on: what it changes shows in green and red.
- Earned, never sold: the starting items, one more musket at Trained, the extras (pure bonuses), and a finish each at
  Veteran and Elite. Sold for gold or Robux: a longer musket or rifle, a heavier blade, and the other finishes.
- Nothing sold is only better: it gives something up for what it gains, or it is only a look. A sold weapon can be
  tried free in one battle. Gold bought to pay for an item always costs more than the item. No random boxes.
- A finish recolours the musket and the blade of every man: one small palette picture, no new model.
- Win rates of new regiments against the first item (`tools/armstest`, line at 60 / 100 / 140 studs): short musket 56% / 54% /
  out of range; long 31% / 44% / 46%, and it fires first from 170. Light musket 65% at 100, 56% at 140;
  long rifle 37% at 100, 51% at 180. Sword bayonet 75% hand to hand, 37% in a fire fight at 80. Heavy sword 60%, without its cost
  in stamina. The extras are not tested.
- Lances and pistols (Dec 24): two lances under Blade, earned, with draft numbers nothing reads yet. Every rider has a
  pistol, they all shoot the same, and the other three are earned looks. No new prices.
- When riders fire (first rule, `Sim/Fire`, `Balance.weapons.pistol`): halted 1.5 s with an enemy in front within 40 studs, the
  front rank fires one volley, then loads for 30 s halted. Only regiments given a pistol, so only on the unit testing
  ground ("Riders carry") for now. `tools/pistoltest` measures it.
- Still to do: the server (saving, buying, products, the free try, what has been seen), the battle's numbers and
  the three icons on a tapped regiment. The models are in the men's hands (`Render/ArmsKit`, ids in `Config/ArmsKit`).

## Shop (`shop-*.jpg`)
- Tabs: Regiments, Dyes, Coats, Hats, Kit, Flag pieces (coats, hats and kit each on a turning soldier). The quartermaster and the Shop button open the same panel.
- Gold: light infantry 4,000, cavalry 10,000, dye 1,500, hat 4,000, coat 4,000, kit 4,000, emblem 1,000.
  Free: lapelled coat, flared shako, field cap, cross-belts, knapsack (`Config/Economy`, `Config/Catalog`).
- Three free battles with each locked unit type; one is used when he marches out with it, and the type stays his
  until that battle ends. He can dress it and place its stars while any are left.
- Bundles (`Economy.BUNDLES`, `Lobby/Shop.bundlePrice`): four regiment sets, a dye pack, an emblem pack and a starter
  pack at the price of a new player's gold, each about a quarter under the sum of its items. Owning part of one
  lowers its price by that part's share. Gold only until a product id is set.
- Paying Robux for something already owned gives its gold price instead.
- Robux: write the purchase code (receipt handled on the server, receipt id saved, never granted twice,
  prices read live), with every product id empty. An item with no product id shows only its gold price.
  Do NOT create products or passes on Roblox: Jeremy does that or says yes first.
- No random boxes, nothing sold during a battle, no pop-up offers.

## Charts (`TelemetryService`)
Off in Studio. Roblox's Creator Dashboard gets: the first session step by step (joined, camp ready, marched out, first
order, first volley, battle finished, second battle), every gold source and sink with its reason, the shop (opened a
panel, pressed buy, bought), and custom events (unit used, mode voted, load failed, idle, Robux purchase).

## Specs
Vote count and ties, save and load, claim once a day and missed days, weekly reset, gold can't go negative, buying
twice, wearing something not owned, bad ids from the client, receipt replay.

## Around the battle (`pics/recommended/`, drawn from the code outside Studio, 3D previews left blank)
- `UI/CampLayout` places the camp's strip; `CampController` draws it: vote cards with each mode's rule, March now, Play, "Star ready" on the Regiment button, Settings, Invite, and a notice while a save hasn't loaded.
- `UI/ResultsModel` turns `BattlePay` into the results card's words and layout, `UI/ResultsCard` draws it. The camp's strip hides while it is open; it closes by itself after 20 s.
- `UI/Teach` picks the first battles' prompt, `TutorialController` runs it, `UI/PromptLine` draws it over the order plates. Only for a player with less experience than about three battles give.
- `UI/SideColors` gives every side colour and side name in the HUD, red or orange (`SettingSideColors`).
- `Lobby/SettingsPanel` opens in camp and, from the cog beside the map, in a battle.
- `UI/Toast` says why a request was refused when no open panel does (`Strings.Reply`).
- The shop also has a Sets tab, and a Gold tab once the gold packs have product ids. `Lobby/ShopModel` holds its layout, words and button states.
