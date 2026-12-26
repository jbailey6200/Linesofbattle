# Lobby panels: vote, saving, reward, leaderboard, designer, shop

Part of the approved lobby (`lobby-design.md`). Pictures in `docs/pics/lobby/`. Prices, gold and reward
amounts are first guesses and live in one config file.

## Vote
Three cards on screen and at the map table: three of `Lobby.choices` (each mode on each map), drawn afresh
for every camp, on different maps, never the one just fought on, and one Take and Hold at least
(`LobbyRules.offer`; workspace attribute `VoteOffer`). In Studio, attribute `DevVoteOffer` ("3,5,9") offers
those instead.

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
A new profile starts with 4,000, enough for one hat or coat. Gold and experience come from the same lines (`Lobby/Pay`,
numbers in `Config/Economy` PAY), mostly from the enemies his regiment brought down while he commanded it (Jeremy, Dec 24:
"Xp and gold should be based on kills mostly"):
- a kill: 1.5 for line infantry, 5 for light, 0.6 for cavalry, 1.5 for cannon, 3 for mortars, up to 300 a battle, each kill priced by what made it. A light regiment brings down about a
  fifth of a line's, a cavalry regiment over twice as many, so each type earns about the same (`tools/camptest`).
- 10 for each objective taken (up to 100), 20 for finishing and 30 for winning (these two by the share commanded).
- The first win of a UTC day: 100 gold and 50 experience more.
Under 2 minutes commanded pays nothing. A private server pays half the gold and writes nothing to the leaderboard. Paid on
the server at the end, shown in camp with the result. Test builds only: a "+10,000 gold" and "next login day" button in the
Reward panel.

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
`DevOrdinary` = true shows the game as an ordinary player gets it (use it to try Combine, Sell and real counts). Turn the switch off before launch.

## Leaderboard
Enemy soldiers killed by your regiment while you command it. Two lists: this week (starts Monday UTC) and all
time. Top 10 plus your own place, or your own count if you're outside the stored list. Panel and camp board.

## Regiment window (Dec 24, replaces the designer panel at the lower right)
Jeremy: "needs to be its own popup frame", with "experience and customization". One window over the
camp, `UI/Lobby/DesignerPanel`; the camp round it is darkened and the camp's own buttons are hidden.
- **Top:** the unit types (a locked one has a padlock; its price is on the big button), gold, close.
- **Left, customization:** Coat, Hat, Kit, Flag and Arms down the side. Each shows its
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
- The new uniform set (Dec 24, `tools/uniforms`, `Config/UniformKit`), for foot and cavalry alike (Jeremy, Dec 25): pick a coat cut (lapelled,
  closed one row, closed two rows, greatcoat with its skirts), one of 12 hats, and worn kit (cross-belts,
  knapsack, sash or double sash, never both). Coat / Hat / Kit chips choose what the sideways-scrolling
  strip shows; the dye slots scroll the same way, one per dyed piece actually worn (`LookRules.slots`).
  The cuirass is left out: it covers the chest and back where belts, sashes and knapsack sit.
  A rider has the same choices as a foot soldier, and his saddle cloth takes his coat and facing colours; his
  first look has no knapsack. A save in one of the two old store uniforms becomes the shako or bearskin of the set.
  Bots wear the set in their side's colours (`LookRules.sideLook`).
  Switches: `UIConfig.NEW_UNIFORMS`, `UIConfig.BOTS_LIGHTER` (Workspace attributes `NewUniforms`,
  `BotsLighter` override them; `build/lobby-uniforms.project.json`).
- Server checks every save: known ids, owned or free, allowed for that unit, in camp, rate limited.
- Block flag combinations that look like hate symbols or real extremist flags, and blue, white and red upright
  thirds (a real country's flag, from either side). Other countries' colours are not checked.

## Experience
`Lobby/Experience`, numbers in `Config/Experience`.
- Each unit type gains its own, from the pay lines above.
- It earns stars: 100 for the first, each 15% more than the last, 10,250 for all 20 (about 60 typical battles). The
  player places each on a skill: Aim, Reload, Bayonet (cavalry: Charge), Discipline, Stamina. The first star in a skill
  does the most and each one after it less (`Config/StatTiers`).
- Cavalry's Aim and Reload are its pistols' and carbines'.
- A good gun needs no stars. Stars ask nothing of the weapon and the weapon nothing of the stars.
- Under 2 minutes commanded gives none.
- Stars are `Config/StatTiers` tiers 1 to 5 and count in battle from the next march out. Taking over a
  bot's regiment halfway keeps the bot's skills. Bots have one star in everything.
- Every line infantry regiment has 40 men, light infantry and cavalry 20 (`Config/Catalog` men, Jeremy Dec 23).
  Stars that add men were tried and put off: new against new (`tools/sizetest`), firing, 45 beat 40 about 74% of
  the time and 50 beat 40 about 94%.
- Names by stars earned: Raw, Trained (4), Seasoned (9), Veteran (14), Elite (20).

## Arms
Weapons count in battle (Jeremy, Dec 24 11:54 PM, "build corrected"; the numbers and their sources: `docs/weapon-stats.md`).
- `Config/Arms`: which weapons there are and who may carry them. Line and light infantry share one list (14 long arms,
  4 bayonets and a foot sabre, held instead of one); cavalry has blades, pistols and an optional carbine; the dragoon musket is on both. Finishes are looks only.
- `Config/WeaponStats` is what a player is shown (scores 1 to 100, range, loading seconds, the four tiers).
  `ServerStorage/Balance` WEAPONS, `blades` and `tiers` are what the battle uses; `tests/Armoury.spec` checks they agree.
- `Lobby/Armoury`: copies by tier. One copy arms one unit type. The Standard piece a unit type is issued is free and never
  runs out. Two of one tier make one of the next (Cracked, Standard, Fine, Masterwork). A spare can be sold.
- The tab (`UI/Lobby/ArmsView`, words in `Lobby/ArmsModel`): a holder a slot, then that slot's list, his own first, edged
  and named by tier. With a list of weapons open the experience panel gives way to the picked weapon: its bars, the change
  from what the regiment carries now in green or red, the four tiers with how many he has, Combine and Sell (two taps).
  Trying on one he hasn't got leads to the packs.
- In battle (`Sim/Arsenal`): range, loading, spread, power, misfires, reach, blade; most rifles and the short guns take no
  bayonet; a plug bayonet stops the fire while it is fixed. A misfire is drawn as a flash in the pan. Bots carry Standard:
  line one of the four full-length muskets, light a military rifle.
- `tools/geartest` (tiers and stars), `tools/gunduel <weapon>` (one long arm against the line musket).

## Packs
`Config/Packs`, `Lobby/PackRules`, `ArmouryService`, `UI/Lobby/PacksView`. Prices are first guesses; the odds are Jeremy's (Dec 25).
- Foot armoury and Horse armoury, 600 gold: three weapons, each Cracked 30%, Standard 65%, Fine 5%. No Masterwork: it
  is only made, from two Fine ones. Four in a row with nothing Fine: the last card of the fifth is Fine.
- Dyer's crate 800 and Standard crate 500: one dye or finish, one emblem or pattern. One he has pays back 320 or 200 gold.
  The same pieces are still sold one by one.
- Gold can be bought for Robux, so to Roblox these are paid random items: every single chance is shown before buying
  (Odds), the guarantee and how near it is are shown, and it all happens on the server.
- `PolicyService` says whom packs may not be offered to (no answer counts as may not). They buy any weapon, Cracked to Fine, at
  a set price from the Arms tab instead (`Packs.DIRECT`).
- Selling never pays more than finding (`tests/Armoury.spec`). Nothing goes from player to player.

## Shop (`shop-*.jpg`)
- Tabs: Packs, Regiments, Dyes, Coats, Hats, Kit, Flag pieces (coats, hats and kit each on a turning soldier). The quartermaster and the Shop button open the same panel.
- Gold: light infantry 4,000, cavalry 6,000, artillery 6,000 (10,000 until Dec 26: about 55 battles), dye 1,500, hat 4,000, coat 4,000, kit 4,000, emblem 1,000.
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
- Nothing sold during a battle, no pop-up offers. (Random packs since Dec 25, for gold: above.)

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

## Player list and ranks

- Tab (hold it, or tap to keep it open), or the button beside Roblox's chat on a phone: everyone in the battle, both sides, with their regiment, kills and casualties (`UI/PlayerList`, `Lobby/PlayerListModel`). In camp it lists the players and their ranks. Roblox's own player list is off.
- The server writes workspace `Roll<regiment id>` = "unit,kills,casualties,user id" (`Lobby/Roll`, user id 0 = bot) once a second, and Player attributes `OfficerXp` and `OfficerRank`.
- Ranks (`Lobby/Ranks`): ten, lieutenant to field marshal, from the experience of all the player's regiments together. Nothing new is saved, a rank never falls, and it gives no power. The results card says when a battle earned one.
