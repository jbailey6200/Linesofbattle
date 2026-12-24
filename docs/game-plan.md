# Regiments: full game plan

> **Superseded. Written Dec 21; don't build from it.** Wrong now: 8 v 8 (it is 5 v 5, at most 4 people a side), 80/40/30 men (40/20/20), morale (off), the 10% power limit (five tiers), levels 0-10 (20 stars), Deploy screen (camp countdown), ProfileStore (our own SessionStore), tinted shirts and painted flags as written, tickets on objectives (points). Current: README, "Which document to trust".

Working title: **Regiments** (not final; an in-Roblox name search found no game with that name on Dec 21, check again before launch).

This plan builds on the research doc "Horse and musket battle game on Roblox: build and monetize plan". Where a part is a choice, it is written as: the issue, the recommended fix, what would change. Numbers marked *(estimate)* are my guesses to be tuned in playtests.

---

## 1. The game in one page

- **Pitch:** command your own regiment in 8v8 line battles, 1700 to 1820 style. Your regiment levels up, wears your colors and carries your flag.
- **Who plays:** Roblox players aged roughly 10 to 25 who like army games (Build an Army!, Command An Army, Be a General!) and history or strategy fans.
- **Session:** about 17 minutes per battle: a minute in camp, a 45 second deployment, a 15 minute battle, results, and straight into the next one in the same server.
- **Each player** controls ONE regiment: 80 line infantry, 40 light infantry, 30 cavalry or 5 guns. AI generals fill every empty slot so a battle can start with one human.
- **Each side** always has 8 regiments: 4 or 5 line, plus 1 or 2 each of light, cavalry and artillery (for example 4/2/1/1 or 5/1/1/1). The default AI template is 4 line, 2 light, 1 cavalry, 1 artillery; when a human takes a role the template shifts within those limits.
- **Officer:** you are the regiment's officer: on foot with line or light infantry, on horse with cavalry or artillery. You command and never fight.
- **Winning:** tickets are kills scored on you. Each side starts with a number set from prototype data (see 2.8; first guess 500). A side loses at 0 tickets, or has fewer tickets when the 15 minutes end. Holding objectives slowly drains the enemy's tickets.
- **No ranked or skill-matched servers.** Anyone can join any battle. Gear and skills together give at most about a 10% edge in overall fighting power (measured, not per stat; see 5.2), and much of every battle is AI, so player skill decides most fights.
- **Money:** cosmetics (uniforms, flags, officer looks), time savers (role unlocks, XP passes, a second regiment of a type), premium gear that is slightly better, an 8-week season pass and private servers.

---

## 2. Core battle rules (what the code must do)

### 2.1 Regiment stats

| Stat | Line (80) | Light (40) | Cavalry (30) | Artillery (5 guns, 4 crew each) |
|---|---|---|---|---|
| Walk speed (studs/s) | 8 | 10 | 12 (trot 20, charge 32) | 6 limbered, 0 unlimbered |
| Effective range (studs) | 150 | 220 (rifles) | 40 (carbines, MVP: none) | 400 round shot, 120 canister |
| Reload (s) | 20 | 25 | n/a | 15 |
| Melee | medium | low | high on charge | very low |
| Morale | high | medium | medium | low when engaged in melee |

*(all estimates)* Artillery hit model: round shot is a line from the gun to the aim point that skips along the ground and hits anyone in its path, so it hurts columns and deep formations most; canister is a short cone. Guns have unlimited ammunition in the MVP. Line infantry is the backbone. Light infantry shoots further and fights in loose order (harder to hit, weak in melee). Cavalry wins charges against lines in the open and flanks, but loses to squares. Artillery is strong at range and helpless if caught.

### 2.2 How a volley works

A volley is one server event, not bullets. Hits = shooters × hit chance. Hit chance depends on range, the target's formation (loose order and cover cut it), the Aim skill and the musket. Casualties come off the back ranks first, and the two flag bearers die last. The client plays smoke, flashes, sound and the falling soldiers. *(Rough rate: one 80-man volley at 100 studs kills 5 to 10.)*

### 2.3 Melee and charges

Melee is a casualty exchange every second between regiments in contact, weighted by melee stats, the charge bonus (first 3 seconds), flank or rear attacks (+50% *(estimate)*) and formation (square against cavalry wins). No per-soldier sword fighting.

### 2.4 Morale

Steady, Shaken (slower reload, worse aim), Broken (runs to the rear about 10 seconds, ignores orders, then rallies when no enemy is close). Third break or under about 15% strength = spent and counts as destroyed. Triggers: heavy losses fast, flank or rear attack, cavalry charge, artillery fire, nearby friendly regiments breaking. The Morale and Discipline skills raise the threshold.

### 2.5 Losses and respawn

Wiped or spent: a fresh regiment at your side's spawn. The camera follows the battle while you wait. A hurt regiment can march into spawn to refill a few men per second. No ticket cost beyond the kills. No paid respawns. Because respawns and refills give each side endless soldiers, tickets are what limits a side, which is why the ticket count matters so much.

**Issue: a troll can feed regiments to the enemy on purpose** (each wipe is up to 80 tickets for the other side, and battles are open).

- Fix: respawn is 15 seconds early and 30 seconds late in the battle. Only a player wiped twice within 3 minutes gets longer waits (60, then 90 seconds); the timer is shown, and it resets each battle. If one player has cost the team more than a quarter of its tickets, teammates can vote to hand that regiment to the AI. A Report button in the results screen.
- What changes: a single troll can't lose the battle alone, and normal players barely notice the rule.

**Spent regiments:** the men still standing when a regiment is spent count as half kills for tickets, so pulling out at 20% to deny the enemy tickets doesn't pay. (Log how often it happens.) A break or rout costs no tickets by itself.

**Leaving mid-battle:** the AI takes over the regiment at once. The leaver gets rewards for the time played; leaving more than 3 battles in a day pauses first-win bonuses.

### 2.6 Controls (Jeremy's list)

- Auto-fire by default; Hold Fire toggle; Fire button when held.
- Move: drag to a visible point (drag direction sets facing). Charge. Follow (the regiment follows the officer in line).
- Formations: line infantry: line, column, square. Light infantry: loose order. Cavalry: line, wedge (chevron). Artillery: limber, unlimber.
- Orders work from anywhere on the map. The minimap is look-only.
- **Mobile layout:** one thumb moves the camera; a context bar of 4 to 6 big buttons along the bottom (Fire/Hold, Charge, Follow, Formation, Halt). Dragging on the ground with one finger from your regiment sets a move order. *(To prototype first: this is the part Be a General gets wrong.)*
- **Camera and drag conflict on phones:** a drag that starts on your regiment (or its label) is an order; a drag anywhere else moves the camera. A "snap to my regiment" button brings the camera back. Labels and buttons scale for small screens; tap targets at least 48 pixels.
- **Accessibility:** sides are told apart by shape as well as color (faction flag, sash vs cockade, label), with a colorblind option that swaps the faction colors to blue and orange. A reduce-smoke setting. Short UI text, since Roblox auto-translates it.

### 2.7 Team coordination

Up to 8 humans on a side need to work together without typing. **Fix:** a ping wheel (attack here, defend here, help, cavalry coming) that marks the minimap and the world for your side, plus Roblox text chat. Voice chat stays Roblox's default (age-checked users only). **What changes:** players can plan a flank in seconds, on phone too.

### 2.8 Battle flow

1. **Deployment, 45 seconds:** each regiment places itself inside its side's deployment zone and picks a formation. AI regiments deploy by template.
2. **Battle, 15 minutes:** two or three objectives on the map (a village, a hill, a bridge). Holding more objectives than the enemy drains 1 enemy ticket every 10 seconds *(estimate)*.
3. **End:** a side hits 0 tickets or time runs out. A results screen shows kills, losses, objectives, XP and gold, and the battle honors earned (see 5.4).

**Ticket count:** with marching, reloads and breaks, a side probably loses 300 to 600 men by kills in a 15-minute battle *(estimate)*, so 1,500 (my first guess in chat) would almost never run out and every battle would end on the timer. Recommended: put tickets in one config value, start the prototype at 500, record the real kill counts in the first 10 to 20 test battles, then set tickets to about two thirds of what a typical losing side loses to kills. The ticket bar is always on screen.

**Issue: objective drain could become the main way to win** ("sit on the village"). Fix: drain is small (1 ticket every 10 seconds is at most 90 over a full 15 minutes) and only counts while you hold more objectives than the enemy; tune it so kills stay the larger part. What changes: battles are won by fighting, with objectives as the tiebreaker that forces movement.

---

## 3. Maps

### 3.1 Scale

- A soldier is about 5 studs tall. Soldiers stand 2.5 studs apart in 2 ranks, so an 80-man line is about 100 studs wide.
- A side's battle line (4 or 5 line, 1 or 2 light, guns between) is about 600 to 800 studs.
- **Playable area: about 1,600 × 1,200 studs** *(estimate)*, deployment zones 400 studs deep at each short end, about 800 studs between them. Both sides walking at 8 studs a second close that gap in about 50 seconds, and firing starts at 150 studs, so first volleys come about 40 seconds after deployment if both advance.
- Bridges and fords are narrower than a line, so regiments cross in column. Pathing uses our own grid (10-stud cells) with A*, not PathfindingService, whose agents are sized for single characters.

### 3.2 What is on a map

Keep each map to a few readable features, each with one clear rule:

| Feature | Rule |
|---|---|
| Woods | Light infantry gets cover (fewer hits taken); line and cavalry lose formation and move at half speed |
| Village or walls | Cover for infantry inside; an objective |
| Hill | Blocks line of sight; artillery on top gets +20% range *(estimate)* |
| River | Impassable except bridges and fords; fords slow to half speed |
| Fields and roads | Open ground; roads give +25% speed in column *(estimate)* |

### 3.3 Map list

- **MVP: 2 maps.** Farmland (village in the middle, a hill on one flank, a wood on the other) and River Crossing (one bridge, two fords).
- **Variety on 2 maps:** each map has 2 or 3 objective sets, picked at random, plus weather and time of day (clear, fog, rain that slows reloads, dusk). That gives around 12 variants at launch.
- **Later:** a new map every other 8-week season (snow pass, coastal town, forest clearing, ridge line). New maps are the cheapest new content because every system is reused.

### 3.4 Complexity and build budget

- Smooth Terrain for the ground and water, low-poly meshes for houses, walls, fences and trees (free Creator Store packs, scripts checked).
- **Budget per map:** under 8,000 parts *(estimate)*, no unions with high triangle counts, trees as a few shared meshes.
- **StreamingEnabled off** in the battle place: artillery shoots 400 studs and the player needs to see the whole field. This only works if the map stays light, so the budget is a hard rule. Test on a low-end phone before adding detail.
- Line of sight for AI and for "visible point" move orders uses a coarse height grid (one sample every 10 studs) built when the map loads, not raycasts every frame.

---

## 4. Customization: how it actually works

### 4.1 What a player can change

| Part | Options at launch | How it is drawn |
|---|---|---|
| Coat color | 24-color palette | Tint layer on a gray base uniform |
| Facings (collar, cuffs, lapels) | 24-color palette | Tint layer |
| Trim and belts (white, buff, black) | 3 to 6 options | Tint layer |
| Coat style | 6 to 8 base uniforms: long coat, short jacket, hunting shirt, hussar jacket, gunner coat, frock coat (more later) | Gray shirt and pants templates |
| Hat | Tricorne, bicorne, shako, mitre cap, round hat, helmet, busby, fur cap | Accessory meshes from free packs, re-uploaded under our account after license check |
| Regiment flag | Field pattern (plain, two-band, three-band, cross, saltire, quartered, border), 2 to 3 colors, an emblem from about 40 icons | Built from layered images on a flag mesh |
| Regiment name | Free text, 24 characters | Shown on the floating label as "Jeremy's 3rd Foot"; filtered through Roblox text filtering |
| Officer | Coat, hat, sword, horse color, epaulettes | Same system, on the player's avatar body |

No uploaded images (moderation risk and cost). Everything is picked from lists, so it can never break the rules.

### 4.2 Telling teams apart when colors are free

Players pick any colors, so a red regiment can be on either side. Every soldier also gets a **faction-colored sash or cockade** (small, always on), the **faction flag** is carried by one of the two bearers, and the **floating label** "Player's X" is in the faction color. These three together keep sides readable without outlines (which Jeremy rejected).

### 4.3 The pipeline

1. **Base uniforms:** an artist makes 6 to 8 gray uniform templates (shirt + pants, 585 × 559) with separate layers for coat, facings and trim. Budget: commission about $30 to $80 per template *(estimate)*, or adapt the free EddieOff1c1al packs, which already have the period details.
2. **Decided by a perf test before any art is bought (build step 0).** Three options, cheapest first:
   - **(a) Solid colors:** coat, facings and belts are separate plain parts colored from the palette. No textures. Cheapest, reads well at battle distance, less detail up close.
   - **(b) One baked texture per regiment:** the client paints the uniform once per regiment into a single image (EditableImage, if Roblox allows it for our audience) and puts it on every near soldier. Detail of (c) at the cost of (a), if EditableImage is usable.
   - **(c) Tinted layers:** uniform layers as Texture objects that Roblox tints with a color (coat, facings, trim on a gray base), the same trick the free Advanced Classic Clothing module uses (check its code and license). Most flexible, but each layer is its own Texture instance (3 layers × 6 body parts = 18 extra instances per soldier) and the 585 × 559 template must be cut into per-body-part images (over 100 uploads for 6 styles).
   - **In every option, no Humanoids on soldiers.** Roblox only draws Shirt and Pants on a Humanoid rig, and hundreds of Humanoids would sink a phone, so a soldier is an avatar-shaped set of plain anchored parts (head, torso, 4 limbs).
3. **Instancing:** one soldier is built per regiment when the battle starts, and the client clones it for every near soldier. Far soldiers are one simple mesh tinted with the coat color.
4. **The officer** is the player's own avatar body wearing real Shirt and Pants made from the same templates, because there is only one per regiment.
5. **Data:** a regiment's look is a small table (style id, three color ids, hat id, flag recipe, name). About 100 bytes, sent once when the battle starts.

### 4.4 The editor (in the camp)

A Barracks screen: a soldier on a turntable plus a small block of 12 soldiers behind it, so the player sees how the color reads from a distance. Tabs: Uniform, Hat, Flag, Name, Gear, Skills. Every option shows whether it is owned, its gold price, or "Premium" with its Robux price. Changes save at once.

---

## 5. Progression and retention

### 5.1 The layers

| Layer | Length | What it gives |
|---|---|---|
| Battle | 15 min | Kills, objectives, gold, XP |
| Daily | 1 to 3 battles | First win bonus, 3 daily orders |
| Weekly | a week | Weekly orders, weekly leaderboards |
| Season | 8 weeks | Season pass, new map or uniform set |
| Long term | months | Officer rank, regiment veterancy, role unlocks, collections |

### 5.2 Regiment skills (use-based)

Six skills grow by doing the thing, as Jeremy asked: Aim (hits landed), Reload (volleys fired), Stamina (distance marched), Morale (surviving heavy fire and charges), Discipline (holding formation under fire), Melee (melee fought). Each skill has 10 levels of 0.5% *(estimate)*, so a maxed skill is +5%. Gear adds up to +5%. **Total edge from skills and gear is capped at about 10%**, which is Jeremy's variance rule.

**Issue: small bonuses stack.** +5% aim and +5% faster reload together are about +10% firepower, and adding morale and melee pushes a maxed regiment past 10%. **Fix:** the cap applies to overall fighting power, measured by the headless sim (a maxed regiment against a new one, many times over), not to each stat. Per-stat numbers are scaled down until a fully maxed and geared regiment wins about 55% of even fights *(estimate of what "10%" feels like)*. **What changes:** the 10% promise is true and checkable.

AI regiments use mid-level stats on both sides, so no human ever faces a boosted side.

Skill XP grows fast early and slows later (level 1 in one battle, level 10 after roughly 60 to 80 battles of that role *(estimate)*).

### 5.3 Officer rank (account level)

XP from every battle raises the officer rank: Ensign, Lieutenant, Captain, Major, Lieutenant Colonel, Colonel, Brigadier, General, then numbered General levels. Rank shows on the floating label and the camp name tag. Ranks unlock cosmetic rewards (officer coats, horse colors, flag fringes), never power.

### 5.4 Battle honors

Era-appropriate and free: when a regiment does something notable (wins 10 battles on Farmland, breaks 3 regiments in one battle, holds a square against cavalry), the battle's name is stitched onto its flag as an honor. Honors are the long-term show-off item that money cannot buy, which keeps the free path proud.

### 5.5 Daily and weekly

- **First win of the day:** double gold and XP.
- **3 daily orders** (one easy, one medium, one role-specific), for example "Win a battle", "Fire 30 volleys", "Break a regiment with a charge". 1 free reroll per day. *(Merge's quest system can be reused: RetentionConfig, QuestService.)*
- **7-day login calendar** that pauses (never resets) on a missed day.
- **Weekly orders:** 5 bigger goals for a uniform or flag piece.
- **Weekly leaderboards** (kills, wins, honors). Boards only, no ranked matchmaking.

### 5.6 Brigades (clans, after soft launch)

- Free to join; 249 Robux to create one (or 25,000 gold, so it is not Robux-only).
- Up to 50 members, a tag on the label ("[42nd] Jeremy's 3rd Foot"), brigade colors that members can apply, a shared camp tent and a brigade treasury that members fill with gold for brigade upgrades (a veteran gold sink).
- Brigade members in the same server are put on the same side; parties can be up to 8 (a full side).
- Weekly brigade leaderboard (total wins, honors). Brigade battles are private servers (brigade vs brigade), which pay reduced gold.

### 5.7 Unlocks

- Everyone starts with line infantry.
- Light infantry: about 6,000 gold (roughly a week of casual play). Cavalry: about 18,000 (2 to 3 weeks). Artillery: about 30,000 (about a month). Or Robux (section 6).
- One regiment per type; a second regiment of a type for Robux (for different looks and gear setups).

**Issue: ads sell cavalry charges and cannons, but new players only get line infantry for weeks.** **Fix (keeps Jeremy's long unlocks):** the guided first battle lets the player try a cavalry charge and fire a gun; each locked role has 3 free trial battles; and a "role of the week" is free to everyone for that week. **What changes:** players feel every role in the first days, which makes the unlock something they want rather than something they never saw.

### 5.8 Gold economy *(estimates, to tune)*

- **Income per battle:** 100 base + 1 per 2 kills + 50 per objective held at the end + 50% if you win. A typical battle pays about 200 gold. First win of the day doubles it.
- **Casual player (3 battles a day):** about 800 to 1,000 gold a day with dailies.
- **Sinks:** gear (500 to 15,000), role unlocks (above), cosmetic items bought with gold (300 to 5,000), regiment renames (500), recolors and new flags (200 each).
- **Veteran sinks** (after about 4 to 6 months a player has bought everything): a rotating gold-only shop each season (limited uniforms and flag pieces), a per-role honors shop (needs battle honors plus gold), brigade treasury upgrades (banner, camp tent, brigade colors), and "re-enlist" for maxed regiments (reset skills for a permanent veteran badge and flag border). Model the gold economy in a spreadsheet through month 6 before building step 6.
- One currency only (gold). Robux buys items directly or gold packs. No second premium currency: it is simpler and avoids the paid random items rules.

### 5.9 First session (the most important 10 minutes)

1. Spawn in the camp, see big regiments in many colors on the parade ground (it shows the game in one look).
2. Straight into a 5-minute **guided first battle**, run locally on a small field next to the camp (no loading): move, volley, form square against a cavalry charge, try one cavalry charge and fire one gun, win.
3. Right after the win: **name your regiment and pick its colors.** This is the ownership moment.
4. Then the next battle in the same server, with a "your first battles" order chain (3 battles, each paying a starter cosmetic).

**Issue:** army games often lose new players who don't understand why they lost. **Fix:** after each of the first 5 battles, the results screen shows one tip based on what happened ("Your regiment was flanked: face the enemy"). **What changes:** fewer players quit after a confusing loss.

---

## 6. Monetization

### 6.1 Rules we keep

- No paid power over about 5% from gear, and the total edge cap of 10% covers paid items too.
- No paid random items (no chests for Robux). Everything is bought directly, which keeps us clear of the odds-disclosure and restricted-user rules.
- No paid respawns, refills or ticket boosts.
- Every paid look has a gold-only alternative of similar quality.

### 6.2 Products at launch (6, then grow)

| Product | Price (Robux) | Notes |
|---|---|---|
| Welcome pack | 49 | Shown once after the 3rd battle: a premium hat + 500 gold |
| Starter pack | 149 | Officer coat, flag emblem set, 1,500 gold, 3 days of double XP |
| Unlock light infantry / cavalry / artillery | 349 / 599 / 799 | Saves 1 to 4 weeks |
| Double XP pass | 349 | Permanent game pass |
| Uniform and flag sets | 99 to 399 | Themed sets (Guard, Hussar, Highland, Rifle) |
| Gold packs | 49 / 99 / 249 / 499 / 999 | 700 / 1,500 / 3,700 / 7,500 / 15,000 gold (about 15 gold per Robux) |

**One gold rate:** gold packs are about 15 gold per Robux. Role unlocks sell below that rate, so buying gold is never a cheaper way to unlock a role (light 6,000 gold ≈ 400 Robux, sold at 349; cavalry 18,000 ≈ 1,200, sold at 599; artillery 30,000 ≈ 2,000, sold at 799) because they are the main time saver.

**Later:** Commander pass (299: second loadout slot, custom camp emotes), second regiment slot (299), premium gear (199 to 499), season pass (399), brigade (clan) creation (249), private servers (about 100 per month).

### 6.3 Season pass

**8-week seasons**, alternating a map season and a uniform season, so a solo developer can keep up (a map needs terrain, objective sets, a path grid, sight lines and balance). Build the first season's content before launch and the second during it. A map checker script (part count, path grid, sight lines, every objective reachable) lets Claude validate each new map. 30 tiers, tuned so a 3-battles-a-day player finishes about 80% of the free track. Free track: gold, one uniform piece, flag emblems. Premium track (399): a full themed uniform set, a unique officer horse, a flag fringe, gold back roughly equal to a third of the price. XP from battles and orders. 

### 6.4 Other income

- **Roblox subscriptions** (monthly, auto-renewing): check whether a "Commander" subscription (daily gold, monthly uniform piece) fits better than the one-time season pass.
- **Creator Rewards** (Roblox pays creators based on engagement of eligible players): long 20-minute sessions help here.
- **Rewarded video ads** (needs 2,000 unique visitors a month): watch an ad to double one battle's gold, 3 times a day. Never random.
- **Private servers:** for brigades and friend groups.

### 6.5 What revenue could look like *(illustrative, not a forecast)*

Formula: monthly players × share who pay × average spend × 70% kept × 0.0038 dollars per Robux. Assumptions: 3% of monthly players pay (GameAnalytics median 3.8%, applied here to monthly players, not daily); average spend 300 Robux (most buys are 49 to 399).

| Case | Monthly players | Payers | Robux kept | Dollars a month |
|---|---|---|---|---|
| Low (like Be a General, about 150 online) | 5,000 | 150 | 31,500 | about $120 |
| Mid (about 1,000 online) | 40,000 | 1,200 | 252,000 | about $960 |
| High (like Command An Army, about 2,700 online) | 110,000 | 3,300 | 693,000 | about $2,600 |

Plus Creator Rewards and rewarded ads on top. Monthly-player counts per online player are my rough ratio (about 33 to 41 monthly players per average online player).

**Costs before launch:** uniform templates $180 to $640 if commissioned (or free packs), ads $70 for the soft launch (then $300 to $1,500 for a real push), plus any contractors. DevEx needs at least 30,000 earned Robux to cash out. Break-even on a $1,000 spend is one to two months in the mid case and never in the low case.

**Lesson:** money follows player count, so retention, the AI and marketing matter more than prices. Treat the first months as building the audience.

---

## 7. Lobbies, servers and matchmaking

### 7.1 Recommended for launch: one place, battle servers that keep running

**Issue:** a separate lobby place means a teleport to every battle and back (15 to 40 seconds each on phones), a matchmaker, MemoryStore match records and profile handoffs between places. On Merge, the lobby and arena places cost a lot of time (scripts copied into 4 places, profile lock bugs, teleport tests). At launch player counts (likely 100 to 1,000 online) a 40-player lobby would also look empty.

**Fix:** for launch, the game is **one place**. Each server holds up to 16 players and runs battles back to back:

1. **Camp (about 60 seconds between battles):** a small army camp next to the battlefield: barracks tent (the editor), quartermaster (gear and shop), orders board, flag pole with your regiment's colors, and a parade ground where everyone's regiments stand in their uniforms. The barracks and shop are also menus you can open any time.
2. **Deployment (45 seconds), battle (15 minutes), results (20 seconds),** then back to camp, and the next battle starts with a new map or variant. "Play again" is automatic: you just stay.
3. **Joining:** Roblox's normal server matchmaking puts players into servers that have room (custom matchmaking can prefer servers in camp or early in a battle). A player who arrives mid-battle can take an AI regiment's slot in the first 10 minutes (with a fresh regiment at spawn, so nobody inherits a wreck), otherwise they watch and wait in camp for the next battle.
4. **Friends:** joining a friend puts you in their server (normal Roblox join), and parties sit on the same side.
5. **Private battles** are Roblox private servers of the same place: the owner sets map, AI slots, tickets and time. They pay reduced gold and skip leaderboards (stops farming).
6. **Tutorial:** new players start their first battle as a local, single-player sim inside the same server (the shared combat code runs anywhere) on a small field beside the camp, so the first real battle needs no extra load.

**What changes:** no teleports, no matchmaker, no cross-place profile handoff, one set of scripts. Weeks of work and the most fragile parts of Merge are avoided, and a server always has something going on.

**Later, only if player counts need it:** a social lobby place with teleports to reserved battle servers (the design below), once data shows servers are too often near-empty or players want a big hub.

### 7.2 Slots and sides

- Each side has 8 regiments: 4 or 5 line, and 1 or 2 each of light, cavalry and artillery (Jeremy: at least 4 line). Humans get role slots first come first served; AI takes whatever is left.
- At launch most players only own line, so up to 5 humans per side can play line. If more line-only players are waiting, they go to the other side, use a free trial battle of another role (5.7), or take the next battle.
- **No skill or power matching** (Jeremy). Sides are filled alternately so friends and new players spread out (parties stay together).
- **Skirmish vs AI** is a private battle (7.1 item 5) for up to 4 friends against AI: 8 minutes, smaller map. Pays less but counts for orders. Public servers already fill empty slots with AI.

**Issue: at launch most battles will be 1 to 3 humans and 13 to 15 AI regiments,** so the AI is most of the game. **Fix:** AI quality gets its own milestone and gate in the build order (step 2): AI must hold a line, use cover, form square, flank with cavalry and retreat to refill, and a human must not be able to beat it with one trick. **What changes:** the game is fun with few players, which is what decides whether it ever gets many.

### 7.3 The later lobby design (for reference, not built at launch)

- Lobby place (40 players) + battle place (16). The lobby reserves a battle server and writes the match record to a MemoryStore hash map keyed by the reserved server's private id (expires after 45 minutes); the battle server reads it by `game.PrivateServerId`, never from client data, and sends back anyone not on the list.
- One global MemoryStore queue for all lobbies, with one lobby acting as matchmaker under a 10-second lease (another takes over if it stops renewing), and a local fallback. Quota (1,000 + 120 × players online requests a minute) is plenty.
- ProfileStore in both places with one schema version; save and release before every teleport; retry loading for 15 seconds. ProcessReceipt as shared code in every place. Reconnect within 5 minutes.
- Shared code through Rojo and git (or Packages), never copied by hand.

---

## 8. Technical plan

### 8.1 Server simulation

- Ticks at 10 per second. State per regiment: center position, facing, formation, strength, morale state, reload timer, current order, target. 16 regiments per battle, always (humans + AI).
- Soldiers are not server objects. The server tracks counts and which slots died.
- Movement: the regiment center follows a path (A* on the 10-stud grid from 3.1 for the center around rivers and woods, simple steering for the rest). Turning is a wheel around the regiment's end.
- **AI generals:** a simple utility AI: pick a target or objective, keep the line, form square when cavalry is near, pull back to refill when weak. One difficulty, never scaled to player power.

### 8.2 Network

- Per regiment update: about 40 bytes, 10 times a second: about 6.4 KB/s for 16 regiments plus event overhead, well under Roblox's limits. All regiments go in one packed buffer per tick. Death events are lists of slot numbers.
- **Full snapshot** for players who join or reconnect: every regiment's state plus an alive bitmask (80 bits for line), morale and current order.
- **Fog of war: none in the MVP.** Everyone sees every regiment (the reference game does the same, and it keeps the code and the minimap simple). Hills only block shooting and AI sight, which the server checks.
- Unreliable remote events for position updates, reliable for deaths, orders and morale changes.
- Orders from the client are small intents (order type, target point, facing).

### 8.3 Client rendering

- Each client builds soldier slots from the formation and fills them with soldiers. Near soldiers are blocky avatar bodies (anchored parts, no Humanoid) with hat and musket. Far soldiers are a single mesh each.
- **Animation without Motor6Ds:** about 8 poses (march, stand, aim, fire, reload, charge, fall, dead) are stored as part offsets. Each regiment runs one clock, so every soldier in it is "soldier position × the cached offset for this pose and frame". All parts move in one BulkMoveTo call per frame. Near soldiers animate at 30 Hz, mid-range at 15 Hz, far ones not at all.
- **Near soldier count:** 100 to 150 on phones, 300 on PC *(estimates, set by the prototype)*. With about 8 parts each that is 800 to 2,400 moving parts.
- Instance budget for a phone with streaming off: map under 8,000 parts + near soldiers about 1,200 parts (plus up to about 2,700 Texture instances if option (c) is used) + far meshes about 900 + effects. This is tight, so the step-0 test on a low-end phone (target: a 3 GB Android) is the gate for everything else.
- Quality tiers: low (phones), medium, high; they change the near-soldier count, animation rate and smoke detail.
- Targets: 60 fps desktop, 30 fps mobile, under 500 MB memory on mobile.

### 8.4 Code structure

- Rojo + git. Modules: Config, RegimentSim, Combat, Morale, AI, Formations, Net, Camp, Shop, Progression, Tutorial.
- **Rule from day one:** Combat, Morale, AI and Formations use no Roblox APIs (plain Luau with vectors passed in), so the headless sim and the tutorial can run them anywhere.
- Data: ProfileStore (session locking), one place, so no handoffs. ProcessReceipt in one shared module with a purchase history (idempotent).
- **Headless balance sim:** the same Combat and Morale modules run outside Roblox (Luau CLI) to fight thousands of AI-vs-AI battles and check role balance. Merge's balance runner is the model.

---

## 9. Security

| Issue | Recommended fix | What would change |
|---|---|---|
| Players send fake orders for other regiments | Server checks the sender owns the regiment on every order | No hijacking |
| Order spam to lag the server | Rate limit: 4 orders a second, burst 10; drop and log extras; kick after repeated abuse | Server load stays flat |
| Bad payloads (NaN, positions off the map, unknown enums) | Type and range check every field; clamp points to the map; reject unknown values | No crashes from malformed data |
| Fake hits or kills | Clients never report hits; all combat is server-side | Damage hacks do nothing |
| Faked teleport data (only if the later lobby place is built) | Match record lives in MemoryStore, written by the lobby server; the battle server ignores client teleport data | No joining the wrong side or stealing loadouts |
| Currency or item duplication | ProfileStore session locks; rewards written once per match id; ProcessReceipt idempotent with a purchase history | No dupes |
| AFK farming | Rewards need participation (orders given, damage done); AFK over 90 seconds hands the regiment to AI and cuts rewards | Farming is not worth it |
| Private server farming | Custom battles pay reduced gold and skip leaderboards | Boards stay fair |
| Offensive regiment names | When a name is set, filter it once on the server for broadcast (`TextService:FilterStringAsync`, then the non-chat broadcast result) and cache that for the server; keep the raw name so it can be re-filtered if rules change. Same for brigade names | Safe for all ages |
| Repeat offenders (feeding, hate flags, abuse) | Reports go to a simple review list (a DataStore the developer reads); penalties: a warning, a 24-hour ban from public battles, then a permanent ban, using Roblox's ban API | Bad actors leave, and reports lead somewhere |
| Exploited officer avatar (speed or teleport hacks, dragging a regiment in Follow) | Server checks officer movement each tick: max speed, no jumps across the map; Follow uses the server's copy of the officer position, clamped | Hacks can't move a regiment faster than it can march |
| Orders in impossible states (broken, deploying, dead, limbered guns firing) | Server checks the regiment's state before every order and ignores invalid ones | No order exploits |
| Offensive flags | Emblems come from a curated list of about 40 period icons (no free drawing); review combinations that could form hate symbols before launch | No offensive flags in battles |
| Chat abuse | TextChatService with Roblox filtering, a Report button, and block lists | Normal Roblox safety |
| Config readable by clients | Balance numbers, AI and economy tables in ServerStorage; clients only get display data | Harder to reverse the game |

Content: fill in the Roblox maturity and compliance questionnaire early (muskets and war, no blood), and keep ads to audiences Roblox allows.

Roblox's Server Authority feature (2026) mostly protects character physics. Here only the officer avatar is player-moved (checked as in the table), and all combat is server-side, so we don't need it.

---

## 10. Scalability

- **Per battle:** 16 players, about 1,000 drawn soldiers per client. Server CPU is light (16 regiments at 10 ticks a second). The real limit is the client, so the first prototype must test 1,000 soldiers on a low-end phone.
- **Many battles:** each server is one battle (16 players); Roblox starts as many as needed.
- **Data:** one profile per player (about 5 to 10 KB), saved on leave and every few minutes.
- **MemoryStore:** not used at launch (only the later lobby design in 7.3 needs it, far under its quota).
- **Failure handling:** if a server crashes, rewards for that battle are lost (accepted for MVP); later, save a running reward total every 2 minutes.

---

## 11. Marketing and marketability

### 11.1 The market

| Game (Dec 21, 2026) | Players online |
|---|---|
| Build an Army! | 11,070 |
| Musket Defender | 4,420 |
| Command An Army | 2,733 |
| Be a General! | 175 |
| Napoleon: Command Armies | 138 |
| Napoleonic Wars | 88 |

Army-command games have a real audience on Roblox, but the horse and musket line battle space is small and has no strong game. That is the opening: the top musket games are small, so a well-made one can lead the niche. The risk is that the niche stays small; the hook must sell "command an army" first and the era second.

### 11.2 Hook and store page

- **Hook:** "Command your own regiment in 8v8 battles." Show a long line firing a volley in smoke, a cavalry charge hitting a square, a flag with battle honors.
- **Icon:** one soldier's face under a tall hat, smoke behind, no text. **Thumbnails:** volley, charge, square, your custom colors.
- **Title:** short and searchable, for example "Regiments: Musket Battles". Avoid names of existing games (Blood and Iron, Guts & Blackpowder).

### 11.3 Launch

- Soft launch with Roblox ads at $7 a day for 10 days ($70) to check retention before spending more (the Merge plan).
- Short videos (TikTok, YouTube Shorts): the cavalry-into-square moment, a 16-player volley, a regiment's colors being designed. Real gameplay only.
- History and strategy Roblox creators: give them private battles with their viewers.
- Update rhythm: a new map or uniform set each 8-week season.

### 11.4 Analytics to log from day one

Battle length, the ticket curve over time, kills and losses per role, how each battle ended (tickets, time, objectives), players who quit before the first volley, tutorial steps, time spent in camp, how often a line-only player found no slot, share of ticket loss from objective drain vs kills, frame rate by device. Merge's Telemetry wrapper and funnels can be reused.

### 11.5 What to measure in soft launch

| Metric | Target *(my targets)* | Why |
|---|---|---|
| Finish the tutorial battle | 80% | Shows the controls work |
| D1 retention | 15% or more | GameAnalytics median for big games is 10.3% |
| D7 retention | 4% or more | Median 1.6% |
| Battles per session | 2 or more | Shows the loop pulls players in |
| Average session | 25 minutes | Long sessions help Creator Rewards |
| Payer rate after 30 days | 3% or more | Median 3.8% |

---

## 12. Build order

Each step ends with something Jeremy can play. Riskiest assumption: 1,000 animated soldiers at 30 fps on a cheap phone, and AI good enough that a battle of mostly AI is fun. So those are tested first.

0. **Perf test (a few days):** a throwaway place with 1,000 soldiers in 2 regiments of different colors, moved with BulkMoveTo, comparing solid colors against textures, on a 3 GB Android. Decides the art pipeline (4.3) before anything is bought.
1. **Battle prototype (about 2 to 3 weeks *(estimate)*):** one map, 1 human regiment against AI, line infantry only, volleys, morale, controls on PC and phone. **Gate:** is commanding one regiment fun?
2. **8v8 with AI fill and the 1,000 soldier test:** all four roles, AI generals, tickets, objectives. **Gates:** 30 fps on a low-end phone (about a 3 GB Android), and AI good enough that a 1 human + 15 AI battle is fun. Record kill counts to set the ticket number.
3. **Camp, server loop and data:** camp between battles, back-to-back battles, join in progress, ProfileStore, rewards.
4. **Tutorial and first session:** guided first battle on the field beside the camp, the starter order chain, tips after losses.
5. **Customization:** base uniforms, colors, hats, flags, names, editor.
6. **Progression and economy:** skills, gear, officer rank, unlocks, dailies, honors (after the 6-month economy spreadsheet).
7. **Shop and launch products,** policy checks, analytics funnels.
8. **Soft launch,** then the season pass, brigades and private battles. The social lobby place, global queue and subscriptions only if data asks for them.

**Realistic timeline:** about 14 to 20 weeks of part-time work to soft launch *(estimate)*, with Claude writing most code and Jeremy testing, building in Studio UI where needed and making the calls.

### Decided for later (Jeremy, Dec 22)

Logged now, built later:

- **No climbing your own men.** Walking into your soldiers must not let the player climb onto them.
- **The player's own kit:** a telescope, a pistol and a sword, each usable in first or third person.
- **The player can be hurt.** He is not a target for ranged fire, but a ball can still hit him if he stands in the wrong spot. That needs life points and a hitbox. In melee he can be hit if he gets close to a unit.
- **A minimap,** at some point (look-only, as above).
- **When the officer is down (respawn):** he goes back to the rally point (camp), and his regiment makes an orderly retreat towards him. It doesn't rout and it doesn't stand where it was. This is part of the respawn work, which is on hold until after cavalry.

---

## 13. Open questions for Jeremy

1. Should "Follow" mean the regiment follows the officer as the player walks him, or follows a friendly regiment?
2. Are the 1,600 × 1,200 stud map size and 15 minute battles right, or should battles be shorter on mobile?
3. Join in progress (taking an AI slot with a fresh regiment in the first 10 minutes): yes or no?
4. Are free trial battles and a "role of the week" OK alongside the long unlocks?
5. No fog of war in the MVP (everyone sees every regiment): OK?
6. One place with back-to-back battles and a camp (no separate lobby) for launch: OK?
7. Seasons of 8 weeks instead of calendar months like Merge: OK?
8. Name: keep "Regiments", or pick another?

---

## Sources

- Research doc (same thread): https://claude.ai/artifact/SuqycKd6aTM6d1PSUsq2ui
- Roblox memory stores limits: https://create.roblox.com/docs/cloud-services/memory-stores (for the later lobby design)
- Roblox custom matchmaking: https://create.roblox.com/docs/matchmaking/customize-matchmaking (preferring servers in camp or early in a battle)
- Roblox Server Authority: https://about.roblox.com/newsroom/2026/07/creating-responsive-cheat-resistant-games-roblox-server-authority
- Total War morale states: https://totalwarwarhammer.gamepedia.com/Break
- Total War: Arena losses: https://www.gamepressure.com/total-war-arena/unit-mechanics-and-tips/zaaa62
- Benchmarks and DevEx: project memory (GameAnalytics, Roblox DevEx rate checked Dec 19)
