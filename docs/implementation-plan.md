# Regiments: implementation plan

> **Superseded. Written Dec 21; don't build from it.** Wrong now: 8 v 8 (it is 5 v 5, at most 4 people a side), 80/40/30 men (40/20/20), morale (off), the 10% power limit (five tiers), levels 0-10 (20 stars), Deploy screen (camp countdown), ProfileStore (our own SessionStore), tinted shirts and painted flags as written, tickets on objectives (points). Current: README, "Which document to trust".

*Draft 5, final for now: revised after a Sonnet review, a Fable review (40 findings fixed) and an Opus review (30 findings fixed); adds battlefield systems (7B), assets (8B), the customizer (9B), the flag designer (9C), maps (10B) and experience and buffs (11B).*

How to build the game in [Regiments: full game plan](https://claude.ai/artifact/SzhFqVao755Gxc6HMQyGtH), step by step. It follows Jeremy's Roblox skill (`/mnt/project-files/roblox-game-skill/`, all 24 files read for this plan) and fresh research from Dec 21, 2026. Where this plan departs from the skill, it says so and why.

**How to read it:**

- Part 1 has the decisions to lock and what changed since the game plan.
- Parts 2 to 12 are the build spec: tools, files, data, network, simulation, battlefield systems (7B), rendering, assets (8B), UI, customizer (9B), flag designer (9C), match flow, maps (10B), economy, experience and buffs (11B), social, security, tests.
- Part 13 is the milestone list with tasks and pass/fail gates. Part 14 lists the risks. Part 15 holds the open questions.

Numbers marked *(estimate)* are starting values to tune. Facts marked *(unverified)* came from search snippets, not pages we could read.

---

## Part 1. Decisions and changes

### 1.1 Locked by Jeremy (not reopened here)

- One regiment per player: line 80, light 40, cavalry 30, artillery 5 guns. Up to 8v8. AI fills every empty slot.
- Each side: at least 4 line; 1 or 2 each of light, cavalry and artillery.
- The officer only commands: on foot with infantry, mounted with cavalry and artillery.
- Tickets are kills scored on you.
- Open lobbies with no ranked play. The edge from skills and gear is capped near 10%.
- Team label: a floating "Player's X" in the faction color. No outlines.
- The minimap is look-only. Orders work from anywhere.
- Regiments auto-fire by default, with hold fire and manual fire.
- Flag bearers die last.
- The setting is loosely 1700 to 1820. No real nations; players pick their own colors.
- Long role unlocks, or Robux. One regiment per type; a second one costs Robux.
- Free Creator Store assets first.
- Start with standard Roblox characters, like Be a General, and test them before choosing anything fancier.

### 1.2 What the new research changed

| Finding | Source | What changes in the build |
|---|---|---|
| 80% of Roblox daily players are on mobile (Roblox 2024 annual report) | PocketGamer.biz, Apr 2025 | Phones are the main target, not an extra. The step-0 performance test runs on a cheap Android first |
| About 400 custom NPCs (AnimationController, no Humanoid) ran at 40 to 50 fps on PC; going toward 1,000 roughly halved the frame rate | DevForum "400 Custom NPCs with Animations", Aug 2026 | 1,000 full Humanoid soldiers on a phone is the highest risk in the project. Step 0 tests Humanoids, AnimationController rigs and anchored parts at 250, 500 and 1,000 soldiers |
| A "Lightweight NPCs" framework: server thinks at 10 Hz, replicates at 2 Hz, culls at 500 studs, clients move the NPCs; 300 NPCs used about 13 KB/s | DevForum, Jan 2026 | Confirms our approach: the server simulates regiments, and clients draw and move the soldiers |
| The skill says to keep visible parts under 10,000, and 30 to 50% fewer on mobile | Skill: performance-optimization.md:36-40, 380-383 | Map budget cut from 8,000 to **5,000 parts** |
| Clothing (Shirt, Pants) only shows on Humanoid rigs | Roblox behavior; skill animation-vfx.md | If Humanoids fail the test, uniforms come from part colors or a baked texture |
| EditableImage and EditableMesh fail in published games unless "Allow Mesh / Image APIs" (Studio) or "Enable Mesh / Image APIs" (Creator Dashboard) is turned on; clients have a strict memory budget | Roblox EditableMesh docs | Baked-texture uniforms (option b) need that setting and a memory check on phones |
| Discovery ranks games by play-through rate, first-play bounce (leaving under 60 s counts against you), play days in the first 28 days, playtime (capped at 60 minutes per user per day) and intentional co-play | Roblox discovery docs; June 2026 newsroom post | The first 60 seconds must hook. Reward coming back on separate days rather than long sessions. Reward playing with friends |
| Chat needs an age check since January 2026, and users can only chat with nearby age bands | Roblox newsroom, Nov 2025 | Team play uses pings, quick-chat lines and emotes. Text chat is extra |
| Creator Rewards: 5 Robux a day for each active spender who plays 10+ minutes (if we are one of the first 3 games they open that day); 35% of a referred new user's first $100 over 60 days, but only if the game averages 100+ daily players | Roblox Creator Rewards docs | 100 daily players is the first business target. Every share link and the referral banner matter |
| Subscriptions: from 49 Robux a month; no Bronze/Silver/Gold tiers; benefits can't be taken away mid-term | Roblox subscriptions docs | One stackable "Commander" subscription instead of several passes |
| Rewarded video ads: 2,000+ monthly visitors, a 13+ ID-verified publisher, and the reward must be a developer product we also sell | Roblox rewarded video docs | The ad reward is a "Battle Gold Boost" product that is also sold for 25 Robux. Not "free double gold" |
| Managed Pricing (regional prices and price tests) is on by default; prices must not be hard-coded | Roblox managed pricing docs | The shop reads every price from MarketplaceService |
| Private (VIP) servers cost the player Robux. Reserved servers are free and made by our code | Skill multiplayer-networking.md:1487-1500 | Skirmish vs AI and brigade battles use free reserved servers of the same place. Paid private servers stay a product for groups |
| Maturity labels: realistic settings and human targets push the rating up; Minimal and Mild reach ages 5 to 15 | Roblox content maturity docs | Aim for **Mild**: no blood, soldiers fall rather than die graphically, stylized look. Fill in the questionnaire honestly at step 7 |
| Blood and Iron (first-person Napoleonic) peaked at 2,034 players online in April 2025 and sells only cosmetic passes at 45 Robux each | Rolimons; Roblox game page | Proof that musket fans pay for looks without pay to win. Cosmetics lead our shop |
| Command An Army sells gacha squads (50 gems per summon) and level-gated squad size | allthings.how guide, Dec 2026 | We do the opposite, with no random paid items. That is a selling point to put on the store page |
| GameAnalytics 2025: for games with 25+ minute sessions, median D1 is 10.8% and the top quarter reaches about 12 to 14%. D7 median is 1.8%, top quarter about 2.9% | GameAnalytics 2025 Roblox report | Our soft-launch bar (D1 15%, D7 4%) is above the top quarter. It is a stretch goal, not a pass/fail line. The pass line is D1 12%, D7 3% |
| The skill uses ProfileService code samples; ProfileStore (its successor) has a different API | Skill datastore-persistence.md; SKILL.md:119 | Use ProfileStore, with its own API (`StartSessionAsync`, `EndSession`), and don't copy the skill's ProfileService samples |
| Knit is deprecated upstream; the skill offers Knit or manual wiring | Skill tooling-ecosystem.md; common knowledge | Use our own bootstrapper with `init()` then `start()` (skill architecture-patterns.md:522-534) |

### 1.3 Where this plan departs from the skill, and why

1. **StreamingEnabled off** (the skill says to turn it on). Artillery reaches 400 studs and the whole field must be visible. To make up for it, the map budget drops to 5,000 parts.
2. **Rojo is the source of truth.** The skill's MCP flow writes `Script.Source` directly. Here the Studio MCP is used only to read the place and to run playtests, never to write scripts, so git and Studio can't drift apart. This was the biggest pain on Merge.
3. **No genre template.** The skill has no strategy or RTS template, so we use its universal scaffold plus our own design (new-game.md:52 "Custom").
4. **Shop purchases use RemoteEvents with a reply event**, not the skill's RemoteFunction example, which its own security audit flags (security-audit.md:147).
5. **The skill's InventoryManager is not used.** It keeps a separate DataStore without session locking (inventory-systems.md:947), which breaks the skill's own SE-1 rule. All player data lives in one ProfileStore profile.

---

## Part 2. Tools and working setup

### 2.1 Toolchain (pinned)

| Tool | Version | Use |
|---|---|---|
| Rokit (or Aftman, as the skill says) | latest | Installs and pins the tools below |
| Rojo | 7.4.4 (skill pin; check for a newer 7.x) | Syncs `src/` into Studio |
| Wally | 0.3.2 | Packages |
| Selene | 0.27.1 | Lint (`std = "roblox"`, `undefined_variable = "deny"`) |
| StyLua | 0.20.0 | Format (tabs, column width 120, double quotes) |
| luau-lsp | latest | Type checking with `--!strict` |
| Lune | 0.8.9 | Headless tests and the battle simulator |

Packages (Wally): ProfileStore, Trove (connection cleanup, SE-4), Signal, Promise. **No Knit.** No UI framework: plain instances plus a theme module, as the skill's GUI guide does. Check each package's latest version when setting up.

### 2.2 Repo and workflow

- A private GitHub repo `regiments`. Branches: `main` (always playable), `feature/*`. Tag every soft-launch build.
- **CI on every push** (GitHub Actions, the skill's pipeline from tooling-ecosystem.md:593-682): Selene, a StyLua check, `luau-lsp analyze`, Lune tests and `rojo build` to a test place file.
- **How Claude works:**
  - Claude writes code in the repo in a cloud session and pushes branches.
  - Jeremy's PC runs `rojo serve` and Studio with the Rojo plugin.
  - A Remote Control session on the PC syncs the code, runs playtests through the Studio MCP and reads the output. This replaces Merge's one-Studio-editor bottleneck.
- **What Jeremy does by hand in Studio:**
  - Create the place and turn on API services.
  - Publish.
  - Create game passes and developer products (pasting their ids into `Config/Products.luau`).
  - Drop in Creator Store assets that Claude has picked.
  - Each task in Part 13 lists his clicks.
- **Studio safety** (skill mcp-orchestration.md:306-330): check the Studio mode before acting, never edit during a playtest, set a waypoint before bulk changes, and never clear a service without asking.
- **Who owns what (place vs Rojo):** the place file owns Terrain and the map prop folders. They are authored in Studio, versioned by Studio publishes plus a `maps/<Map>.rbxm` export committed after each map change. Rojo owns all code and the models under `src/` only, and never syncs Terrain. So `rojo build` in CI makes a place without terrain, and CI tests never need one.
- **Grid files:** the map baker writes its output into a ModuleScript under `ServerStorage.BakeOutput` (a command-bar script can't write to disk). Claude reads its Source through the Studio MCP (a read-only use) and commits it to `src/shared/Maps/<Map>.grid.luau`. CI, battlesim and mapcheck use the committed grid files, never the place.
- **Data separation:** DataStore names get a `Dev_` prefix when `RunService:IsStudio()` is true (skill datastore-persistence.md:1090-1096), so tests never touch real player data.

### 2.3 Code rules (from the skill, enforced in review)

- `--!strict` on every module, with types on every public function and shared types in `Shared/Types.luau`.
- Naming: PascalCase for modules and types, camelCase for functions and variables, UPPER_CASE for constants, and `_private` for private members.
- Layout of each module: services, then requires, constants, module table, private state, public API, `init`/`start`, return.
- `task.*` only; never `wait`, `spawn` or `delay` (SE-10).
- Every `:Connect` goes into a Trove that is cleaned up on leave and at the end of every battle (SE-4). This matters because a server runs battle after battle.
- No yields in module bodies (SE-8). `WaitForChild` always takes a timeout (SE-11).
- Config tables are frozen with `table.freeze`.
- Files stay under 300 lines and are split when they grow past that.
- One Heartbeat or RenderStepped loop per side (skill performance-optimization.md:70-105). Everything else hooks into it.
- Server logic never goes in ReplicatedStorage, and no scripts live in Workspace.
- **Determinism in Sim:** anything that affects battle state iterates arrays only (numeric `for` or `ipairs`). Hash tables are never iterated with `pairs` or `next` in Sim, because their order can differ between Lune and Roblox. Checked in review (and by a Selene rule if one can be written).

---

## Part 3. Project file tree

```
regiments/
├─ rokit.toml, wally.toml, wally.lock, default.project.json, selene.toml, stylua.toml, .luaurc
├─ .github/workflows/ci.yml
├─ src/
│  ├─ server/                         → ServerScriptService
│  │  ├─ init.server.luau             bootstrap: require every service, init() all, then start() all
│  │  ├─ Services/
│  │  │  ├─ DataService.luau          ProfileStore sessions, schema, migrations, save cadence, BindToClose
│  │  │  ├─ MatchService.luau         server loop: Camp → Deploy → Battle → Results; join/leave/AFK; slots
│  │  │  ├─ BattleService.luau        owns one Battle: map load, tick loop, tickets, objectives, end
│  │  │  ├─ OrderService.luau         order remote: validate, rate-limit, hand to RegimentSim
│  │  │  ├─ ReplicationService.luau   packs snapshots (buffer), deaths, events; snapshot for joiners
│  │  │  ├─ AIService.luau            AI generals: side planner + per-regiment utility AI
│  │  │  ├─ OfficerService.luau       spawns officer avatars, horse/foot, movement checks
│  │  │  ├─ ProgressionService.luau   XP, skill XP, officer rank, honors, battle rewards
│  │  │  ├─ EconomyService.luau       the only writer of gold; logs every change with a reason code
│  │  │  ├─ ShopService.luau          gold purchases, equip/loadout changes, catalog checks
│  │  │  ├─ PurchaseService.luau      ProcessReceipt (single), game passes, subscriptions, ads
│  │  │  ├─ OrdersBoardService.luau   daily/weekly orders, login calendar (port of Merge QuestService)
│  │  │  ├─ LeaderboardService.luau   weekly OrderedDataStores
│  │  │  ├─ SocialService.luau        parties (same server), invites, referral rewards, notifications
│  │  │  ├─ ModerationService.luau    reports, vote-to-AI, BanAsync wrapper, name filtering cache
│  │  │  ├─ TelemetryService.luau     AnalyticsService events + error log (port of Merge Telemetry)
│  │  │  └─ TutorialService.luau      tutorial start/finish on the server (the sim itself runs on the client)
│  │  └─ Util/ RateLimiter.luau, Validator.luau, Reasons.luau (economy reason codes)
│  ├─ shared/                         → ReplicatedStorage.Shared
│  │  ├─ Types.luau                   every shared type
│  │  ├─ Remotes.luau                 creates/fetches every remote in one place
│  │  ├─ Net/ SnapshotCodec.luau      buffer layout for snapshots, deaths, orders (both sides use it)
│  │  ├─ Looks/ LookCodec.luau, FlagCompose.luau, FlagMasks.luau, FlagRules.luau (9B, 9C)
│  │  ├─ Strings.luau                 every UI string (task 0.5)
│  │  ├─ Maps/ <Map>.grid.luau        baked grids (12.4); no secrets; read by server, client (tutorial, previews), battlesim, mapcheck
│  │  ├─ Sim/                         PURE LUAU, no Roblox APIs (runs in Lune)
│  │  │  ├─ RegimentSim.luau          state per regiment, step(dt)
│  │  │  ├─ Formations.luau           slot positions per formation and count
│  │  │  ├─ Movement.luau             path following, wheeling, speeds, terrain modifiers
│  │  │  ├─ Combat.luau               volley, canister/round shot, melee exchange
│  │  │  ├─ Morale.luau               morale value, states, rally
│  │  │  ├─ Tickets.luau              tickets, drain, end conditions
│  │  │  ├─ AIPolicy.luau             utility scoring (AIService calls it)
│  │  │  ├─ Grid.luau                 10-stud nav + height + cover grid, A*
│  │  │  ├─ Arcs, LineOfSight, Cover, Smoke, Fatigue, Charge, Routing (.luau) — see Part 7B
│  │  │  ├─ Stats.luau                skills + gear → capped stats (11B.4)
│  │  │  ├─ Battle.luau, AIPlanner.luau  the whole tick and the AI (4.2b)
│  │  │  ├─ Disorder, Weather, Melee, Objectives (.luau)  timers, weather mods, melee lines, capture
│  │  │  └─ Rng.luau                  seeded RNG (deterministic tests)
│  │  ├─ Config/                      display-safe config (frozen)
│  │  │  ├─ Roles.luau                role sizes, speeds, ranges (shown in UI)
│  │  │  ├─ Catalog.luau              cosmetic and gear ids, names, icons, gold prices (display)
│  │  │  ├─ Palette.luau              24 colors, faction colors, colorblind set
│  │  │  ├─ FlagBlocklist.luau        blocked flag combinations (9C.5)
│  │  │  ├─ TutorialBalance.luau      simplified numbers for the client tutorial (4.2b)
│  │  │  └─ Products.luau             product/pass ids (prices read live)
│  │  └─ Util/ Trove, Signal, Promise (Packages), MathUtil.luau, TimeSync.luau
│  ├─ server-storage/                 → ServerStorage
│  │  ├─ Balance.luau                 hit chances, morale weights, AI weights, economy numbers (secret)
│  │  └─ (maps and assets live in ReplicatedStorage: see below)
│  ├─ replicated-assets/              → ReplicatedStorage.Assets and ReplicatedStorage.Maps (10.5)
│  │  ├─ Maps/ Farmland, RiverCrossing, Ridge, Crossroads, ForestEdge, TutorialField (10B)
│  │  └─ Assets/ hats, weapons, coats, horses, flag mesh, props (8B), all scripts stripped
│  └─ client/                         → StarterPlayerScripts
│     ├─ init.client.luau             bootstrap controllers
│     ├─ Controllers/
│     │  ├─ SnapshotController.luau   receives snapshots, interpolates (200 ms behind, 6.2), time sync
│     │  ├─ SoldierRenderer.luau      pools, LOD tiers, BulkMoveTo, poses, deaths
│     │  ├─ SoldierFactory.luau       builds soldier templates from a look recipe (9B.4)
│     │  ├─ Mounts.luau               horses: rider weld, gaits from speed, LOD (8B.5)
│     │  ├─ FlagController.luau       draws flags (FlagCompose → EditableImage), waving (9C)
│     │  ├─ VfxController.luau        smoke, flashes, sound, pooled emitters, caps
│     │  ├─ CameraController.luau     RTS camera: pan, zoom, rotate, snap-to-regiment
│     │  ├─ InputController.luau      touch / mouse / gamepad → order intents (state machine)
│     │  ├─ HudController.luau        ticket bars, timer, context bar, minimap, pings
│     │  ├─ LabelController.luau      floating "Player's X" labels (BillboardGui)
│     │  ├─ CampController.luau       camp UI, barracks, quartermaster, orders board
│     │  ├─ ShopController.luau       shop UI, purchase prompts (cooldown, no re-prompt)
│     │  ├─ TutorialController.luau   tutorial steps and hints
│     │  └─ SettingsController.luau   quality tier, reduce smoke, colorblind, volume
│     └─ UI/ Theme.luau, Components/ (Button, Tab, Card, Toast, Dialog, Bar), Screens/ (...)
├─ tests/                              Lune: run.luau + *.spec.luau (sim, codec, economy, receipts)
├─ tools/
│  ├─ battlesim.luau                  headless AI-vs-AI battles, balance reports (CSV)
│  ├─ mapcheck.luau                   map validator (parts, grid, reachability, sight lines, symmetry)
│  ├─ assetcheck.luau                 asset validator (scripts, triangles, attachments, license row)
│  ├─ mapbake.luau, looksheet.luau    Studio scripts: grid baker (12.4), look sheet (9B.7)
│  ├─ flagrender.luau, maskbake.luau  flag golden images and emblem masks (9C.7)
│  └─ perftest/                       step-0 test place scripts
└─ docs/ architecture.md, remotes.md, schema.md, decisions.md, licenses.md
```

`Balance.luau` lives in ServerStorage. Clients get only what they display, through `Config/` (skill security-hardening.md:713-721).

---

## Part 4. Runtime architecture

### 4.1 Boot order (server)

`DataService` → `EconomyService` → `PurchaseService` (it sets ProcessReceipt in `init`, before any player can join) → `ProgressionService` → `ShopService` → `OrdersBoardService` → `LeaderboardService` → `SocialService` → `ModerationService` → `TelemetryService` → `ReplicationService` → `AIService` → `OfficerService` → `OrderService` → `BattleService` → `TutorialService` → `MatchService` (starts the loop last).

Every service exposes `init(services)`, which only wires references and never yields, and `start()`, which may connect events and spawn loops.

### 4.2 Key service APIs (signatures)

```lua
-- DataService
DataService.getProfile(player: Player): Profile?          -- nil until loaded
DataService.onLoaded: Signal<(Player, Profile)>
DataService.update(player: Player, fn: (data: PlayerData) -> ()) -- the only way to mutate

-- EconomyService (SE-2: only writer of gold)
EconomyService.grant(player, amount: number, reason: Reasons.Code, ref: string?) -> boolean
EconomyService.spend(player, amount: number, reason: Reasons.Code, ref: string?) -> boolean

-- MatchService
MatchService.getState(): "Camp" | "Deploy" | "Battle" | "Results"
MatchService.getSlot(player): Slot?                        -- side, role, regimentId
MatchService.requestRole(player, role: Role): (boolean, string?)

-- BattleService
BattleService.current(): Battle?
Battle:applyOrder(regimentId: number, order: Order)
Battle:onEnd: Signal<(BattleResult)>

-- ProgressionService
ProgressionService.awardBattle(player, stats: PlayerBattleStats, battleId: string) -- idempotent per battleId
```

### 4.2b Where the battle logic lives (so the client and Lune can run it)

- **`Sim/Battle.luau`** holds the whole tick of 7.1 (orders, movement, fire, melee, morale, tickets, objectives, respawn) and takes a `Balance` table as an argument. **`Sim/AIPlanner.luau`** holds the side planner and the utility AI of 7.8.
- `BattleService` and `AIService` are thin server wrappers: they own the timer, the remotes and the map, and call into `Sim`. The tutorial client (10.6) and the Lune battlesim call the same `Sim` code.
- **Formulas are public, numbers are secret.** The Sim code ships to clients (it has to, for the tutorial). The real `Balance` table stays in ServerStorage. The tutorial uses `Shared/Config/TutorialBalance.luau`, a simplified copy. Exploiters learning the formulas gains them nothing, because the server runs every live battle (12.3).
- **Expected hits** ("about 6 per volley", 7B.20) are computed by the server on request (`TargetInfo`, 6.1) and sent back as one number.

### 4.3 Client controllers

These are the same pattern as the server services: `init` then `start`. `SnapshotController` drives the single RenderStepped loop and calls `SoldierRenderer.update(dt)`, `VfxController.update(dt)`, `LabelController.update(dt)` and `HudController.update(dt)` in that order.

---

## Part 5. Data

### 5.1 Shared types (excerpt of `Types.luau`)

```lua
export type Role = "Line" | "Light" | "Cavalry" | "Artillery"
export type Formation = "Line" | "Column" | "Square" | "Loose" | "Wedge" | "Limbered" | "Unlimbered" | "Garrison"
export type MoraleState = "Steady" | "Shaken" | "Broken" | "Spent"
export type OrderKind = "Move" | "Charge" | "Follow" | "Halt" | "Formation" | "FireMode" | "FireNow" | "Refill" | "Target" | "Garrison" | "HoldFacing" | "AutoCountercharge" | "AutoSkirmish"
export type Order = { kind: OrderKind, x: number?, z: number?, facing: number?, formation: Formation?, holdFire: boolean?,
                      targetId: number?, append: boolean?, on: boolean? }   -- append = add as a waypoint (7B.18); on = toggle value

export type Regiment = {
	id: number,            -- 1..16
	side: number,          -- 1 or 2
	role: Role,
	ownerUserId: number?,  -- nil = AI
	x: number, z: number, facing: number,   -- studs, radians
	formation: Formation,
	alive: { boolean },    -- one per slot; bearers are the last two slots
	strength: number,      -- alive count, excluding bearers
	morale: number,        -- 0..100
	moraleState: MoraleState,
	breaks: number,
	reload: number,        -- seconds left
	fatigue: number,       -- 0..100
	disorderedUntil: number,
	targetId: number?,
	holdFacing: boolean,
	holdFire: boolean,
	lastFacingOrderAt: number,   -- for auto-face (7B.1)
	charge: { phase: "None" | "Run" | "Impact" | "Pursuit", startedAt: number, runup: number }?,
	garrisonZone: number?,
	autoCountercharge: boolean, autoSkirmish: boolean,
	loadedSince: number?,        -- for fire by command (7B.21)
	order: Order?,
	path: { Vector2 }?,    -- simplified waypoints (Vector2 is a plain {x,z} in Sim)
	stats: RegimentStats,  -- after skills+gear, capped
	look: RegimentLook,
}
```

### 5.2 Profile schema v1 (one ProfileStore profile per player, key `Player_<UserId>`)

```lua
{
	dataVersion = 1,
	gold = 0,
	officer = { xp = 0, rank = 1 },
	roles = {              -- unlocked roles and their regiments
		Line = { unlocked = true, regiments = { <RegimentSave> } },   -- 1, or 2 with the Robux slot
		Light = { unlocked = false, regiments = {} },
		Cavalry = { unlocked = false, regiments = {} },
		Artillery = { unlocked = false, regiments = {} },
	},
	activeRole = "Line",
	owned = { [string]: true },            -- cosmetic + gear item ids ("hat_shako_01")
	trials = { Light = 3, Cavalry = 3, Artillery = 3 },
	orders = { day = "2026-12-21", daily = {...}, weekly = {...}, rerollsLeft = 1 },
	calendar = { day = 0, lastClaim = "" },
	firstWinDay = "",
	stats = { battles = 0, wins = 0, kills = 0, losses = 0 },
	purchases = { recent = { [string]: number }, count = 0 },  -- PurchaseId -> unix time, last 500
	rewardedBattles = { [string]: number }, -- battleId -> time, last 50 (idempotent rewards)
	settings = { quality = "Auto", reduceSmoke = false, colorblind = false, volume = 1, invertCamera = false, factionColor = 0 },  -- 0 = default
	moderation = { warnings = 0, flagEditBanned = false, publicBanUntil = 0 },
	referral = { rewarded = false, referredBy = 0, battlesSince = 0, weekKey = "", paidThisWeek = 0 },
	bankedSkillXp = { },                   -- [Role]: { [skillId]: number }, from loaner regiments (10.2)
	officerLook = { coat = "off_coat_staff", horse = "off_horse_bay", sword = "off_sword_small", hat = "" },
	oncePacks = { welcome = false, starter = false },
	commanderDay = "",                     -- last UTC day the Commander gold was claimed
	presets = { },                         -- second loadout preset (Commander), same shape as RegimentSave.look
	tutorialDone = false,
	createdAt = 0, lastSeen = 0,
}
-- RegimentSave = {
--   name = "3rd Foot", nameFiltered = "",
--   skillXp = { [skillId]: number },      -- skill ids are per role (11B.2), validated against Roles on load
--   gear = { weapon = "wpn_musket_early", sidearm = "side_bayonet_socket", equipment = "eq_none" },
--   look = <RegimentLook>,                -- exactly the shape in 9B.1, flag = <FlagRecipe> (9C.2)
--   honors = { [honorId]: number },       -- honors belong to the regiment (11B.6)
--   shownHonors = { honorId },            -- up to 5 ribbons
-- }
```

- **Rules (from the skill):**
  - Only JSON-safe values (no Vector3).
  - Store item ids, never full definitions.
  - Keys are strings.
  - Run migrations as `migrations[n]` (n to n+1) in a loop, then `Reconcile` (datastore-persistence.md:554-629).
  - Warn and leave the data alone if `dataVersion` is newer than the code.
  - Validate before saving: gold is a whole number of 0 or more, no NaN.
  - Call `profile:AddUserId(userId)` (GDPR).
- **Save cadence:**
  - ProfileStore autosaves.
  - Force a save after any Robux purchase, at the end of each battle, on leave, and in BindToClose. BindToClose saves in parallel with a 25 s cap and does nothing in Studio (SE-6).
- **Load failure:** kick with a "try again" message, and never play on default data (datastore-persistence.md:112-116).
- **Budgets:** with 16 players, a server may make 220 DataStore get or set calls a minute, and we use a handful. Weekly leaderboards use OrderedDataStore writes: one per player every 120 s at most.

### 5.3 Catalog ids

Ids are strings with a type prefix, so the data is readable and can grow. Every item lives in `Config/Catalog.luau`.

| Prefix | What | Example |
|---|---|---|
| `coat_` | Uniform style | `coat_long`, `coat_short`, `coat_hunting`, `coat_hussar` |
| `hat_` | Hat | `hat_tricorne_01`, `hat_shako_02` |
| `emb_` | Flag emblem | `emb_crown`, `emb_star`, `emb_eagle_generic` |
| `pat_` | Flag pattern | `pat_plain`, `pat_tricolor_v`, `pat_cross` |
| `wpn_` | Primary weapon (gear) | `wpn_musket_early`, `wpn_musket_long`, `wpn_rifle_jaeger` |
| `side_` | Bayonet or sword (gear) | `side_bayonet_plug`, `side_bayonet_socket`, `side_sabre_light` |
| `gun_` | Artillery piece (gear) | `gun_6pdr`, `gun_12pdr`, `gun_howitzer` |
| `off_` | Officer item | `off_coat_staff`, `off_horse_grey`, `off_sword_1796` |
| `legs_` | Lower body | `legs_breeches_gaiters_white`, `legs_overalls` |
| `eq_` | Equipment gear (11B.3) | `eq_cartridge_box`, `eq_boots` |
| `horse_` | Cavalry horse coat | `horse_bay`, `horse_grey` |
| `hon_` | Honor | `hon_square_held`, `hon_10wins_farmland` |

Each gear item has stat modifiers (for example `{aim = 0.02, reload = -0.03}`). The totals for each regiment are summed, then **scaled so total power stays at or under the cap**. The cap and how it is applied are in 11B.4; the weights come from the battle simulator (12.4).

---

## Part 6. Network protocol

### 6.1 Remote list (all created in `Shared/Remotes.luau`)

| Remote | Type | Direction | Payload | Server checks | Rate limit |
|---|---|---|---|---|---|
| `Order` | RemoteEvent | C→S | buffer: kind u8, x u16, z u16, facing u8, arg u8 (target id, formation, toggle or append flag) | owns regiment; battle state is Battle or Deploy (Deploy: inside the deployment rectangle); regiment state allows it; point inside map and in a passable cell; enums valid | sliding window: 10 per 2.5 s; extras dropped; kick after 5 violations in 5 minutes |
| `Snapshot` | UnreliableRemoteEvent | S→all | buffer (6.2) at 10 Hz | n/a | n/a |
| `BattleEvent` | RemoteEvent | S→all | buffer: deaths, volleys, morale changes, charges, respawns, ticket changes | n/a | batched per tick |
| `MatchState` | RemoteEvent | S→all | state, endsAt (server time), map, sides | n/a | on change only (no per-second loop; the skill example is not copied) |
| `FullState` | RemoteEvent | S→one | `startedAt`, full snapshot + alive bitmasks + looks | on join, on rejoin or when asked | asks limited to 1 per 5 s |
| `RoleRequest` | RemoteEvent | C→S | role u8, regimentIndex u8 | role owned or trial left; that regiment exists; slot free (else loaner, 10.2); state is Camp or Deploy | 1/s |
| `Ping` | RemoteEvent | C→S, S→side | kind u8, x, z | in battle; kind valid | 1 per 2 s |
| `SetLoadout` | RemoteEvent | C→S | roleId, slot, look buffer (9B.1) | 9B.5: camp only, exact length, ids exist, owned, allowed for the role, flag rules | 2/s |
| `LoadoutSaved` | RemoteEvent | S→C | ok, reason | n/a | n/a |
| `ShopBuy` | RemoteEvent | C→S | itemId | item exists and is for sale; can afford; not owned | 1/s |
| `ShopResult` | RemoteEvent | S→C | ok, itemId, newGold, reason | n/a | n/a |
| `NameSet` | RemoteEvent | C→S | role u8, regimentIndex u8, text (≤24) | length; filtered with TextService (broadcast); cost paid | 1 per 10 s |
| `OrdersBoard` | RemoteEvent | C→S | claim/reroll + id | id valid; complete; not claimed | 2/s |
| `Report` | RemoteEvent | C→S | userId, reason enum | target in server; one report per target per battle | 1 per 10 s |
| `VoteAI` | RemoteEvent | C→S | targetUserId | same side; the target's regiment has given up kills worth 25% or more of the side's starting tickets this battle | 1 per 10 s |
| `ProfileView` | RemoteEvent | S→C | own gold, unlocks, owned, orders (never other players') | n/a | on change |
| `BattleResult` | RemoteEvent | S→C | battleId, result, stats (7.9), XP and gold lines {reason, amount}, skill XP per skill, honors earned | n/a | once per battle |
| `BattleStart` | RemoteEvent | S→all | battleId, `startedAt` (f64, server time from `GetServerTimeNow`), map, seed for looks, 16 slot owners, 16 looks (9B.1), filtered names, veterancy titles | n/a | once per battle |
| `SlotOwnerChanged` | RemoteEvent | S→all | regimentId, owner, look, name, title | n/a | on change |
| `RequestFullState` | RemoteEvent | C→S | none | in battle | 1 per 5 s |
| `Ready` | RemoteEvent | C→S | none | state is Camp or Deploy | 1/s |
| `DeployPlace` | RemoteEvent | C→S | x, z, facing, formation | inside own deployment rectangle; state is Deploy | 4/s |
| `TargetInfo` | RemoteEvent | C→S, S→C | enemy regiment id → expected hits per volley | in battle; own regiment | 2/s |
| `QuickChat` | RemoteEvent | C→S, S→side | line id (12.1) | in battle; id valid | 1 per 2 s |
| `SaveSettings` | RemoteEvent | C→S | settings table (5.2) | each field in range | 1 per 2 s |
| `ReportFlag` | RemoteEvent | C→S | regimentId | target in server; one per target per battle | 1 per 10 s |
| `ClaimDaily` | RemoteEvent | C→S | kind: calendar or commander | not claimed today (UTC); subscription checked for commander | 1/s |
| `AdRequest` | RemoteEvent | C→S | none | Results state; eligible (11.6); under 3 today | 1 per 10 s |
| `SkirmishRequest` | RemoteEvent | C→S | none | after minute 10 or in Camp (10.2) | 1 per 30 s |
| `TutorialDone` | RemoteEvent | C→S | none | `tutorialDone` is false (10.6) | once |

The rate limiter is the skill's sliding-window module (security-hardening.md:775-932) with per-remote settings. Order handlers run checks in the skill's order: schema, types, ranges, rate, ownership, state, then the server computes the result (security-hardening.md:260-326).

### 6.2 Snapshot layout (buffer, little endian)

- **Header:** 9 bytes.
  - `battleId` u8: `counter % 256` (10.2).
  - `tick` u16: rolls over.
  - `serverTime` f32: seconds since the battle started.
  - `tickets1` u8 and `tickets2` u8: scaled. The exact numbers come in BattleEvent.
- **Each regiment:** 16 × 15 bytes = 240 bytes (the fields below).

| Field | Type | Notes |
|---|---|---|
| id | u8 | 1 to 16 |
| x, z | u16, u16 | in 0.05 stud steps (covers 3,276 studs) |
| facing | u8 | 256 steps |
| formation | u4 | packed with moraleState in one byte |
| moraleState | u4 | |
| strength | u8 | |
| morale | u8 | |
| orderKind | u8 | |
| flags | u16 | firing, charging, holdFire, inMelee, refilling, limbered, tired, exhausted, disordered, braced, garrisoned, changingFormation, autoColumn (3 bits spare) |
| reloadPhase | u8 | 0 to 255 of the reload |
| speed | u8 | studs/s × 4 (up to 63.75) |
| targetId | u8 | 0 = none (7B.1) |

- **Total:** 249 bytes per tick, about 2.5 KB/s for each client. Every 20th tick (2 s) is a keyframe that also carries all alive bitmasks (up to 136 bytes under the side rules), about 385 bytes in all. Both are under the roughly 900-byte limit per unreliable packet *(unverified limit; if it is lower, split by side)*.
- **Formation changes** also send a BattleEvent `FormationChange {regimentId, from, to, endsAt}`, so clients ease soldiers over the real duration (7B.19), not a fixed 1.5 s.
- **Status words and icons** that change rarely (in cover, flanked, enfilade, crossfire, in smoke, crest, exposed) are not in the snapshot. They are sent as BattleEvent messages when they change.
- **Deaths** go in reliable BattleEvent messages as `(regimentId u8, slot u8)` pairs, so clients drop exactly those soldiers. If a death message is missed, the next keyframe (above) fixes it.
- **Time sync:** clients use `workspace:GetServerTimeNow()`, keep the last 3 snapshots and draw 200 ms behind the newest, blending between the two around that time. If packets are missing, they extrapolate for at most 300 ms, then hold.
- **Battle id:** every snapshot, event and full state carries the `battleId` byte, so a client never mixes up a skirmish, the tutorial or an old battle.

### 6.3 Orders from touch

- The client sends an order once, when the finger lifts after a drag, and never during the drag.
- Fire Now and formation changes are single taps.
- The client debounces taps to 150 ms. The server drops extras.

---

## Part 7. Battle simulation spec (Sim modules, pure Luau)

### 7.1 Tick order (10 Hz, `dt = 0.1`)

1. Apply queued orders (at most one of each kind per regiment per tick).
   - Then fatigue, disorder timers and smoke clouds update (7B.6, 7B.8, 7B.9).
2. AI decides, once every 1.0 s, staggered across regiments.
3. Move regiments: follow the path, wheel, apply terrain and formation speed.
4. Detect contact (7B.11): front edges within 3 studs, or a front edge within 3 studs of another regiment's flank or rear edge.
5. Shooting: target selection (7B.2), arcs and eligible files (7B.1), line of sight (7B.3), then volleys with cover, height, smoke and weather (7B.4 to 7B.7).
6. Artillery shots.
7. Melee exchange for regiments in contact.
8. Morale update and state changes: rout, rally, spent.
9. Tickets and objectives.
10. Respawns and refills.
11. Emit the snapshot and batched events.

### 7.2 Formations (slot math, `Formations.luau`)

- **Slots:** a line regiment has 82 slots: 80 soldiers (the regiment's strength, who fire and fight) plus 2 flag bearers outside the count, as Jeremy set. Bearers are slots 81 and 82. They die only when slots 1 to 80 are all dead, and a bearer's death counts as a kill. Other roles: light 40 + 2, cavalry 30 + 2 (mounted bearers), artillery 5 guns × 4 crew = 20 + 2.
- **Line:**
  - Two ranks, 2.5 studs between files and 2.5 studs between the ranks. An 80-man line is 40 files, about 100 studs wide.
  - With `files = startingStrength / 2` (40 for line, 20 for light in close order), slot `i` sits at file `(i-1) % files`, rank `floor((i-1) / files)`.
  - Bearers stand at the center, one step behind the rear rank (a lookup table per formation).
- **Column:** 8 files, 10 ranks deep. +30% speed, firing arc ±15° from the front rank only. It suffers more from round shot only through geometry (a ball down the column passes through many men, 7.4), with no extra multiplier.
- **Square:** a hollow square: 4 faces of 19 men plus 4 corner men = 80, with the bearers in the middle.
  - Speed ×0.3.
  - Every face can fire.
  - Melee defense against cavalry ×4. Hits taken from infantry fire ×1.3 (the same value as `formationTaken` in 7.4). Artillery losses come from geometry only.
  - Takes 6 s to form and 5 s to leave (7B.19). The regiment is disordered while it changes (7B.9).
- **Loose** (light infantry): 40 slots on a jittered 10 × 4 grid, 4 studs apart. Hits taken ×0.5, melee ×0.6.
- **Cavalry line:** 2 ranks of 15, 4 studs apart (horses are wider).
- **Wedge** (cavalry): a chevron. Charge impact ×1.25, firing none.
- **Artillery:**
  - Limbered: guns move as one column, can't fire.
  - Unlimbered: takes 10 s, then the 5 guns stand 12 studs apart with their crews.
- **Positions are one shared function.** `Formations.layout(formation, files, aliveMask) → positions` is pure Luau, used by the server (arcs, cover per soldier, round shot paths) and by the client (drawing), so both always agree on where every living man stands.
- **Closing ranks:** a dead front-rank man is replaced by the rear-rank man of the same file. When a whole file is empty, the line contracts toward its center. So a shrinking line gets narrower, not gappy. The client eases soldiers to their new layout positions over 1.5 s; the server uses the new positions at once.
- **Who dies:** volley and melee hits pick random alive slots (not bearers) with the seeded RNG; the closing-ranks rule then moves men forward. Round shot, canister and shells kill by position, but **skip bearer slots while any other man is alive**: a kill the ball would have scored on a bearer passes to the next man on its path, or is lost. Lune spec: 10,000 raking balls and shells into a full line kill 0 bearers while strength is above 0.
- **Artillery slots:** slots 4k−3 to 4k are gun k's crew. Crews never close ranks between guns.
- **Light and cavalry formations:** light in close order uses Line with 20 files (Column: 4 files × 10; Square: 4 faces of 9 + 4 corners). Cavalry has Line (2 ranks of 15), Column (3 files × 10) and Wedge only; no Square.

### 7.3 Movement

- **Speeds** (studs/s): line 8, light 10, cavalry walk 12, trot 20, charge 32 (for at most 4 s; the cost is fatigue, 7B.8), artillery limbered 6.
- **Terrain:**
  - Woods: ×0.5, and formed line or cavalry becomes disordered.
  - Ford: ×0.5.
  - Road in column: ×1.25.
  - Uphill slope over 10°: ×0.8.
- **Paths:** A* on the 10-stud grid, with each node's cost from the terrain. The path is smoothed with line-of-sight checks.
  - Regiments in Line formation turn to Column on their own only for bridges and gaps narrower than their front, then turn back. The player sees "Column (auto)".
- **Wheeling:** turning more than 30° in Line swings the regiment around one end at 15° per second. Column turns freely.
- **Collisions:** regiments push apart with a soft spring when their boxes overlap. Friendly regiments never pass through each other.

### 7.4 Combat formulas (*all estimates, tuned by battlesim*)

- **Volley:**
  - `shooters` = alive soldiers who can fire. Line fires the front 2 ranks, and in square only the faces toward the target.
  - `p = base(range) × formationTaken × cover × aim × weapon × moraleMod`, where:
    - `base(r)`: 0.13 at 25 studs or less, falling in a straight line to 0.025 at max range. Max range: musket 200 studs, rifle 260 (cavalry doesn't fire at launch; the carbine is a look only, 8B.2) (effective ranges in the game plan are where the AI and auto-fire start shooting: 150 musket, 220 rifle).
    - `formationTaken`: Line 1.0, Column 1.2, Square 1.3, Loose 0.5, cavalry 1.1.
    - `cover`: from the cover table in 7B.4 (and defilade in 7B.23).
    - `aim`: 1 + skill + gear (capped).
    - `moraleMod`: Shaken 0.8.
  - Hits are rolled from a binomial (shooters, p) with the seeded RNG, and capped by the target's strength.
  - Example: 80 shooters (the bearers are outside the 80) at 100 studs gives p ≈ 0.085, so about 6.8 hits. That matches the game plan's 5 to 10.
- **Reload:** line 20 s, light 25 s (rifles), with the skill and gear modifier. Shaken ×1.25. Rain ×1.15.
- **Round shot:**
  - Aimed at the target's center. The ball first grazes the ground 30 studs short of the aim point (± the aim error), then its path runs from that graze point for 60 studs, skipping once.
  - Walking along the path, each living soldier within 1.5 studs of it dies with chance `0.6 × 0.65^n`, where `n` is the number already killed by this ball. **At most 4 kills per ball**, so a 5-gun salvo kills at most 20 men, 25% of a full line.
  - So a frontal ball into a 2-rank line kills about 1 to 2, and a ball raking along a rank or down a column kills about 3 to 4. Deep formations lose more men only because more of them lie on the path; there are no extra artillery multipliers for column or square.
  - Spec: raking kills ×2.5 to ×4 a frontal ball; one 5-gun salvo never kills more than 25% of a full regiment.
  - Range 400. Each gun fires every 15 s.
  - Accuracy: ±3° error at 400 studs. Less on a hill.
- **Canister:** within 120 studs, a 30° cone. Each gun kills `binomial(40, 0.05 × falloff)` soldiers, so 5 guns kill about 10 per salvo at close range. Kept lower than it sounds, because artillery fires every 15 s; battlesim tunes it.
- **Melee** (every 0.5 s while in contact):
  - Casualties to B = `engagedA × meleeA × 0.012 × chargeMult × flankMult × formationDefB`.
    - `engagedA` = the front-rank soldiers touching B.
    - `chargeMult` = 2.0 in the first 3 s of a charge with at least 15 studs of run-up, otherwise 1.
    - `flankMult` = 1.5 on the flank, 2.0 from the rear, using the angle bands below.
    - Shaken attackers deal ×0.8. No other morale state changes melee damage (Broken regiments don't fight back, 7B.12).
    - `formationDefB` against cavalry: Square 0.25.
  - Melee values: line 1.0, light 0.6, cavalry 1.6 (charging) / 0.8 (stuck in melee), artillery crew 0.3.
  - `chargeMult` run-up: at least 15 studs for infantry, 30 for cavalry (7B.10).
- **Bearers:** slots 81 and 82 (see 7.2). They die only when every other slot is dead.
- **Angle bands (used by fire, melee and charges):** measured from the target's center to the attacker's center, against the target's facing. Front: under 60°. Flank: 60° to 135°. Rear: over 135°. Squares have no flank or rear.
- **Clamps (after every modifier in 7.4, 7B and 11B is applied):**
  - The product of all offensive multipliers is at most ×2.0. The product of all defensive multipliers (cover, formation, defilade, smoke, Loose) is at least ×0.30.
  - The final hit chance `p` is clamped to 0.01 to 0.30.
  - Morale lost from one volley, from all its causes together, is at most −30.
  - "Defense ×0.7" (disorder, 7B.9) means the disordered regiment takes hits ÷ 0.7 (×1.43), inside the clamp.
  - Lune spec: the best stacked case and the worst stacked case both stay inside the clamps.

### 7.5 Morale (`Morale.luau`)

- A value from 0 to 100. It starts at 100.
- **Loss events:**

| Event | Morale change |
|---|---|
| Each casualty | −`60 / startingStrength` (losing the whole regiment adds up to −60) |
| Several hits at once | A volley that kills 12% or more of the regiment costs an extra −8 |
| Hit on the flank | −12 |
| Hit from the rear | −20 |
| Charged by cavalry | −15 (Square: −3) |
| Each artillery death | −1.5 |
| A friendly regiment within 100 studs breaks | −10 |

- **Cadence:** flank, rear, charge and crossfire morale events fire at most once per attacker per 10 s.
- Casualties alone can take morale to 40 at most. A regiment only breaks when losses come with shocks: flanking, charges, artillery, mass volleys or a neighbour breaking. That is on purpose, so a regiment that is attacked head-on fights for a long time.
- **Recovery:** +1.5 per second when there is no fire or melee for 5 s, up to 100. Resistance from the Morale skill scales every loss (×0.95 when maxed, 11B.2).
- **States:**
  - Shaken below 60.
  - Broken below 25: runs to the nearest friendly spawn at trot speed and ignores orders.
  - Rally when there has been no enemy within 120 studs for 8 s: morale goes back to 45 (state Shaken) and `breaks += 1`.
  - Spent on the 3rd break, or when strength is under 15%. The regiment walks off, the survivors count as half kills for tickets, and the officer respawns.

### 7.6 Tickets and objectives

- Each side starts with `Balance.tickets` tickets (prototype: 500). Each enemy kill takes away 1, and a spent regiment's survivors count as half kills.
- **Objectives:** 2 or 3 circles, each 60 studs in radius.
  - A regiment is inside when its center is inside.
  - A side captures one by having regiments inside with no enemy present.
  - Capture time = 20 s ÷ the sum of the counting regiments' rates (7B.17), at most 3 regiments, so 20 s, 10 s or about 6.7 s.
  - Holding more objectives than the enemy drains 1 enemy ticket every 10 s.
- **End:** a side reaches 0 tickets, or 15:00 runs out and the side with more tickets wins. A tie is a draw (both sides get the loss rewards plus 25%).

### 7.7 Respawn and refill

- A wiped or spent regiment respawns in 15 s (before minute 8) or 30 s (after).
- Anti-feeding: a player wiped twice within 3 minutes waits 60 s, then 90 s. This resets each battle.
- **Spawn zone:** the rear 100 studs of the side's deployment zone (10.4).
- **Refill:** inside your own spawn zone, a regiment gains 1 soldier every 1.5 s up to full strength. No refill within 10 s of taking fire, or while an enemy is within 250 studs, so it can't be used as a fortress.

### 7.8 AI generals (`AIService` + `AIPolicy`)

- **Side planner (every 5 s):**
  - Splits the front into sectors: left, center and right.
  - Gives each objective a sector and keeps line regiments in a continuous line about 15 studs apart.
  - Puts cavalry on a flank in reserve and artillery on high ground behind the center.
  - The plan changes when tickets swing more than 20% or an objective falls.
- **Regiment utility AI (every 1 s, staggered):** scores each action from 0 to 1, multiplies by its weight in `Balance.ai`, picks the best, and only switches when a new action beats the current one by 0.15 (so it doesn't flip back and forth).

| Action | Main inputs |
|---|---|
| HoldPosition | at an assigned position, enemy in range, flanks covered |
| AdvanceToSlot | far from the assigned position |
| EngageTarget | best target in reach: closest × weakest × not in cover |
| FormSquare (line) | enemy cavalry within 80 studs and charging or facing us |
| LeaveSquare | no cavalry within 150 studs for 6 s |
| Charge (cavalry) | target shaken or broken, flank exposed, not in square, 30 to 120 studs away |
| Withdraw | strength under 35% and not in melee, or artillery attacked by cavalry |
| Refill | in spawn or close to it and below 70% |
| CounterBattery (artillery) | enemy guns in range and no better target |
| Skirmish (light) | keep 150 to 200 studs from enemy line infantry; fall back if charged |
| HoldBehindCrest (line, light) | waiting for orders or for the enemy to close, and a crest cell (7B.23) is within 60 studs of the assigned position |

- **Fairness:**
  - The AI uses the same rules and sees what clients see (no fog of war).
  - Mid-level stats on both sides.
  - A 0.5 to 1.5 s reaction delay, so it doesn't look robotic.
  - Never more than 1 action switch per 3 s per regiment.
- **Gate (step 2):**
  - A human can't win with only one trick, such as cavalry spam, sitting in a wood or rushing. The battlesim plus 10 human test battles check this.
  - AI vs AI ends with both sides within 30% of each other's tickets in at least 60% of 1,000 simulated battles (no runaway side).
  - The exploit checks run as single-regiment scripted policies ("always charge", "sit in the wood", "rush") played by one human slot inside normal slot rules. For each policy: 1,000 battles with it, and 1,000 baseline battles with the normal AI in that slot, same seeds. Pass: the scripted side's win rate is at most 2 points above the baseline, and the scripted regiment's kill/loss ratio is at or below the AI regiment's.

### 7.9 Battle stats per player (for rewards and tips)

Kills, losses, volleys fired, hits, charges landed, objective seconds, orders given, time AFK, breaks suffered, and whether you formed square against a charge.

---

## Part 7B. Battlefield systems in full

This part defines every battlefield rule the code must implement. All numbers live in `Balance.luau` and are tuned with battlesim (*all estimates*).

Three principles apply to everything here:

1. **Every rule is visible.** If a modifier changes a fight (cover, flank, smoke, tiredness), the player sees an icon or a word for it on the regiment card or label.
2. **Every threat has a clear counter.** Cavalry is countered by square, artillery by spreading out or charging the guns, and a flank attack by turning to face it.
3. **The player always has a decision coming.** The skill asks for something to happen every 5 seconds (game-design-roblox.md:37). In this game that means:
   - the reload ring;
   - the fire-by-command moment (7B.21);
   - formation calls against threats;
   - flank watching;
   - pings.

### 7B.1 Facing, firing arcs and lines that are offset

Each regiment has a facing, the direction its front points. Each soldier also has his own aim direction, which he turns to.

**Firing arc:**

- A soldier can shoot at a target point within ±35° of the regiment's facing.
- In Square, each face has its own ±35° arc.
- In Loose order the arc is ±90°.
- Artillery guns have ±30° each.

**Lines that only partly overlap.** When two lines are offset, so one regiment's front only overlaps part of the enemy's:

- The regiment's ±35° arc decides which enemies it may target and when it auto-faces (below).
- Each file (one column of men) then has its own narrow cone, straight ahead from the regiment's facing. A file fires fully if any living enemy soldier lies within ±12° of its straight-ahead. Within ±12° to ±25° it fires obliquely, at ×0.85 accuracy. Beyond ±25° it can't fire.
- At 150 studs a file's ±12° cone reaches about 32 studs to each side, and at 50 studs about 11, so the closer the lines, the more an offset costs. That rewards lining up properly.

Spec cases (computed from these numbers): two 100-stud lines offset by half their width at 50 studs: about 61% of files fire fully and about 13% obliquely. Same at 150 studs: about 82% fully. Same lines squarely opposite: 100%.

**Soldiers turn to the enemy.** On the client, each soldier turns toward the nearest point of his regiment's current target, eased over 0.3 s, and stops at ±25°. R6 characters have no waist joint, so with option A the whole soldier yaws on his slot; with B and C the torso and musket can turn alone. Players see a line angle its muskets toward an offset enemy. This is the "guys should face the enemy" rule.

**Auto-face.** If the current target is outside ±35° of the facing, the regiment turns or wheels toward it by itself, at wheel speed. That happens only if:

- the regiment is standing (not marching); and
- the player hasn't set a facing in the last 10 s, so a fresh order from the player always wins.

It can be switched off per regiment ("Hold facing") on the context bar.

**Enfilade (firing down a line).**

- Fire uses the angle bands in 7.4. Front (under 60°): ×1.0. Flank (60° to 135°): enfilade, ×1.5, because more men are in the line of fire. Rear (over 135°): ×1.5. Loose order takes ×1.2 instead in both cases, and squares are always front.
- The target takes the flank morale hit (7.5).
- Labels show "ENFILADE!" on the shooter and "FLANKED!" on the target.

**Snapshot change:** every regiment sends its current `targetId` (u8, 0 = none). The layout is in 6.2.

### 7B.2 Target selection (auto-fire and AI)

The order of priority:

1. **Assigned target.** The player taps an enemy while their regiment is selected, or uses the context button "Target". This adds the `Target` order kind. (Waypoints are a `Move` with `append = true`, 7B.18.)
2. **An enemy charging this regiment** within 80 studs.
3. **The nearest enemy inside the arc,** with ties broken by the one most files can reach.
4. **The weakest,** with the lowest strength or a Shaken or Broken state.

Rules on top of that order:

- **Stickiness:** the regiment keeps its target until the target is out of range, out of the arc for 3 s, broken or dead. That stops the target flickering between enemies.
- **No shooting into melee:** a regiment never fires at an enemy that is in melee with a friendly regiment. There is no friendly fire anywhere in the game, which also keeps griefing out.
- **Hold fire:** holding fire stops automatic volleys but keeps the target, so "Fire now" goes at the right enemy.

### 7B.3 Line of sight

- **What it uses:**
  - The height grid (10-stud cells).
  - Eye height: 5 studs for infantry, 8 for cavalry, 4 for gun crews.
  - A sight line from the shooter's front center to the target's center (sampling below).
- **What blocks it:**
  - Ground higher than the line.
  - A building cell.
  - More than 40 studs of woods along the line. Inside woods you can see 40 studs.
- **Friendly regiments block fire.** A regiment can't shoot through a friendly regiment's footprint box. Exceptions: friendly light infantry in Loose order doesn't block (its men are spread out, so a screen never blocks its own line), and artillery on ground at least 8 studs higher than the friendly unit can fire over it.
- **Line of sight is the only authority for fire.** Heights are read with bilinear interpolation between grid cells, and the sight line is sampled every 5 studs. The result is `clear`, `partial` (the line clears the ground by less than 2 studs) or `blocked` (7B.23). The baked crest flag is used only by the AI (7.8) and the regiment card icon, never to decide hits.
- **Smoke doesn't block sight**, but it makes shots less accurate (7B.6).
- **Cost:** checks run once per second per regiment-target pair, and the results are cached. That is cheap: at most 16 × 8 pairs.

### 7B.4 Cover

Cover lives in the map grid. Each cell has a cover type and, for linear cover, an outward direction.

**Cover types:**

| Cover | Hits taken | Direction | Extra |
|---|---|---|---|
| Hedge or fence | ×0.75 | only against fire from the side it faces, within ±70° of its outward direction | soldiers kneel to aim |
| Stone wall | ×0.5 | only from the front side, within ±70° | soldiers kneel; cavalry can't charge across it (they stop at it) |
| Earthwork or redoubt | ×0.45 | front side, within ±70° | artillery behind it takes ×0.6 from round shot |
| Woods | ×0.6 | every direction | sight 40 studs; line and cavalry become disordered; light infantry is fine |
| Building (garrison) | ×0.35 | every direction | see "Garrisons" below |
| Crops or tall grass | ×1.0 | none | looks only |

**How it adds up:**

- For each alive soldier slot, the sim looks up the cover in his cell for the attacker's direction.
- The regiment's cover value is the average across its alive men.
- So a regiment half behind a wall gets half the benefit.

**Morale in cover:** while at least half the men are in cover against the attacker, morale losses from fire are ×0.7.

**Line up on cover.** When a move order ends within 15 studs of a hedge or wall, and the order's facing is within 45° of that cover's outward direction:

- the regiment's line snaps along the cover;
- its front sits 2 studs behind it;
- its facing matches the cover's outward direction.

This is shown in the drag preview as the ghost line hugging the hedge, so phone players get cover without fiddly placement.

**Garrisons (villages):**

- Village objectives have 2 to 3 garrison zones (houses or farm blocks).
- A line or light regiment ordered into one takes the Garrison formation after 8 s.
- **Capacity:** the whole regiment, with soldiers shown at windows and doors and the rest hidden inside.
- **Fire:** 360°, at ×0.5 of the shooters, because only men at windows can fire.
- **Hits taken:** ×0.35.
- **Cavalry against a garrison:** melee ×0.3, and charges against garrisons give no charge bonus.
- **Artillery against a garrison:** round shot ×1.5 casualties against the garrison, because of masonry splinters.
- Leaving takes 5 s.
- One regiment per garrison zone.

### 7B.5 Height

All of these come from the height grid. A hill means 6 studs or more of height difference.

| Situation | Effect |
|---|---|
| Firing downhill | +10% hits |
| Firing uphill | −10% hits |
| Artillery on a hill | +20% range, and −30% aim error |
| Charging downhill | +20% charge impact |
| Charging uphill | −20% charge impact, and charge speed ×0.85 |
| Behind a crest | A regiment standing 10 or more studs behind the top of a slope, on the far side from the enemy, usually can't be shot by direct fire, because line of sight (7B.3) is blocked. That is the reverse slope, a period tactic. A shooter higher than the crest (on an opposite ridge, for example) may still see it: line of sight decides, not the crest flag |

### 7B.6 Smoke

Every volley leaves a smoke cloud in the sim.

- **The cloud:**
  - Center: 15 studs in front of the firing line.
  - Width: the line's width. Depth: 20 studs.
  - It lasts 12 s, or 8 s in wind.
  - It drifts with the map's wind at 1 stud/s.
- **Effect on fire:** a shot passing through each cloud has ×0.85 accuracy, down to ×0.6 at most.
- **Effect on the AI:** each smoke cloud on the sight line adds 0.3 s to the AI's reaction delay. Players see the same smoke, so this is fair.
- **Clouds per battle:** at most 40 at once. When over the cap, the oldest goes first.
- **Client view:** clients draw the same clouds from BattleEvent (pooled emitters, 8.4), so what players see matches what the sim uses.
- **Rule of thumb for players:** continuous firing blinds your own line a little, which rewards pauses and fire by command.

### 7B.7 Weather and time of day (per battle, from the map's variant list)

| Weather | Effect |
|---|---|
| Clear | none |
| Fog | max range 180 studs for everything; labels beyond 250 studs fade; artillery aim error ×1.5 |
| Rain | reload ×1.15; each volley has a 10% misfire share (that share of shooters don't fire); smoke lasts 8 s; cavalry speed ×0.9 on open ground (mud) |
| Wind | smoke drifts faster and lasts 8 s; no other effect |
| Dusk | max range −15%; lighting preset |

### 7B.8 Fatigue

Each regiment has a fatigue value from 0 to 100.

**What changes it, per second:**

| Activity | Fatigue per second |
|---|---|
| Walking | +0.15 |
| Trot | +0.6 |
| Charge | +4 |
| Melee | +1.2 |
| Forming or changing formation | +0.3 |
| Standing | −0.8 |
| Standing in a garrison or behind cover | −1.2 |

The Stamina skill lowers the gains (maxed: ×0.85, 11B.2).

**Effects:**

- Above 60 ("Tired"): reload ×1.1, speed ×0.9, melee ×0.9.
- Above 85 ("Exhausted"): can't charge or trot, and melee ×0.75.
- It shows as a boot icon with a fill on the regiment card.

### 7B.9 Disorder

Disorder is a short state, shown as a broken-line icon and "DISORDERED".

**Causes:**

- crossing woods or a ford in Line;
- the 3 s after any charge contact;
- forming or leaving Square;
- being hit by a cavalry charge;
- leaving melee;
- passing through friends (7B.13).

**Effects:** defense ×0.7, fire ×0.7, and morale losses ×1.2.

**Recovery:** it clears after 5 s of standing still (4 s with the Discipline skill maxed, 11B.2), or 10 s while moving in column.

### 7B.10 Charges in detail

**Infantry bayonet charge:**

- Target within 60 studs and visible.
- The regiment runs at 14 studs/s for at most 6 s.
- If the target is loaded and not holding fire, it fires a reaction volley at ×1.3 when the charge starts (point blank).
- **Shock on arrival:** if the charger is Steady and the target is Shaken, the target loses another −10 morale.
- **Refusal:** if the charger itself becomes Shaken during the run, it stops 20 studs short ("Charge faltered").

**Cavalry charge:**

- Needs 30 or more studs of run-up and must not be Exhausted.
- Charge speed is 32.
- **Impact on contact:**
  - Instant casualties of `impactBase × speedFactor × angleMult × targetDef`.
    - `impactBase` = 8% of the target's strength.
    - `speedFactor` = speed / 32.
    - `angleMult` = 1 (front), 1.5 (flank) or 2 (rear).
    - `targetDef`: Square ×0.15, braced line ×0.7, disordered ×1.3, artillery ×1.5.
  - Then normal melee with the charge bonus for 3 s.
- **Against a Square:** the cavalry bounces. It takes the square's reaction volley plus melee losses, becomes disordered for 8 s, and pulls back 40 studs on its own.
- **Bracing:**
  - Who: an infantry regiment in Line that faces a frontal cavalry charge, is at least 80% strength and is Steady.
  - Effect: it braces automatically ("BRACED"), and impact is ×0.7.
  - It still loses to the charge over time unless it forms Square. Bracing just buys time.
- **Countercharge:** a cavalry regiment that is charged by cavalry while it has room (20 or more studs) countercharges at once if its owner has auto-countercharge on (default on). Both sides then fight with equal charge bonus.

**Pursuit:**

- After its target breaks, cavalry pursues the routers for 6 s, killing at melee ×2.
- Then it stops and reforms, disordered for 5 s.
- The player can recall it early with "Halt".
- Pursuit can't go past the enemy's spawn edge.

**Charge readability:**

- When a player arms Charge, a target highlight appears and a projected arrow shows run-up distance. If the run-up is too short, it is red.
- A bugle sound plays when cavalry charges, and a drum roll when infantry charges.

### 7B.11 Melee lines

- **Contact:** two regiments are in contact when their front edges come within 3 studs, or a front edge comes within 3 studs of another regiment's flank or rear edge.
- **Engaged files:**
  - Files whose position overlaps the enemy's contact edge fight.
  - If the attacker is wider, its extra files bend around ("wrap"): up to a quarter of its files fight with the flank multiplier.
- **Several regiments:** every contacting pair is its own exchange. A regiment hit from 2 sides splits its fighters by edge.
- **Leaving melee:**
  - An ordered withdrawal from melee gives the enemy one free melee tick and costs −10 morale ("withdrawing under pressure").
  - Cavalry pays half.
- **Visuals:** the front soldiers on both sides play melee poses (thrust, parry, swing), soldiers die along the contact line, and the two lines push 1 stud per second toward the losing side.

### 7B.12 Routing behaviour

- **Path:** broken regiments head for their own spawn, choosing a path that avoids enemy regiments by 60 studs where possible.
- **Speed:** trot (infantry 11, cavalry 20).
- **They can't fire and don't fight back:** damage taken ×1.5, and no charge resistance.
- **Spreading panic:** any friendly regiment within 100 studs takes −10 once per broken neighbor. Regiments in cover take ×0.5 of that.
- **Rallying:** when no enemy has been within 120 studs for 8 s (7.5). Rallying near friendly artillery or inside spawn takes 4 s instead of 8.
- **Labels** show "ROUTING" with a white flag icon. The bearers carry the flags with the routers.

### 7B.13 Moving through friends

- Light infantry in Loose passes through any friendly regiment freely.
- A regiment in Column can pass through a halted friendly Line in 4 s. Both become disordered for 3 s (a "passage of lines").
- All other pairs collide softly and path around each other.

### 7B.14 Skirmisher screens

- Light infantry in Loose order 30 to 80 studs in front of a friendly line forms a screen.
- Enemy auto-fire picks the nearest target (7B.2), so screens naturally draw fire.
- The screened line takes ×0.85 hits from enemy infantry fire while the screen stands (shooters spend part of their fire on the screen).
- When enemy formed infantry closes to 60 studs, light infantry with auto-skirmish on (default) falls back through the friendly line (7B.13) on its own.

### 7B.15 Artillery in detail

- **Guns and crew:** 5 guns, 4 crew each. A gun with no crew is silent, shown as abandoned. When the battery respawns, everything resets.
- **Limbering:** limber or unlimber takes 10 s. While limbered the guns move as one column, can't fire and take normal damage.
- **Arc and target:** each gun's arc is ±30°. The target is automatic, or chosen with the Target order. Minimum range is 30 studs.
- **Ammunition switch:** guns switch to canister on their own when the target is within 120 studs.
- **Round shot:** the line from the gun skips once and runs for 60 studs (7.4). It never hits friendly regiments (no friendly fire), but it can't be fired through a friendly regiment unless the gun is elevated (7B.3).
- **Overrun:** an enemy regiment in melee contact with a battery kills crews at melee ×2. Gun crews fight at 0.3. Guns can't be captured, only silenced.
- **Counter-battery:** guns firing at guns use the same skip rule. Each hit on a gun position kills 1 to 2 crew.
- **Howitzer shells:** a shell lands at the aim point ± the aim error and ignores line of sight, so it reaches dead ground and reverse slopes. Each living man within 6 studs of the burst dies with chance 0.25, at most 8 per shell. Minimum range 80 studs. No canister. Reload 20 s.
- **Readability:** a ghost line shows round shot paths while the player aims a manual target.

### 7B.16 Cavalry in detail

- Speeds and charges as above.
- Cavalry captures objectives at half speed, so a cavalry-only rush can't grab points quickly.
- Cavalry can't enter garrisons. Woods disorder it and halve its speed.
- **Dismounting:** none in the MVP.

### 7B.17 Objectives in detail

- **Contested:** both sides have regiments inside, and nothing moves.
- **Who counts toward capture:**
  - Only Steady or Shaken regiments with at least 25% strength.
  - Rate per regiment: infantry 1×, cavalry 0.5×, artillery 0.
  - Up to 3 regiments count.
- **Village objectives:** a garrisoned zone counts as inside.
- **Display:** the capture bar shows on the objective ring and on the minimap.

### 7B.18 Order queueing and waypoints

- **PC:** Shift and drag adds a waypoint, up to 3. **Phone:** a "+ waypoint" button arms the next drag as an added waypoint.
- **Path preview:** a ghost line shows the path, with column auto-switches marked.
- Any new order without Shift replaces the queue.

### 7B.19 Formation change timings

| From → to | Time | Disordered during change |
|---|---|---|
| Line ↔ Column | 6 s | no |
| Line → Square | 6 s | yes (defense ×0.7) |
| Square → Line | 5 s | yes |
| Column → Square | 8 s | yes |
| Into or out of Garrison | 8 s / 5 s | yes |
| Cavalry Line ↔ Wedge | 3 s | no |
| Light: Loose ↔ Line (close order) | 4 s | no |
| Artillery limber ↔ unlimber | 10 s | n/a |

The Discipline skill shortens all of these, by up to ×0.85.

### 7B.20 Showing it all to the player

- **Regiment card**, for your own regiment, in the bottom left:
  - strength bar, morale bar with state, reload ring, fatigue boot;
  - icons for cover, flanked, disordered, braced, in smoke, enfilade.
- **Tapping an enemy** shows the expected hits per volley from your regiment ("about 6 per volley"), plus their state.
- **Combat words** float briefly at the regiment, at most 1 per 2 s per regiment: FLANKED!, ENFILADE!, IN COVER, BRACED, CHARGE!, FALTERED, ROUTING, RALLIED.
- **Sound cues:**
  - the officer's shouts ("Make ready!", "Present!", "Fire!", "Form square!");
  - a bugle for cavalry;
  - drums for infantry advancing;
  - a volley crack by distance.

### 7B.21 Fire by command (the commander's moment)

This is the core skill moment, the "don't fire until you see the whites of their eyes".

**When it applies:** the regiment is holding fire, has been loaded and holding for at least 5 s, and has a target. The 5-second hold is what makes it a choice rather than a button to tap after every reload.

**What the player does:** press Fire. The regiment then does a full volley, timed to the player's press: "Make ready" 0.8 s, "Present" 0.6 s, then fire.

**Bonuses:**

- Within 50 studs: accuracy ×1.2, and an extra −5 morale on the target.
- Every soldier fires at once, so the morale shock (7.5) is more likely.

**Auto-fire instead:** auto-fire fires as soon as the regiment has reloaded and the target is in range, so it often fires at long range with weak effect.

**Why it matters:** skilled players hold, wait and fire at close range, and newer players are not punished for using auto. This is the main way player skill beats the 10% stat cap.

### 7B.22 Sim modules added by this part

`Sim/Arcs.luau` (arcs, file-by-file eligibility, enfilade), `Sim/LineOfSight.luau`, `Sim/Cover.luau` (cover lookup, line-up snap, garrisons), `Sim/Smoke.luau`, `Sim/Fatigue.luau`, `Sim/Charge.luau` (impact, bracing, bounce, countercharge, pursuit), `Sim/Routing.luau`. Each has its own Lune spec with the numbers in this part as test cases. For example:

- Two 100-stud lines offset by half their width: at 50 studs, 61% ± 3% of files fire fully and 13% ± 3% obliquely; at 150 studs, 82% ± 3% fire fully; squarely opposite, 100%.
- A wall in front gives ×0.5, and the same wall seen from behind gives ×1.0.
- A cavalry frontal charge into a square bounces 100% of the time.
- Fire by command at 40 studs beats auto-fire at 140 studs by at least ×2 kills per volley.
- The defilade, raking and crossfire cases in 7B.23.

`Sim/Stats.luau` (11B.4) is added with Part 11B.

### 7B.23 Defilade, enfilade, raking fire and crossfire

These are the angle-and-ground rules a period officer would expect. They build on 7B.1 (arcs), 7B.3 (sight), 7B.4 (cover) and 7B.5 (height). All numbers are starting values for battlesim.

**Defilade (ground that hides you from fire).** The sim works out defilade from the height grid. It does not hide units from view, because the game has no fog of war (7.8). It protects them from fire.

| Kind | When | Effect |
|---|---|---|
| Reverse slope | Standing 10 or more studs behind a crest, on the far side from the shooter, with line of sight blocked (7B.3, 7B.5) | Musket and rifle fire can't reach. Round shot ×0.3: the ball skips over the crest and mostly flies past. Canister can't reach. Howitzers fire normally, because they lob shells (7B.15) |
| Dead ground | A cell the shooter can't see, because a fold, sunken road or bank hides it (7B.3 fails) | Direct fire can't target it. Howitzers can, at ×0.7 accuracy |
| Partial defilade | The sight line clears the ground by less than 2 studs (only heads and shoulders show) | Hits ×0.75, the same as a hedge. Applies to every soldier slot whose own sight line is partial |
| Sunken road | A map cell type: a road cut 3 or more studs below the fields | Partial defilade from both sides, plus ×0.75 movement for cavalry crossing it |

**How it is computed:** LineOfSight (7B.3) returns `clear`, `partial` or `blocked` for each shooter-target pair, cached for 1 s. The map baker (12.4) also bakes "crest" and "sunken" flags into each grid cell, for the AI and the icons only. Per-slot partial checks run only for the front rank, sampled every fourth file: at most 128 pairs × 10 files × about 40 samples, about 51,000 height samples a second. That is still cheap in Luau.

**Why it matters in play:** a player can walk a line up to a ridge out of reach of enemy muskets, then step forward to the crest, fire by command (7B.21) and step back. Artillery can't stop that except with howitzers. That is the reverse-slope tactic Jeremy asked for, and the AI uses it too (7.8, the HoldBehindCrest action).

**Enfilade (firing along a line) in full:**

| Shooter | Condition | Effect on the target |
|---|---|---|
| Musket or rifle | Shooter in the target's flank band (60° to 135°, 7.4) | Hits ×1.5, flank morale hit −12, "ENFILADE!" |
| Musket or rifle | Shot from the rear arc (more than 135° off the target's facing) | Hits ×1.5, rear morale hit −20, "REAR!" |
| Round shot | Ball path within 20° of the target's frontage (raking fire) | The 60-stud path runs along the ranks, so it passes through far more men. With the diminishing kill chance and the 4-kill cap (7.4), that is about ×2.5 to ×4 a frontal ball, with no extra multiplier. Morale −4 per ball instead of −1.5 per death |
| Round shot | Into a Column from the front or rear | Same effect as raking, because the column is deep |
| Canister | Into the flank | Cone kills ×1.3 |
| Cavalry charge | Flank or rear | Already in 7B.10: angleMult 1.5 / 2 |

Round shot raking needs no special code: the path test in 7.4 already walks every man within 1.5 studs of the ball's path, so a ball travelling along a rank kills more, up to the cap. The spec checks ×2.5 to ×4 against a frontal ball into a 2-rank line.

**Crossfire:**

- A regiment under fire from two or more enemy regiments whose shot directions differ by 60° or more is "in crossfire".
- Effect: morale losses from fire ×1.25 and "CROSSFIRE!" on the target.
- It doesn't change hit chances, so it can't stack into an instant wipe. It makes the target break sooner.

**Defending against these:**

- Square has no flanks. Each face counts as a front, so enfilade never applies to a square. Squares still take raking round shot well, which is why artillery beats squares.
- Refusing a flank: the player can wheel the end of the line with Hold facing.
- Loose order (light): enfilade hits only ×1.2, because the men are spread out.

**Readability:**

- When the player drags a move or facing order, the ghost line shows a small red wedge on any enemy regiment it would enfilade from there, and a red wedge on its own flank if an enemy would enfilade it.
- The regiment card shows a "crest" icon when the regiment is in reverse-slope defilade, and an "exposed" icon when it is raked.

**Lune spec cases (added to 7B.22):**

- A line 15 studs behind a crest takes 0 musket hits from a line below.
- A raking round shot kills ×2.5 to ×4 a frontal one, and never more than 4.
- A square never takes the enfilade multiplier.
- Crossfire raises morale loss by 25% ± 1% and leaves hits the same.



---

## Part 8. Client rendering

### 8.1 Step-0 performance test decides the soldier tech

**Test place:**

- A flat 1,600 × 1,200 map with 5,000 parts of typical props.
- 2 sides in different colors, 16 regiments marching, firing every 20 s, and dying.

**Run it with 250, 500 and 1,000 soldiers on each device and record fps, frame time, memory and network:**

- A low-end Android (about 3 GB of RAM).
- A mid iPhone.
- Jeremy's PC.

**The three options, tested in this order:**

1. **(A) Standard R6 Humanoid NPCs** with Shirt and Pants, like Be a General.
   - Humanoid state machine off: `EvaluateStateMachine = false`, all states disabled except None.
   - Anchored HumanoidRootPart, moved by CFrame.
   - Animations through Animator on near soldiers only, frozen on far ones.
2. **(B) AnimationController rigs** (no Humanoid) with Motor6D poses. Clothing doesn't show, so uniforms are colored parts.
3. **(C) Anchored part soldiers** (6 to 8 parts), moved with one `workspace:BulkMoveTo` per frame and posed with cached offsets.

**Pass mark:** 95th-percentile frame time at 33 ms or less on the low-end Android in a full battle (1,000 soldiers, 154 horses, smoke on, medium quality), as in Gate 0.

**Rule:** take the first option that passes. If none passes at 1,000, then:

1. Draw at most 400 near soldiers on phones. Far soldiers become one tinted mesh per rank group (a "rank strip").
2. If it still fails, shrink regiments (line 60, light 30, cavalry 24).

### 8.2 LOD tiers (any option)

| Tier | Distance | What is drawn | Update rate |
|---|---|---|---|
| Near | under 120 studs, up to the budget (PC 300, phone 120) | full soldier, animated | every frame (30 Hz phones) |
| Mid | 120 to 350 studs | full soldier, pose only changes on events | 10 Hz |
| Far | over 350 studs | one simple mesh per soldier, or a rank strip | 5 Hz |
| Culled | off screen | hidden (transparency or parent nil) | none |

**Budgets per tier on phones** *(estimates, set by the step-0 test)*: near soldiers 120 (PC 300) with hats up to 300 triangles and weapons up to 400; mid soldiers with hats of 60 triangles and weapons of 30, as one merged mesh per soldier where the tech allows; far soldiers as rank strips. Horses as in 8B.5. **Moving BaseParts** (soldier, horse and detail parts that move; the counted unit) on a phone: the cap is set at Gate 0 from the measured numbers *(starting guess 8,000)*; the map's 5,000 static parts come on top. Task 0.2 reports BaseParts per soldier for each option. If the cap would be exceeded, the mid tier on phones becomes one merged mesh per soldier (1 part) first, and only then does the near budget shrink.

The Auto setting doesn't trust `SavedQualityLevel` (often "Automatic") and there is no device-memory API, so at the first Deploy it runs a 5-second frame-time probe and picks the tier from that. The player can override it in Settings.

### 8.3 Poses (≈8)

- The poses are stand, march (a 4-frame loop), make ready, aim, fire (with recoil), reload (a 3-step cycle over the reload time), charge, fall and dead.
- Each regiment has a pose clock, offset by up to 0.4 s per soldier so they don't move like robots.
- With option A, these are short Animation assets on near soldiers. With B and C, they are offset tables.
- Roblox only plays animations owned by the game's owner (or by Roblox). A free pack's animations can be used only if the pack includes the KeyframeSequences **and** its author allows reuse; then Jeremy publishes them from his account. Candidate: Musket Animations 10349255857 (check both). Otherwise Claude writes the poses as offset tables (works for all options), or Jeremy commissions 8 short animations.

### 8.4 VFX budgets (skill animation-vfx.md:867-874)

- **Smoke:**
  - **Each sim smoke cloud (7B.6) is drawn for its full sim lifetime**, so players see the smoke that changes their accuracy: one pooled smoke volume per cloud (a billboard or 2 to 3 large particles re-emitted every 2 s). The pool holds 40, the sim's cloud limit.
  - A short volley burst (`Emit(n)`) at the front adds the look of the shot.
  - Phones and the reduce-smoke setting cut particle count, never lifetime.
- **Muzzle flashes:** particle bursts, never lights.
- **Cannon:** one flash, one smoke puff, a dust kick at each skip.
- **Sound:** a few layered volley sounds chosen by distance (near, mid, far), at most 24 sounds at once, through SoundGroups for the volume settings.

### 8.5 Labels and minimap

- **Labels:**
  - One BillboardGui per regiment (16 in total) showing "Jeremy's 3rd Foot" in the faction color.
  - The label includes a strength pip bar and a morale icon.
  - `AlwaysOnTop`, scales with distance, and `MaxDistance` set to the whole map.
- **Minimap:**
  - Top-right corner, 160 px on phones.
  - Drawn from a pre-baked image of the map plus one dot per regiment, a faction-colored arrow for facing, objective rings and pings.
  - Look-only.

### 8.6 Camera (CameraController)

- **Controls:**
  - RTS-style camera at 40 to 260 studs high, tilted 45 to 70°.
  - PC: WASD or edge pan, wheel to zoom, Q and E to rotate.
  - Phone: two fingers to pan and pinch, a twist to rotate.
  - Gamepad: sticks.
- **Snap to my regiment:** a button and the Space key. Double-tapping your regiment's label also snaps.
- **Bounds:** the map plus a 100-stud margin.

### 8.7 The officer and the camera

- **Command camera (default):** the free RTS camera above. The officer stays with the regiment: the server places him at its center rear (on foot for line and light, mounted for cavalry and artillery) and moves him with it. The player does not steer him.
- **Follow (Jeremy's order):** pressing Follow switches to the chase camera behind the officer. The player walks him with WASD, a thumbstick on phones, or the left stick, and the regiment follows in line behind him, at the regiment's speed. Pressing Follow again, or any other order, goes back to the command camera.
- **Movement authority, by mode:**
  - **Command mode:** the officer's HumanoidRootPart is anchored and the server sets its CFrame each tick at the regiment's center rear. No client physics, so no rubber-banding.
  - **Follow mode:** the root is unanchored and client-owned. `WalkSpeed` = the regiment's speed. The server checks the position every 0.5 s (12.3). The regiment's follow point is the officer's checked position clamped to the nearest passable cell inside the map, so walking him into a river or off the map only moves the regiment to the edge.
- **Mounts:** the horse is part of the officer model (8B.5: rider welded at the `SaddleAttachment` in a riding pose), not a second Humanoid. `HipHeight` is raised to the saddle height while mounted, and the horse plays the gait from the officer's speed.
- **AI regiments have no officer model** (it would cost a Humanoid each for nothing). In camp, every player walks their own avatar normally.
- **The officer can't be hurt.** He has no physical effect: no blocking, no being shot. He is a marker, a camera anchor and the Follow target.

---

## Part 8B. Asset list: weapons, uniforms, hats, horses

This is everything the game needs to look right at launch, with a source for each. The order of preference is Jeremy's: **free Creator Store assets first**, then a small commission or AI-made prop for each gap. Python-script uniforms are not used.

### 8B.1 Asset rules (every asset)

- **Intake:** every asset is opened in an empty Studio place first. Strip every Script, LocalScript and ModuleScript (security-hardening.md: free models are the top source of backdoors). Remove welds to unknown parts, and check for `require(<number>)`.
- **License log:** record each asset in `docs/licenses.md` (task 0.4): asset id, creator, link, what was used, date, and "free to use" status. Skip anything named after another game (Blood and Iron, Guts & Blackpowder) or whose creator page suggests it was ripped.
- **Budgets per soldier at near LOD:** a hat at most 300 triangles, a weapon at most 400, a horse at most 2,500. One texture of 256 px or less per hat or weapon. Far LOD drops hats to one block and weapons to a stick.
- **Pivot and attach:** hats attach at the head's `HatAttachment`, muskets at `RightGripAttachment`, sidearms at a `SideAttachment` on the left hip, packs at `BodyBackAttachment`. Each asset is re-pivoted to its attachment in the intake place, so the SoldierFactory (9B.4) just welds by attachment name.
- **Tint:** each asset is tinted from the regiment's look where it makes sense (hat lace, plume, cockade, saddle cloth), using `SurfaceAppearance.Color` for meshes with a SurfaceAppearance, or the part's `Color` where the texture has transparent tint areas. SurfaceAppearance tinting is a full release; its `Color` is script-writable, while its maps are not (Roblox docs, read Dec 21).
- **Searches below were run on the Creator Store on Dec 21** (toolbox search, names and vote counts only). None of these has been opened in Studio yet. Each one is a candidate until intake passes.

### 8B.2 Weapons

Weapons are gear. Each is a **sidegrade inside the 10% cap** (11B): range against reload against accuracy, never a strict upgrade.

| Id | Weapon (generic name, no real-world pattern names) | Role | Stat shape *(estimate)* | Source candidates (Creator Store id) |
|---|---|---|---|---|
| `wpn_musket_early` | Early flintlock musket, long and heavy (1700 to 1740 look) | Line | starter: no modifiers | ACS 2.0.1 Napoleonic Muskets 8587336685; "Musket" 4805759342 (93%, about 200 votes); "musket" 8998926596 |
| `wpn_musket_long` | Long pattern musket | Line | range +5%, reload +3% slower | same packs, re-textured wood and brass |
| `wpn_musket_short` | Short pattern musket | Line | reload 4% faster, range −5% | same packs, shortened in Studio |
| `wpn_musket_late` | Late musket (1777-style) | Line | aim +3%, reload +2% slower | Napoleonic Muskets pack |
| `wpn_fusil` | Light fusil | Line, Light | reload 3% faster, melee −5% | trimmed musket mesh |
| `wpn_rifle_jaeger` | Short heavy rifle | Light | aim +6%, reload 10% slower, range +20 studs | gap: commission or AI prop |
| `wpn_rifle_light` | Light infantry rifle | Light | aim +4%, reload 6% slower | gap: commission or AI prop |
| `wpn_rifle_long` | Long frontier rifle | Light | range +30 studs, reload 15% slower | gap: commission or AI prop |
| `wpn_carbine` | Cavalry carbine | Cavalry (dismounted fire, later) | cosmetic at launch | Napoleonic Muskets pack (shortest) |
| `wpn_pistol` | Flintlock pistol | Cavalry, Officer | cosmetic at launch; officer prop | [ACS 2.0.1/RCM] Flintlock 18718683494 (90%); Flintlock Pistol 9632424040 |
| `side_bayonet_plug` | Plug bayonet (early) | Line | melee +3%, fire −5% when fixed (only fixed during charges) | gap: simple blade, 1 part |
| `side_bayonet_socket` | Socket bayonet | Line, Light | starter | musket packs usually include it |
| `side_bayonet_sword` | Sword bayonet | Light (rifles) | melee +4%, reload 2% slower | gap: simple blade |
| `side_sabre_light` | Curved light cavalry sabre | Cavalry | charge impact +3% | Cavalry Sabre 248956191; Cavalry Sabre 5016688709 |
| `side_sword_heavy` | Straight heavy cavalry sword | Cavalry | melee +4%, charge speed −2% | Improved Cavalry Sabre 3381134223 (re-shape) |
| `side_lance` | Lance with pennon | Cavalry | charge impact +6%, melee after impact −6% | Lance 14889159431, 843061969 (pennon tinted to the regiment) |
| `gun_light` | Light 3-pounder | Artillery | moves 20% faster limbered, range −15% | Light Cannon and Limber 3161055531 |
| `gun_6pdr` | 6-pounder | Artillery | starter | Napoleonic Era Cannon 15457038560; Medium Cannon and Limber 3160348195 |
| `gun_12pdr` | 12-pounder | Artillery | round shot path +15 studs, limbered speed −15% | Medium Cannon (scaled 1.25) |
| `gun_howitzer` | Short howitzer | Artillery | fires over crests (7B.23), no canister, aim −10% | gap: short barrel on the 6-pounder carriage |
| `off_sword_small` / `off_sword_sabre` / `off_spontoon` | Officer smallsword, sabre, spontoon | Officer | cosmetic | the sabres above; spontoon is a staff plus blade (2 parts) |

**Gun crew tools (looks only):** rammer, sponge, linstock, handspike, powder cart. Built from 2 to 4 parts each in Studio, no outside source needed.

**Musician props (looks only, launch set):** drum (Snare Drum 11535465072, re-painted with the regiment color), fife, bugle (gap: 1 mesh). The drummer and bugler are 2 of the 80 soldiers, not extra slots.

### 8B.3 Uniforms (coats and lower body)

The setting is loosely 1700 to 1820 and not nation-based, so styles are **cuts**, and players pick the colors. Any cut can be combined with any hat. Each role has a starter cut.

| Id | Coat cut | Typical era look | Roles | Source |
|---|---|---|---|---|
| `coat_long` | Long-skirted coat, big cuffs | 1700 to 1750 | Line (starter) | EddieOff1c1al "18th Century" uniforms and "18th Century French Units" |
| `coat_regimental` | Cut-away coat with lapels and turnbacks | 1760 to 1790 | Line, Artillery | EddieOff1c1al French Revolutionary Wars pack |
| `coat_short` | Short-tailed coatee | 1800 to 1820 | Line, Light | EddieOff1c1al Bloody Borodino 1812 (10949899913), Austerlitz packs |
| `coat_light` | Short jacket with wings | 1780 to 1820 | Light (starter) | same packs (light company figures) |
| `coat_hunting` | Green hunting jacket or frontier smock | 1750 to 1815 | Light | gap: base template, then colors by tint |
| `coat_dragoon` | Dragoon coat with aiguillette | all | Cavalry (starter) | EddieOff1c1al packs (mounted figures) |
| `coat_hussar` | Braided dolman plus slung pelisse | 1750 to 1820 | Cavalry | gap: commission (the braiding is the hard part) |
| `coat_lancer` | Plastron-front lancer jacket | 1800 to 1820 | Cavalry | gap: commission |
| `coat_cuirass` | Coat plus breastplate | 1700 to 1820 | Cavalry | breastplate as a 1-part mesh over any coat |
| `coat_artillery` | Plain dark coat, few facings | all | Artillery (starter) | French Revolutionary Wars pack |
| `coat_officer_*` | Officer versions of each cut (gold lace, sash, gorget) | all | Officer | same packs; rank 3 reward (11.2) |

**Lower body:** `legs_breeches_gaiters_white`, `legs_breeches_gaiters_black`, `legs_trousers` (late look), `legs_overalls` (cavalry), `legs_boots_riding` (cavalry and officers).

**Kit:** crossbelts, cartridge box, knapsack with blanket roll, canteen. These are near-LOD detail parts (1 to 2 parts each) for every option, colored with the belts color, because anything drawn in a tinted shirt would take the coat color (9B.3).

**Color slots on every uniform:** coat, facings (collar, cuffs, lapels, and lace if chosen), belts, lower body. Four slots, each from the 24-color palette (9B.2). Lace is "in the facings color" or none (9B.3).

**What "real uniforms" means for each soldier tech from the step-0 test (8.1):**

- **Option A (Humanoids, like Be a General):** classic Shirt and Pants templates, built as described in 9B.3.
- **Option B or C (no clothing):** the coat is colored body parts, plus 3 to 4 thin "detail" parts for facings, lapels and belts, each colored from the slots.

### 8B.4 Hats

| Id | Hat | Era look | Roles | Source candidates |
|---|---|---|---|---|
| `hat_tricorne` | Tricorne, laced edge | 1700 to 1790 | Line (starter), Artillery | Tricornes 8277354730; Tricorne 5050862519; Tricorne 109448432383240 |
| `hat_bicorne_athwart` | Bicorne worn side to side | 1790 to 1805 | Line, Cavalry (starter), Artillery, Officer | Napoleonic Bicorne 8431554325 |
| `hat_bicorne_fore` | Bicorne worn front to back | 1800 to 1820 | Officer | same mesh, turned 90° |
| `hat_mitre` | Grenadier mitre cap | 1700 to 1770 | Line | gap: AI prop or commission (simple shape) |
| `hat_bearskin` | Bearskin | 1760 to 1820 | Line (grenadier look) | Old Guards Bearskin Pack 8541201095; Bearskins 110203283509069 |
| `hat_shako_stovepipe` | Stovepipe shako | 1800 to 1812 | Line, Light, Artillery | French shakos 11164591248 |
| `hat_shako_belgic` | False-front shako | 1812 to 1816 | Line, Light | russian shakos 14416887619 (closest shape) |
| `hat_shako_bell` | Bell-top shako | 1812 to 1820 | Line, Artillery | French shakos pack |
| `hat_round` | Round hat, turned-up brim | 1780 to 1810 | Light, militia look | gap: 1 mesh |
| `hat_light_cap` | Leather light-infantry cap with crest | 1770 to 1800 | Light (starter) | gap: 1 mesh |
| `hat_jaeger` | Brim turned up on one side | 1750 to 1815 | Light | gap: tricorne mesh, edited |
| `hat_tarleton` | Crested leather helmet | 1780 to 1812 | Cavalry | gap: commission (season 1) |
| `hat_dragoon_helm` | Brass helmet with horsehair mane | 1760 to 1820 | Cavalry | gap: commission |
| `hat_busby` | Fur busby with bag | 1780 to 1820 | Cavalry (hussar) | EddieOff1c1al hussar figures, Russian hussar 18e 15076794996 |
| `hat_mirliton` | Winged mirliton | 1750 to 1800 | Cavalry (hussar) | gap: 1 mesh |
| `hat_czapka` | Square-topped lancer cap | 1800 to 1820 | Cavalry (lancer) | gap: commission |
| `hat_forage` | Forage cap | all | any (camp look) | gap: 1 mesh |

**Hat tint slots:** body color, lace or band, plume, cockade. The cockade is always the faction color, so sides read at a glance even if both players pick red coats (task 5.3).

**Launch count:** 8 coat cuts (all in 8B.3 except hussar and lancer) × 4 color slots, 14 hats (all in 8B.4 except Tarleton, dragoon helm and czapka), 16 weapon and sidearm items (all in 8B.2), 4 guns. Every starter item is from a free pack or built by Claude. Season 1 adds the commissions: hussar dolman, lancer jacket, Tarleton, dragoon helm, czapka.

### 8B.5 Horses

Cavalry, mounted bearers, officers of cavalry and artillery, and artillery limbers all need horses. This is the asset with the most risk, so it is tested in **M0**, not later.

**How many on screen:** a side has at most 3 slots that aren't line infantry once its 4 line and 1 light are placed, so the worst case is 2 cavalry + 1 artillery per side. That is 2 × (64 cavalry horses + 10 limber horses + 3 officer horses) = **154 horses** in one battle. The step-0 test (8.1) adds all 154 horses to its 1,000 soldiers.

**What the horse model needs:**

- A rig with 14 to 18 parts or bones: body, neck, head, 4 legs with 2 to 3 joints each, tail.
- Animations (or poses for option B/C): idle, walk, trot, gallop, rear (charge start), fall, dead. Seven tracks in all. The client picks the gait from the sim speeds in 7.3: walk up to 12 studs/s, trot up to 20, gallop above 20 (charge 32).
- A `SaddleAttachment` where the rider is welded, and a `HitchAttachment` for limbers.
- 2,500 triangles or fewer, one texture, and coat colors through tint: bay, chestnut, black, grey, dun.

**Free candidates (Creator Store, Dec 21):**

| Id | Name | Votes | Notes |
|---|---|---|---|
| 3381058398 | horse rigged and animated | 75%, about 50 votes, no scripts | Best first try: already rigged and animated |
| 101755068593529 | Rigged Mount Pack x8 Animated Horse Wolf Saddle | new, no votes, no scripts | 8 mounts with saddles; check horse quality |
| 4924115616 | Animatable Horse | no votes, no scripts | Rig only; needs our own animations |
| 7915666367 | Horse (Animator edition) | no votes, no scripts | Rig only |
| 9846597451 | Cavalry Horse | no votes, no scripts | Check if it has a saddle cloth |

**Animation licensing:** as with soldiers (8.3), Roblox plays only animations owned by the game owner. If a pack includes its KeyframeSequences and allows reuse, Jeremy re-publishes them from his account. If not, Claude writes the gaits as pose tables (Motor6D offsets, interpolated), which work for every option.

**Fallback if no free horse passes:** a commissioned low-poly horse with 8 animations (Talent Hub or Fiverr, a small fixed fee, *(estimate)*). An AI-generated horse is a last resort, because quadruped auto-rigging is unreliable.

**How mounts work in code (`Controllers/Mounts.luau`):**

- The horse is the root. The rider (an R6 soldier for option A, a part soldier for B/C) is welded to `SaddleAttachment` and plays a "ride" pose. No Humanoid seat and no physics.
- Horse and rider are moved together by CFrame, the same as foot soldiers: one `BulkMoveTo` or anchored root per mount.
- **Gait from speed:** the client picks the gait from the regiment's snapshot speed, and sets `AnimationTrack:AdjustSpeed(speed / gaitSpeed)` so the hooves don't slide.
- **LOD:** near horses animate every frame (at most 40 on phones). Mid horses are a single 500-triangle mesh with no rig, swapped between 3 pose meshes (stand, trot, gallop) at 10 Hz. Far horses become one mesh with the rider merged on top.
- **Footprint:** cavalry spacing is 4 studs (7.2). The horse body is 2 × 5 studs. In Wedge, the slot math keeps horses from overlapping.
- **Officer horse:** a cosmetic slot (`off_horse_*`); rank 5 unlocks a grey (11.2).
- **Limber teams:** 2 horses per limber at near LOD, 1 at mid, none at far (the limber just slides). This alone saves about 40 horses at a distance.

**M0 gate for horses:** 154 horses plus 1,000 soldiers hold the Gate 0 pass mark on the low-end Android. If it fails, near horses drop to 20 on phones and mid horses freeze in one pose.

### 8B.6 Flags, poles and camp props

- **Flag:** a skinned flag mesh 6 × 4 studs with a grid of 5 × 3 bones (9C.4), on a pole with a finial (spearhead, ball or crown, 1 part each).
- **Camp props:** tents, a fire, stacked muskets, a supply wagon, a drum stack. Free low-poly packs are enough here; pick any with high votes and no scripts.
- **Map props:** see Part 10B.

### 8B.7 Gaps to fill and how

| Gap | Count | Plan |
|---|---|---|
| Rifles (3), plug and sword bayonets, howitzer barrel | 6 | Claude builds them from 3 to 8 parts in Studio, or generates low-poly props with the Meshy tools in this project (no characters, so AI props are fine). Jeremy approves the look |
| Hats: mitre, round hat, light cap, jaeger, mirliton, forage cap | 6 | Same as above. Simple shapes, under 300 triangles |
| Hussar dolman, lancer jacket, dragoon helm, Tarleton, czapka | 5 | Commission one artist for the set in season 1, or launch without them |
| Hunting jacket, frontier smock templates | 2 | Shirt templates drawn from the EddieOff1c1al light-infantry figures (re-colored, not script-made) |
| Horse (if free candidates fail) | 1 | Commission |

**Asset intake test (task 0.6):** a place with every launch asset on a grid, each on a near and a far soldier, in 3 color sets. Jeremy signs off from screenshots. The mapcheck-style script `tools/assetcheck.luau` fails any asset with scripts, over-budget triangles, a missing attachment or no license entry.

---

## Part 9. UI

### 9.1 Screens

| Screen | Where | Main parts |
|---|---|---|
| Camp HUD | camp | role picker (owned roles, trials), Play status ("Next battle in 0:42"), barracks, quartermaster, orders board, settings, invite friends |
| Barracks | camp, any time from the menu | soldier turntable (ViewportFrame) + a block of 12; tabs Uniform, Hat, Flag, Name, Gear, Skills; Owned / gold / Premium on every item |
| Quartermaster (shop) | camp | Gear, Looks, Unlocks, Gold, Commander (the season pass tab arrives in season 1; there are no game passes at launch); best value first (anchoring); live prices from MarketplaceService |
| Orders board | camp | 3 daily orders with reroll, 5 weekly, login calendar, first-win status |
| Deploy panel | deployment | countdown, Ready, formation picker, role card, drag your regiment inside the zone |
| Battle HUD | battle | ticket bars (top), timer, minimap (top right), context bar (bottom), ping button, regiment card (strength, morale, reload ring), kill feed (small) |
| Results | after a battle | win or loss, your stats, XP and gold with reasons, honors earned, one tip (first 5 battles), next-battle countdown |
| Tutorial overlay | first battle | one instruction at a time with an arrow; you do each step to continue |
| Settings | everywhere | quality, reduce smoke, colorblind, volume, invert camera |

### 9.2 Battle input state machine (InputController)

```
Idle
 ├─ touch/mouse down on own regiment or its label → PendingDrag
 │     ├─ moved > 12 px → Dragging (show the ghost line + facing arrow)
 │     │     └─ release → send Move(x,z,facing) → Idle
 │     └─ release without moving → Selected (context bar highlights)
 ├─ touch/mouse down elsewhere → camera pan/pinch (CameraController)
 └─ context bar button → send order (Charge targets the nearest enemy in the arc,
                         or the one tapped next while the button is armed)
```

- **Touch:** the context bar is custom ImageButtons using `Activated` (not CAS auto-buttons), 56 px tall, inside the safe area. Text is at least 14 pt.
- **PC keys:**
  - 1 to 5 for the context buttons.
  - F for fire now, H for hold fire, C for charge, Z for follow, X for halt.
  - Tab cycles formations.
- **Gamepad:** a right-stick cursor, A to set a move point, the d-pad for orders, and `GuiService:Select` for menus.

### 9.3 UI rules (skill gui-systems.md)

- **Layout:** scale-based layout with an AnchorPoint on every frame, plus UISizeConstraint and UIAspectRatioConstraint. A small-screen layout kicks in below 600 px wide.
- **DisplayOrder:** modals 100, toasts 50, HUD 10.
- **Theme.luau** holds the fonts, the palette and spacing.
- **Lists:** pooled cards in scrolling lists. Never build GUI every frame.
- **Feel:** TweenService with Back for things appearing, Quad for fades, Linear for bars.
- **Behaviour:** buttons are disabled while waiting for the server, there are no yields in handlers, and purchases are checked on the server.

---

## Part 9B. The customizer: how it works technically

The customizer covers the uniform, hat, weapons and flag of each regiment, plus the officer's look. Every player sees every other regiment's look, so it has to be small to send, quick to build, and safe.

### 9B.1 The look recipe (data)

A look is a **recipe of ids and palette numbers**, never textures or free-form values. It is saved in `RegimentSave.look` (5.2) and sent to every client at Deploy.

```lua
export type RegimentLook = {
	coat: string,          -- "coat_short"
	legs: string,          -- "legs_breeches_gaiters_white"
	hat: string,           -- "hat_shako_stovepipe"
	colors: { coat: number, facings: number, belts: number, legs: number,
	          hatBody: number, hatTrim: number, plume: number, saddle: number },   -- palette indices 1..24
	lace: "facings" | "none",   -- lace cut-outs show the facings color (9B.3)
	flag: FlagRecipe,      -- 9C.2
	horse: string?,        -- cavalry: "horse_bay"
}
-- Weapon, sidearm and equipment are GEAR (RegimentSave.gear), the single authority. They are shown on the soldier,
-- but not stored in the look: LookCodec copies them from gear when encoding for the wire.
```

- **Size on the wire:** each id is sent as its u16 `wireId` (below), and each color as a u8: 7 ids (coat, legs, hat, horse, plus weapon, sidearm and equipment from gear) × 2 + 8 colors + 1 lace byte + 12 flag bytes = 35 bytes. So 16 looks are 560 bytes, plus filtered names and veterancy titles, in the `BattleStart` message once per battle.
- **The server builds `stats` from the gear ids** (11B.4). Looks never change stats; gear does, and gear is also shown.

### 9B.2 Palette and faction color

- **24 cloth colors**, fixed indices 1 to 24, chosen from period dyes: madder red, scarlet, crimson, dark blue, royal blue, sky blue, dark green, rifle green, white, off-white, buff, yellow, orange, black, grey, brown, purple, light green, pink facings, and so on. Defined once in `Config/Palette.luau`.
- **Faction color** is separate from the palette. Each player has a preferred faction color in Settings. Per battle, each side's faction color is the preference of its highest-ranked human (a default pair if the side is all AI), and the server swaps one side to a contrast color if the two are too close (a ΔE check in Lab color). It is used on the cockade, plume tip, pole streamer and floating label, so sides read correctly even when both players pick red coats.
- **Colorblind setting:** faction colors switch to a blue and orange pair, and labels add a side shape (circle or diamond).

### 9B.3 How a uniform is built on a soldier

This depends on the soldier tech the step-0 test picks (8.1).

**Option A: standard Roblox characters (Humanoid R6), like Be a General.**

Facts this relies on (Roblox docs, read Dec 21):

- `Clothing.Color3` tints the whole Shirt or Pants texture.
- Transparent pixels in a classic clothing template show the body part's color underneath (BodyColors).
- `ShirtTemplateContent` does **not** accept an EditableImage, so shirts can't be painted at runtime.

`Color3` tints **everything opaque** in the shirt, so anything drawn in the template (lace, buttons, belts) takes the coat color too. Only transparent areas show a second color, and on the torso that second color is the Torso's BodyColor. So each coat cut is built like this:

1. **The Shirt:** one near-white template per cut, with shading and seams, tinted with `Color3` = the coat color.
2. **Transparent cut-outs on the torso** (collar, lapels, and lace loops if the player picks lace) show the Torso's BodyColor = the facings color. So lace is either "in the facings color" or "none". There are 2 shirt assets per cut (with and without lace cut-outs), so 8 cuts need 16 shirts.
3. **Hands** are transparent and show the arms' BodyColor = the skin tone (4 skin tones, picked per soldier from his slot number).
4. **Detail parts at near LOD only:** 2 cuff rings and 2 crossbelts, welded to the arms and torso, colored with the facings and belt colors. Mid and far soldiers show coat and facings only; at that size the coat, hat and faction band are what matter.
5. **Officers** use their own shirts with gold or silver lace baked in, and `Color3` left white. Their coat area is transparent and shows the Torso and arm BodyColors = the coat color; their hands are baked white gloves. There is one officer soldier per regiment, so this costs nothing.

**Memory risk:** Roblox composites a texture per clothed character. 1,000 soldiers in 16 looks with 4 skin tones may cost more memory than the M0 test measured with two colors, so task 0.2 uses 16 different looks, 4 skin tones and Shirt plus Pants on every soldier, and records memory.

Pants work the same way: a near-white template per lower body, tinted with `Color3` = the legs color.

The Advanced Classic Clothing module (DevForum, "layered 4K texture rendering for classic clothing") is a possible upgrade for sharper uniforms. It is not used until it has been read and tested *(unverified)*.

**Option B or C: no clothing.**

- The coat is the color of the body parts. Thin detail parts give facings, lapels, turnbacks and belts.
- Same recipe, same palette. Only `Controllers/SoldierFactory.luau` changes.

### 9B.4 SoldierFactory (client)

1. At Deploy, the client receives all 16 looks.
2. For each regiment it builds **one template model** per soldier kind: private, drummer, bearer (with the flag), mounted rider, gun crew, and the officer. It caches them by a hash of the look, so the same look reuses its templates next battle.
3. **Soldiers come from a pool, not fresh clones.** At join, the client creates a pool of about 1,020 rigs (every slot full, bearers included) plus 16 officers, spread over the loading screen. At Deploy each rig is re-skinned for its regiment: clothing ids, colors, hat and weapon swapped in, at most 100 rigs per frame. Cloning 1,000 rigs of about 12 instances each in one go would stall a 3 GB phone.
4. The only per-soldier variation is skin tone and a tiny height change (±3%), seeded by slot number, so every client draws the same men.
5. **Build budget:** under 50 ms per frame during Deploy, all done before the countdown ends.
6. **Far LOD:** each regiment also gets a far mesh or rank strip, tinted with the coat color, **plus a faction-color band** on the heads (a second vertex-color row or a thin part), so two red-coated sides still differ at maximum zoom.

### 9B.5 Server checks (Loadout remote)

`SetLoadout(roleId, slot, buffer)`: one buffer holds both the gear and the look, validated together.

**Stable ids:** every Catalog entry carries a fixed numeric `wireId` that is append-only and never reused, so saved recipes and ownership checks survive catalog reordering. A Lune spec fails if a committed `wireId` changes.


- Allowed only in camp, never during Deploy or Battle. Rate limit 2 per second.
- The buffer has the exact length, every index is in range, and every id exists in the Catalog.
- Every id is **owned** (in `profile.owned`) or is a free starter item.
- Every id is **allowed for the role**: no lances on line infantry.
- The flag passes `FlagRules.validate` (9C.5).
- On success, the server saves to the profile and replies with `LoadoutSaved`. On failure, the reply names the reason, and nothing is saved.

### 9B.6 The Barracks screen (UI)

- **Live preview:** a ViewportFrame with the soldier on a turntable and a block of 12 behind him, built by the same SoldierFactory code, so the preview always matches the battle.
- **Tabs:** Uniform (cut, then 4 color slots and lace), Hat (hat, then 3 color slots), Gear (weapon, sidearm and equipment with their stat shapes), Skills (11B), Flag (9C.6), Horse (cavalry), Name.
- Changes show instantly in the preview and are saved only on **Save**. Undo goes back one step. Randomize picks owned items and pleasing color sets from a list.
- **Locked items** show in the list with their price (gold or Robux). Selecting one shows it on the preview with a "Try on" badge, and Save asks to buy it first. No prompt appears without a tap (11.6).
- **Presets:** 12 ready looks per role ("Line infantry 1750", "Rifle company 1810", and so on), all built from free items, so new players start with a good look.

### 9B.7 How we prove the customizer works

| Test | How | Pass |
|---|---|---|
| Recipe round trip | Lune spec: encode and decode 10,000 random looks | Every look comes back the same |
| Validator | Lune spec: unowned item, wrong role, out-of-range color, bad length | All rejected with the right reason |
| All combinations render | `tools/looksheet` Studio script: every cut × every hat in 3 color sets, near and far | Jeremy signs off the screenshot sheet |
| Matches across clients | Two-client playtest: player A saves a look, player B sees it in the next battle | Identical |
| Build cost | Deploy with 16 different looks on the low-end Android | No frame over 50 ms, all done before the countdown ends |
| Readability | 4 screenshots with both sides in red coats | The faction color is the first thing a tester names |

---

## Part 9C. The flag designer

Each regiment carries its own flag, made by the player from curated pieces. The two bearers carry it, it waves, and everyone in the battle sees it. Free-hand drawing and text are not allowed (moderation, 9C.5).

### 9C.1 What a flag is made of

| Layer | Choices at launch | Colors |
|---|---|---|
| Field pattern | 24: plain, 2 stripes (horizontal or vertical), 3 stripes (both ways), quartered, cross, Nordic cross, saltire, canton, border, chevron, diagonal, hoist triangle, pall, checkered, cross with border, and others | 1 to 3 palette colors |
| Emblem 1 | 40: star, crown, laurel wreath, generic eagle, lion, horse, stag, bear, wolf, sun, oak leaf, castle tower, anchor, tree, crossed cannons, crossed swords, grenade, bugle horn, numerals 1 to 9, and others | 1 color |
| Emblem 2 (optional) | the same list, never at the same position as emblem 1 | 1 color |
| Emblem position | center, canton, hoist, fly, top band | n/a |
| Emblem size | small, medium, large | n/a |
| Edge | none, gold fringe, silver fringe | n/a |

Numerals are emblems, so players can show their regiment's number without any text.

### 9C.2 The recipe

```lua
export type FlagRecipe = {
	pattern: number,            -- 1..24
	fieldColors: { number },    -- 1..3 palette indices
	emblems: { { id: number, color: number, pos: number, size: number } },  -- 0..2
	edge: number,               -- 0 none, 1 gold, 2 silver
}
```

On the wire it is **exactly 12 bytes**: pattern u8, fieldColors u8 × 3 (0 = unused), emblemCount u8, emblem 1 {id u8, color u8, pos u4 | size u4}, emblem 2 the same, edge u8. Pattern and emblem ids are their stable `wireId`s (9B.5). The same 12 bytes go into the look recipe (9B.1).

### 9C.3 How a flag is drawn: one compositor, used everywhere

- **`Shared/Looks/FlagCompose.luau`** is pure Luau. It takes a recipe and returns a 256 × 160 RGBA `buffer`. Patterns are drawn from geometry in code (stripes, crosses, triangles). Emblems are 1-bit masks stored as run-length data in `Shared/Looks/FlagMasks.luau`, made offline from SVG files by `tools/maskbake` and committed.
- Because it uses no Roblox APIs, the compositor runs **in Lune for tests** (9C.7) and **on the client in the game**, and the output is pixel-identical in both.
- **On the client:**
  1. `AssetService:CreateEditableImage({ Size = Vector2.new(256, 160) })`.
  2. `img:WritePixelsBuffer(Vector2.zero, img.Size, buf)`.
  3. Set the flag's `MeshPart.TextureContent = Content.fromObject(img)`. The Barracks preview uses `ImageLabel.ImageContent` with the same image.
  4. Optional: the EditableImage docs (read Dec 21) suggest `AssetService:CreateDataModelContentAsync` to turn a finished image into normal content and then destroying the EditableImage, to save memory. Use it only if it works in the test place; otherwise keep the 16 EditableImages (about 2.6 MB) and destroy them at battle teardown (10.3).
- **Memory:** one image per regiment, shared by both bearers. 16 × 160 KB is about 2.6 MB before conversion.
- **Needs a game setting:** EditableImage fails in published games unless the setting is on. It is called **Enable Mesh / Image APIs** in the Creator Dashboard (Configure, Settings) and **Allow Mesh / Image APIs** in Studio (Experience Settings, Security); either one sets it. That is a J task (task 5.4). The published-game test (9C.7) catches it if it is off.
- **Fallback** (if the setting is off, or the image call fails in its pcall on a device): the flag is drawn from up to 5 stacked copies of the flag mesh: up to 3 for the pattern's color regions and up to 2 for the emblems. Each has a pre-uploaded mask texture on a cloned SurfaceAppearance, tinted with `SurfaceAppearance.Color` (script-writable; the maps are not). Stacked see-through meshes can sort badly and cost more, so it is only the fallback, and it is held to "recognizably the same", not pixel-identical.

### 9C.4 The flag mesh and waving

- A skinned flag mesh, 6 × 4 studs, with 5 × 3 bones. The pole has a finial and a faction-colored streamer tied at the top, so the side reads even if a flag looks like the enemy's. The streamer replaces the faction flag on one bearer that the game plan first described: both bearers now carry the player's own flag.
- **Waving:** the client moves the bones with a sum of two sine waves along the fly, scaled by the map's wind (7B.7). Near flags (at most 8) update every frame, mid flags at 10 Hz, and far flags stand still.
- **Where flags appear:** carried by the 2 bearers, on the regiment's minimap marker (as a small icon), on the Results screen, and on the player's tent in camp.

### 9C.5 Moderation

- **Curated pieces only.** No uploads, no free drawing, no text.
- **No piece is rotatable.** Crosses and bars can't be turned, so they can't be used to make hate symbols.
- **Blocked combinations:** `Config/FlagBlocklist.luau` lists pattern, emblem and color combinations that resemble hate or extremist symbols. It matches **color families** (red, white, black, blue, and so on), not exact palette indices, because the palette has several reds. It is seeded with at least:
  - a red field with a white disc and any black emblem;
  - a saltire with stars in red, white and blue;
  - rayed-sun designs on white;
  - **numeral pairs** that are hate codes (for example 88, 14, 18, 28 and others on published hate-symbol lists), in either order.
- **Rules in code:** two emblems can't share a position; numerals can't be paired with certain emblems from the list. The blocklist is reviewed by a person before launch, using the contact sheets from 9C.7 test 3.
- **Server check (`FlagRules.validate`):** ranges, ownership of premium pieces, the blocklist. Done inside the Loadout check (9B.5).
- **Report:** tapping another regiment's label in camp or Results offers "Report flag" (`ReportFlag`, 6.1). Reports go to the moderation log (12.2). A moderator command resets that flag to the default, and the reset is applied live in every server by the flag's recipe hash (MessagingService). Repeat offenders lose flag editing (`moderation.flagEditBanned`).

### 9C.6 The designer screen

- **Tabs:** Field, Emblems, Colors, Edge.
- **Preview:** the waving flag in a ViewportFrame, plus a small "seen from 300 studs" thumbnail, because that is how most players will see it.
- **Buttons:** Randomize (owned pieces only, from color pairs that read well) and 12 preset flags.
- **Premium pieces:** extra emblem sets sold in "Uniform and flag sets" (11.6). The base set is free.
- On phones, every control is at least 44 px and fits one thumb (gui-systems.md).

### 9C.7 How we prove the flag designer works

| # | Test | How | Pass |
|---|---|---|---|
| 1 | Recipe | Lune spec: 10,000 random recipes encode and decode | All identical |
| 2 | Golden images | `tools/flagrender` (Lune) writes PNGs for 50 fixed recipes. Jeremy approves them once; after that CI compares every build pixel for pixel | No difference, unless the change is intended and the goldens are updated |
| 3 | Moderation sheets | Render every pattern × emblem pair (24 × 40 = 960) and every emblem × emblem pair (40 × 40 = 1,600) at 64 px, in two color sets and at each position, into contact sheets | Reviewed by a person; every bad combination is added to the blocklist, and its test (below) fails before it is added and passes after |
| 4 | Blocklist | Lune spec: every listed combination is rejected by `FlagRules.validate` | All rejected |
| 5 | Device cost | 16 random flags on the low-end Android, waving | Under 5 MB extra memory and under 1 ms per frame for waving |
| 6 | Published game | Publish to a private test place with the setting on, and open it on a phone | The flag texture shows. With the setting off, the fallback shows instead |
| 7 | Other players | Two-client playtest | Player B sees player A's flag exactly as A designed it |
| 8 | Fallback | Force the fallback with a debug setting | The same pattern, emblems and colors are recognizable side by side with the golden images at 64 px |

---

## Part 10. Server loop and match flow (MatchService)

### 10.1 States

`Camp` (60 s, or 20 s if everyone has readied up) → `Deploy` (45 s) → `Battle` (up to 15:00) → `Results` (20 s) → `Camp`.

The server broadcasts only state changes, each with an `endsAt` server time (unlike the skill's per-second loop, multiplayer-networking.md:706).

### 10.2 Slots and joining

- **Slot table:** a fixed 8 per side, filled with the side template. Each slot can be AI or a human.
- **Joining in Camp:** the player picks a role (owned, or a trial). They go to the side with fewer humans, unless they are in a party, in which case they join the party's side. The slot rules are line 4 or 5, and 1 or 2 of each other role.
- **Joining mid-battle:**
  - Possible in the first 10 minutes.
  - The player takes over an AI regiment of a role they own **where it stands**, with the same men, morale and orders. Only its look and its stats change to the player's. That way joining never gives a free heal.
  - Not allowed while that regiment is in melee or broken (the next free one is offered).
  - A `SlotOwnerChanged` event tells every client, so the label changes.
  - After minute 10, the player can watch, or play a Skirmish vs AI until the next battle.
- **No slot for an owned role (loaner).** A side has at most 5 line slots, so in a full server some line-only players find every line slot taken. Then the player gets a **loaner regiment** of a free role: AI-level stats (11B.4), the default look, no trial spent, full rewards, and its skill XP is banked for that role in case they unlock it later. Logged as `no_slot_for_owned_role` (12.5).
- **Taking over mid-battle:** on `SlotOwnerChanged`, every client rebuilds that regiment's soldier templates from the new look over up to 10 frames (9B.4). The regiment's stats are recomputed once, at takeover, then frozen (11B.4).
- **Leaving** works the same way in reverse: the AI takes over in place.
- **Rewards:** they accumulate per battle id while the player is in it, and are paid at battle end or when the player leaves. A player who rejoins the same battle is paid only the difference at the end. The battle id is `JobId .. ":" .. counter` on the server; on the wire it is the byte `counter % 256` (6.2).
- **AFK (worked out on the server, never trusted from the client):**
  - Counts as activity: accepted Orders, Pings, quick chat and Ready. In Follow mode, each 0.5 s position check where the officer moved 2 studs or more also counts (at most one activity per 5 s for the reward rule below). There is no client heartbeat remote.
  - 90 s without activity hands the regiment to the AI. Rewards stop until the player is active again.
  - Rewards for a stretch of time need at least one accepted order per 120 s of it, so an auto-firing regiment with a script tapping a button earns nothing.
  - 10 minutes AFK in Camp kicks the player (frees the slot).
- **Players and characters:**
  - `Players.CharacterAutoLoads = false`.
  - OfficerService spawns the officer avatar at the regiment (on foot or mounted) at Deploy, and puts players back at the camp at Results.

### 10.3 Battle teardown

At Results, the battle's Trove destroys every instance, connection and table it created, including the flag EditableImages (9C.3). A test runs 20 short battles back to back in one server (a debug setting gives 30 tickets and 60-second battles) and checks that memory stays flat (within ±5%) between the 2nd and the 20th battle.

### 10.4 Deploy (45 s)

- Each side has a deployment rectangle (400 studs deep × the map width, see the game plan 3.1).
- During Deploy, the player drags their regiment to a start spot and facing inside the rectangle (snapped to the 10-stud grid) and picks a formation. Orders outside the rectangle are refused until the battle starts.
- AI regiments take default spots from the side planner. Humans start on their slot's default spot.
- A Ready button. When every human on both sides is ready, the battle starts early.
- The Deploy panel (9.1) shows the countdown, Ready, the formation picker and the role card.

### 10.5 Map swap without hitches

- **Terrain can't be swapped.** Smooth Terrain exists only as the single `Workspace.Terrain`, so it can't be re-parented. Every map's terrain is therefore authored **permanently in Workspace, each map at its own origin** (for example 3,000 studs apart along X), with the camp and the Tutorial Field at their own origins too.
- **Only the props move.** Each map's prop folder (buildings, walls, fences, trees) sits in ReplicatedStorage from server start, so every client downloads it once while joining. At Deploy the server moves the chosen map's prop folder into Workspace under that map's origin and the old one back. Only the parent change replicates.
- **Coordinates are relative to the map's origin.** Sim, the grid file, snapshots and orders all use map-local coordinates (0 to 1,600 by 0 to 1,200). Only the client renderer and the camera add the origin. The camera bounds (8.6) are the current map's bounds.
- **At most 3 maps ship in one build** (terrain for all of them is in the place, and memory grows with each). A season that adds a map retires one from rotation, or the step-0 memory numbers say how many fit.
- Lighting and sky come from a preset per map, applied at the same time.
- Gate: no frame over 200 ms on the low-end Android during a map swap. If two maps in memory cost too much on phones, the client streams the next map's assets during Camp with `ContentProvider:PreloadAsync`.

### 10.6 Tutorial (TutorialService)

- New players (`tutorialDone = false`) go straight from spawn to the TutorialField, a small fenced field beside the camp.
- The tutorial runs **on the player's own client**: the Sim modules are pure Luau, so the client runs a private copy against 2 weak AI regiments. The TutorialField's terrain sits permanently at its own origin beside the camp (10.5); its props are cloned from ReplicatedStorage into the player's Workspace on their client only. Nobody else sees the props or the tutorial regiments, it costs the server nothing, and it needs no teleport. When it ends, the client tells the server `TutorialDone`. The server accepts it once and grants only small starter rewards, so faking it gains nothing.
- While in the tutorial, the client ignores the live battle's snapshots (battle id) and hides the live map.
- **Steps** (each finished by doing it): drag to move, Fire now, auto-fire explained, form square as cavalry comes, try one cavalry charge (control switches), fire one gun, win.
- **Timing:** 4 to 5 minutes. The first order comes within 10 s of the first tutorial prompt, and the first volley within 30 s.
- **After the win:** name your regiment and pick its colors (skippable, with defaults). Then join the next public battle.
- **Skip:** the tutorial can be skipped after step 2.

---

## Part 10B. Map layouts and their assets

### 10B.1 Rules for every map

- **Size:** about 1,600 × 1,200 studs of playable ground (game plan 3.1), with a 100-stud border of scenery that can't be entered.
- **Deployment:** each side has a 400-stud-deep zone at a short end. About 800 studs of open play between them.
- **Fair by rotation or mirror:** every map is the same for both sides when turned 180° around the center, or mirrored across the center line (The Ridge). The sketches below are not exact. The map checker (12.4) decides: it measures each objective's walking distance from both zones (within 5%), and compares artillery hills and cover on each side.
- **Budget:** 5,000 parts or fewer, not counting Smooth Terrain. Hedges and walls are long single parts or meshes, not one part per stone.
- **Must have:** 2 or 3 objectives, at least one artillery hill per side with a sight line to the center (mapcheck), cover on both flanks, open ground for cavalry, and at least one place where reverse-slope defilade works (7B.23).
- **Baked data:** the map baker writes height, terrain class, cover type and direction, crest and sunken flags, and passable cells to `MapName.grid.luau` (12.4).
- **Variants:** each map lists which weather and times of day it allows (7B.7).

Sketches below are **illustrative and not to scale**: they show what is where, and mapcheck decides symmetry and sizes. Side 1 deploys on the left, side 2 on the right. `A B C` = objectives, `#` = woods, `=` = hedge, `H` = buildings (garrison), `^` = hill, `~` = river, `|` = bridge, `:` = ford, `S` = sunken road, `W` = wall.

### 10B.2 Farmland (launch map, M2)

```
 ##..........==........==..........##
 ##...^^.....==...H....==.....^^...##
 .....^^..........HH.A.........^^....
 [1]..........==..........==......[2]
 ....^^.........B.HH..........^^.....
 ##..^^.....==....H.....==.........##
 ##..........==........==..........##
```

- **What it teaches:** basic line battles. Open center, hedges for cover, a farm to garrison, low hills for guns.
- **Objectives:** A, the farmyard (garrison, 2 zones); B, the orchard crossroads (open).
- **Tactics it allows:** hedge lines, flanking through the woods at the corners, cavalry sweeps on the open center.
- **Assets:** fences and hedges, 1 farmhouse with barns, an orchard, corner woods. About 3,800 parts.

### 10B.3 River Crossing (M7)

```
 ##.........==.......~~.......==...##
 ##..^^.............:~~:............##
 [1]..^^.....H.....A~|~A.....H.....[2]
 ......==...HH.....~~|~~.....HH..==..
 ##.........B......~~:~~......B....##
 ##........==.......~~........==...##
```

- **What it teaches:** choke points and fords.
- **The river:** runs top to bottom through the center. Only the stone bridge (center) is fast. The two fords (top and bottom) slow movement to ×0.5 and leave line and cavalry disordered on the far bank (7B.9). Elsewhere it can't be crossed.
- **Objectives:** A, the bridge (one ring covering both ends, so whoever holds both banks holds it); B, a mill hamlet on each bank. Each side's B is close to home, so the fight is about the bridge.
- **Tactics it allows:** artillery on both hills covers the bridge; light infantry wades the fords to flank; a line holding the bridge end in column then deploying.
- **Assets:** stone bridge, 2 mills, river banks in terrain water, hedges. About 4,300 parts.

### 10B.4 The Ridge (season 1)

```
 ......^^^^^^.................^^^^^^....
 [1]...^^^^^^...SSSSSSSSSSSS...^^^^^^..[2]
 ......^^^^^^.......A^^.......^^^^^^....
 ......^^^^^^...SSSSSSSSSSSS...^^^^^^....
 ##.........B.................B......##
```

- **What it teaches:** height and defilade.
- **Ground:** each side has a long ridge in front of its zone, so each has a reverse slope to wait behind. A sunken road crosses the valley (partial defilade from both sides). A windmill sits on a small central knoll.
- **Objectives:** A, the windmill knoll; B, a farm at the foot of each ridge (close to home).
- **Tactics it allows:** waiting behind the crest out of musket reach (7B.23), stepping up to fire by command, howitzers firing over crests, cavalry charging downhill (+20%, 7B.5).
- **Assets:** windmill, 2 farms, a few walls along the sunken road. About 3,200 parts; the ridges are terrain.

### 10B.5 Village Crossroads (season 1)

```
 ##.......==.......WWW.......==....##
 ##..^^........H.HH..HH.H........^^.##
 [1]..^^...==....H.A.CC.A.H....==..^^[2]
 ##..^^........H.HH..HH.H........^^.##
 ##.......==.......WWW.......==....##
```

- **What it teaches:** street fighting and garrisons.
- **Ground:** a large village in the center, with a church (`C`), 6 garrison blocks and walled gardens. Open fields around the village for cavalry.
- **Objectives:** A, each half of the village (2 zones each); C, the church (both sides fight for it).
- **Tactics it allows:** garrisons (7B.4), artillery shooting into houses (×1.5), cavalry catching infantry in the open as they move between villages.
- **Assets:** church, 6 to 8 houses, garden walls, a well, fences. About 4,800 parts, the heaviest map, so it is the first to test on the low-end Android.

### 10B.6 Forest Edge (season 2)

```
 ######################..............
 [1]#####...........#####.......B..[2]
 ##.....A.......WWWWW.......A.....##
 [1]..B.......#####...........#####.[2]
 ..............######################
```

- **What it teaches:** light infantry play and screens.
- **Ground:** a woods band runs diagonally across, so each side has woods on one flank and open ground on the other. A manor with a walled park (`W`) sits in the center.
- **Objectives:** A, the manor gates (one each side of the park); B, a forest clearing on each side.
- **Tactics it allows:** skirmish screens in the woods (7B.14), cavalry on the open flank, lines struggling in woods (disorder, 40-stud sight).
- **Assets:** manor house, park walls, dense trees. About 4,500 parts.

### 10B.7 Tutorial Field (M4)

A small 600 × 400 stud field with one hedge, one hill and one farm. It runs on the player's own client (10.6), so its budget is set by phones alone.

### 10B.8 Map assets (shared kit)

| Asset | Used on | Free candidates (Creator Store, Dec 21, not yet opened) |
|---|---|---|
| Trees and woods | all | Napoleonic War Starter Pack 8982580591 (Jeremy found it is mostly trees) |
| Wooden fences and hedges | all | Mesh Wooden Fence 8092188374 (93%, about 100 votes); Wooden Fence 16528184461 (95%) |
| Stone walls | Crossroads, Ridge, Forest Edge | Stone Wall 10503808796 (96%); Stone Rock Wall 8891531269 (81%) |
| Farmhouse and barns | Farmland, Ridge | FREE [OLD] FarmHouse 4888337594; FarmHouse 5601398363 |
| Windmill | Ridge | Windmill village one piece 6761904326 (94%, about 100 votes) |
| Church | Crossroads | Church 4477728407 (94%, about 100 votes) |
| Stone bridge | River Crossing | Stone Bridge 222836185; Stone Bridge 10703323853 |
| Mills, manor, houses | River, Crossroads, Forest Edge | gap: built in Studio from a small set of wall, roof and window parts (a modular house kit), which keeps parts low |
| Ground, river, crops | all | Smooth Terrain plus terrain materials. Crops are a few large textured parts |

**Every building used as a garrison** needs its garrison zone part, window and door attachments where soldiers stand, and a footprint that matches whole grid cells. The map checker fails a garrison building without them.

**Build order:** Farmland in M2 (needed for the full battle test), River Crossing in M7, then one new map per season. A season with no new map gets a new weather or time variant instead.

---

## Part 11. Economy, progression and money (implementation)

### 11.1 Battle rewards (ProgressionService, once per battle id)

| Item | XP | Gold |
|---|---|---|
| Base for finishing (scaled by time present) | 100 | 100 |
| Per 2 kills | 1 | 1 |
| Per objective held at the end | 25 | 50 |
| Win | +50% | +50% |
| First win of the day | ×2 | ×2 |
| AFK time | removed pro rata | removed pro rata |

A typical battle gives about 200 gold and 200 XP. Each gold grant goes through `EconomyService.grant` with a reason code (`battle_reward`, `first_win`, `order_daily`, and so on), and the reasons are logged to TelemetryService (Merge's EconomyReasons pattern).

### 11.2 Officer rank

- XP needed to reach the next rank: `600 × rank^1.4`. That puts rank 2 at 600 XP, rank 5 at about 9,200 cumulative (about 46 battles) and rank 8, General, at about 31,400 (about 157 battles, a few months of regular play). Numbered General levels follow.
- Rank rewards are cosmetic only: an officer coat at rank 3, a horse color at rank 5, a flag fringe at rank 8.

### 11.3 Regiment skills

The full spec (skills per role, what feeds them, caps) is in 11B. Level L needs `40 × L^1.5` XP, so level 10 comes after about 57 battles of that role.

### 11.4 Unlocks and trials

- **Unlocks:**
  - Light 8,000 gold, cavalry 20,000, artillery 40,000 *(estimate; set from the economy sheet, task 6.1)*.
  - Or Robux: 349, 599 and 799 (prices read live).
  - A second regiment of a type: 299 Robux.
- **Trials:** 3 per locked role. They are used up when a battle starts with that role.
- **Role of the week:** free for everyone that week, set in Config. Not random.

### 11.5 Daily orders, weekly orders, calendar

- **Base:** a port of Merge's `RetentionConfig` and `QuestService`, the 22 tested Lune specs at `/mnt/project-files/retention/`. The structure is kept, with new content.
- **Daily:** 3 orders (one easy, one medium, one tied to a role). 100 gold each, plus 150 for completing all three.
- **Weekly:** 5 orders for a uniform or flag piece.
- **Login calendar:** 7 days. It pauses on missed days and never resets. Day 7 gives a hat.
- **Day boundary:** UTC.

### 11.6 Robux products (PurchaseService)

- **ProcessReceipt** (one handler, SE-3):
  1. Find the profile. If it isn't loaded, return NotProcessedYet; Roblox retries when the player rejoins.
  2. Check `purchases.recent[PurchaseId]`. If it is there, return PurchaseGranted.
  3. Grant inside the profile and record the PurchaseId.
  4. Ask for a save. Return PurchaseGranted only once the profile is active and session-locked.
  5. Log PlayerId, ProductId, PurchaseId, Robux and PlaceId.
- **Game passes:**
  - Checked with `UserOwnsGamePassAsync` in a pcall on join and after `PromptGamePassPurchaseFinished`.
  - The grant always happens on the server.
  - If the check fails, the game retries rather than assuming either answer.
- **Prompts:** at most one per 60 s. No prompt again after a decline in that session. Never prompted at join or mid-battle; only in the shop, at a lock, or on Results.
- **Prices:** never hard-coded. `MarketplaceService:GetProductInfo` is cached per server (Managed Pricing).

**Launch products:**

| Product | Kind | Robux (starting) |
|---|---|---|
| Welcome pack (shown once after the 3rd battle) | Developer product, granted once | 49 |
| Starter pack | Developer product, granted once | 149 |
| Unlock light infantry, cavalry, artillery | Developer products | 349, 599, 799 |
| Second regiment slot (per role) | Developer product | 299 |
| Gold packs | Developer products | 49, 99, 249, 499, 999 |
| Battle gold boost (+100% gold for one battle) | Developer product (also the rewarded-ad reward) | 25 |
| Uniform and flag sets | Developer products | 99 to 399 |
| Commander subscription | Subscription | about 199 Robux a month *(estimate; verify on the Roblox subscriptions page whether subscriptions are priced in Robux or in local currency before building)* |

The Commander subscription stacks, with no tiers. Each month it gives:

- 300 gold a day.
- One exclusive uniform piece.
- A Commander label badge.
- A second loadout preset.
- +50% regiment skill XP. This is Jeremy's XP pass (11B.7): it reaches the cap sooner and never raises it.

It doesn't add battle power. It replaces the planned "Double XP pass", so Double XP stays out of the starter pack too and no two products overlap (skill monetization-audit.md:73).

**Rewarded ad:** up to 3 a day, offered on the Results screen only, to eligible players (`PolicyService:GetPolicyInfoForPlayerAsync` → `AreAdsAllowed`). Flow: `AdService:GetAdAvailabilityNowAsync`, then `CreateAdRewardFromDevProductId` with the Battle gold boost product, then `ShowRewardedVideoAdAsync`; the reward arrives through ProcessReceipt like a purchase. Names checked against the Roblox docs on Dec 21; recheck when building.

**Subscription:** status via `MarketplaceService:GetUserSubscriptionStatusAsync`, purchase via `PromptSubscriptionPurchase` *(verify names when building)*. The 300 daily gold is claimed once per UTC day (a `commanderDay` key in the profile), not granted automatically.

**Season pass:**

- 8 weeks. Built in season 1 after soft launch.
- Premium track at 399 Robux.
- The full cost is shown upfront. No countdown pressure.

### 11.7 Not built (by rule)

Paid random items of any kind, trading, paid respawns or refills, and anything time-limited that is power.

---

## Part 11B. Experience and how units get stronger

There are three ways a regiment improves, plus short-term effects in battle. Only skills and gear add power, and **together they are capped** so a maxed regiment wins about 55% of even fights (Jeremy's 10% rule).

### 11B.1 The four layers

| Layer | Belongs to | Earned by | Effect | Power? |
|---|---|---|---|---|
| Officer rank (11.2) | the player | all play | coats, horse colors, flag fringe, rank title | No |
| Regiment skills | each regiment | using that skill in battle | small stat bonuses | Yes, capped |
| Gear | each regiment | gold, or some items Robux | stat sidegrades, plus looks | Yes, capped |
| Honors and veterancy title | each regiment | deeds in battle | ribbons on the flag, a title on the label | No |

### 11B.2 Skills by role (each from level 0 to 10)

| Role | Skills (what feeds the XP) | Effect at level 10 *(estimate, set by battlesim)* |
|---|---|---|
| Line | Aim (hits), Reload (volleys), Discipline (time in formation under fire), Morale (morale checks survived), Stamina (distance marched), Bayonet (melee time) | Aim +4% hits; Reload 4% faster; Discipline: formation changes ×0.85 and disorder 20% shorter; Morale: losses ×0.95; Stamina: fatigue gain ×0.85; Bayonet: melee +4% |
| Light | Aim, Reload, Fieldcraft (time in cover or woods), Morale, Stamina, Skirmish (time in Loose order under fire) | Aim +5%; Reload 4% faster; Fieldcraft: woods disorder off, cover ×0.95 more; Skirmish: Loose order taken-hits ×0.95 |
| Cavalry | Charge (charge impacts), Horsemanship (distance ridden), Melee, Morale, Rally (rallies), Stamina | Charge impact +5%; Horsemanship: Wedge change ×0.85 and fatigue ×0.85; Melee +4%; Rally: rally 2 s sooner |
| Artillery | Gunnery (hits), Drill (salvos), Limbering (limber changes), Morale, Crew (crew time under fire), Stamina | Gunnery: aim error ×0.9; Drill: reload 5% faster; Limbering: 10 s becomes 8.5 s; Crew: crew losses ×0.95 |

- XP per level: `40 × L^1.5` (11.3), so level 10 takes about 57 battles of that role.
- Each feed is scaled so an average battle gives about 100 XP to each skill used, and **at most 150** to any one skill, so farming one action doesn't race a skill to 10.
- XP is never lost: not when a regiment is wiped, not when the player switches role.
- AFK time gives no skill XP (11.1).

### 11B.3 Gear

- Each regiment has 3 gear slots: weapon, sidearm and one equipment item (for example a better cartridge box: reload 2% faster; better boots: fatigue ×0.95).
- Weapons are **sidegrades** (8B.2): range against reload against accuracy. A new player's starter musket is not weaker overall, only different.
- Some items are Robux-only (Jeremy: "better not crazy better"). They follow the same cap, so a Robux item is at most a slightly better shape, never past the cap.

### 11B.4 How the numbers combine (`Sim/Stats.luau`)

1. Collect every modifier from skills and gear, for example `{ aim = 0.04 + 0.03, reload = -0.04 + 0.02, melee = 0.04 }`.
2. Every stat has a direction in `Config/Roles.luau`: `better = "higher"` (aim, melee, charge impact) or `better = "lower"` (reload time, fatigue gain, formation-change time). Every skill effect is written as a scalar that grows linearly with level, including the timers (×0.85 at level 10 is −0.15 of a "lower is better" stat). "Woods disorder off" is a scalar too: disorder chance in woods ×(1 − level/10).
3. Split each modifier into its **benefit** part and its **penalty** part. `benefitEdge = Σ weight[stat] × benefit[stat]`. The weights come from battlesim: how much 1% of each stat changes the win rate in even fights. Penalties never reduce the edge, so taking a penalty in a stat you don't use (melee on a regiment that never melees) buys nothing.
4. If `benefitEdge > cap`, scale every benefit by `cap / benefitEdge`. Penalties are never scaled. The cap is 0.10, calibrated so that a regiment at the cap wins 55% of even duels.
5. Freeze the result into `Regiment.stats` at battle start (or at a mid-battle takeover, 10.2). It doesn't change during the battle, and it stays the same after a respawn.

**Worked example (line, all skills 10, late musket, socket bayonet, good cartridge box):** benefits are aim +7%, reload −6% (4% skill + 2% box), melee +4%, plus Discipline and Morale effects; the penalty is the late musket's reload +2%. If the benefit edge comes to 0.12, every benefit is scaled by 0.83: aim +5.8%, reload benefit −5.0%, melee +3.3%. The +2% penalty is not scaled, so the net reload is 3.0% faster. The regiment card shows "Edge 10% (capped)".

**Units:** `weight[stat]` is defined so that `benefitEdge = 2 × (expected win rate − 0.5)` in even duels. So the cap of 0.10 is a 55% win rate.

**Who sees what:** you see your own stats on the Skills tab and the regiment card. Others see only your veterancy title, never your numbers.

**AI regiments** use level-5 skills and starter gear (about half the cap), so a new player's regiment and the AI are close, and a veteran is slightly stronger than both.

### 11B.5 In-battle effects (temporary, not capped, the same for everyone)

These are tactics, not progression, so they are not part of the cap. Each one is already in Part 7 or 7B.

| Effect | Source | Size |
|---|---|---|
| Fire by command at close range | 7B.21 | accuracy ×1.2, extra morale hit |
| Cover, garrison, defilade | 7B.4, 7B.23 | hits taken ×0.35 to ×0.75, or none |
| Height | 7B.5 | ±10% fire, ±20% charge |
| Enfilade, rear and crossfire | 7B.1, 7B.23 | hits ×1.5, morale hits |
| Braced line, square | 7B.10 | impact ×0.7, ×0.15 |
| Fatigue, disorder, Shaken | 7B.8, 7B.9, 7.5 | penalties |
| **Officer nearby (proposal)** | new | morale recovery ×1.5, only in Follow mode while the officer is within 40 studs of the regiment's center (in Command mode he is always at the center rear, so it would always be on). AI regiments have no officer, so they get it whenever they are Steady, to keep it fair |
| **Colors standing (proposal)** | new | while both bearers live, rally happens at morale 50 instead of 45 |

The two proposals are marked so Jeremy can keep or cut them. They are off in Config until he says.

### 11B.6 Honors and veterancy titles (cosmetic)

- **Veterancy title** from the sum of skill levels (0 to 60): Raw (0 to 9), Trained (10 to 24), Seasoned (25 to 39), Veteran (40 to 54), Elite (55 to 60). Shown under the regiment's floating label.
- **Honors** (`hon_` ids) are deeds counted across battles, for example "Square held against cavalry ×10", "Bridge held to the end", "Broke 3 regiments in one battle". Each one adds a ribbon to the flag pole, at most 5 shown, picked by the player.

### 11B.7 XP boost and the cap

Jeremy's XP pass lives inside the Commander subscription (11.6) as **+50% regiment skill XP**. It gets a regiment to the cap faster but never past it, so it is a time-saver, not power over the cap.

### 11B.8 How we prove it works

- **Lune spec for `Stats.luau`:** the benefit edge never exceeds the cap for 10,000 random skill and gear sets; penalties are never scaled and never lower the edge; the same input always gives the same output.
- **Battlesim gate (task 6.2):** 10,000 seeded duels per role of a maxed regiment against a new one, same role, even ground. The maxed regiment wins 53.5% to 56.5% (the standard error at 10,000 is 0.5%, so a correct build passes reliably). If not, Claude changes the weights by hand from the CSV and runs it again; there is no auto-tuner.
- **Fire-by-command gate:** two line regiments start 200 studs apart and advance. A is maxed and auto-fires; B is new, holds fire to 40 studs, then fires by command. B wins at least 60% of 2,000 seeded duels, so skill beats stats.
- **Battlesim models humans as using fire by command** whenever its conditions are met, so balance assumes skilled play.

---

## Part 12. Social, moderation, security, testing, analytics

### 12.1 Social

- **Parties:** a friend who joins you goes to your side automatically. Party up to 8 (a full side).
- **Invites:**
  - An "Invite friends" button calls `SocialService:PromptGameInvite` with LaunchData `{party = inviterUserId}`.
  - The joiner reads it with `GetJoinData`, retrying for 5 s.
- **Referral Rewards:**
  - Banner in the Creator Hub.
  - `GetJoinData().ReferredByPlayerId` names the inviter. The new player gets 500 gold at once. The inviter gets 250 gold, **only after the new player finishes the tutorial and 3 public battles**, at most 5 a week.
  - The inviter is usually on another server or offline, so the reward goes into one DataStore `Referrals`, key `inviter_<id>`, written with `UpdateAsync` (append, at most 20 entries), and is paid and cleared inside the inviter's profile update on their next join (counted in `referral.paidThisWeek`).
- **Experience notifications:** asked for once, after the first win (13+ only, opted in). At most one a day: "Your daily orders are ready" and season starts.
- **Team communication:**
  - Ping wheel (attack here, defend here, help, cavalry coming).
  - 8 quick-chat lines: "Form square!", "Charge now", "Hold the bridge", "Need help left", "Good game", "Thanks", "Follow me", "Wait".
  - TextChatService text chat as normal. Voice follows Roblox defaults.
- **Skirmish vs AI and brigade battles:** a reserved server of the same place (`TeleportService:ReserveServer`, then teleport with the access code). Still one place. MatchService detects it (`game.PrivateServerId ~= ""` and `game.PrivateServerOwnerId == 0`) and switches to closed mode: no public joins, reduced rewards, no leaderboards. ReserveServer fails in Studio, so this path gets a mock in tests.

### 12.2 Moderation

- **Names:**
  - Regiment and brigade names are filtered on the server with `TextService:FilterStringAsync`, then `GetNonChatStringForBroadcastAsync`, when they are set.
  - The filtered text is cached for the server session. Stored names are filtered again when a server first shows them, never trusted from an old cache.
  - The raw text is kept.
- **Flags:** only from curated patterns and emblems. Combinations that form known hate symbols are blocked in Config, and the list is reviewed before launch.
- **Reports:**
  - A Report button in Results writes to a `Reports` DataStore. A small admin command (on the server's `ADMIN_LIST`) lists them.
  - Penalties go up in steps:
    1. A warning.
    2. 24 hours banned from public battles.
    3. A permanent ban.
  - Bans use `Players:BanAsync` with `ExcludeAltAccounts = false`.
- **Vote-to-AI:** available against a player who has cost more than a quarter of the team's tickets. It needs a majority of the side's humans, at least 2.

### 12.3 Security checklist (skill security-hardening.md, security-audit.md, sharp-edges.md)

| Threat | Defense in this build |
|---|---|
| Fake orders, hijacking other regiments | OrderService: ownership plus state checks on every order |
| Flooding | Per-remote sliding windows (6.1), payload size check (buffer length exact), kick after repeated abuse |
| Bad payloads | Exact buffer length, enum ranges, NaN checks, map bounds, passable cell |
| Fake hits or kills | Not possible: there are no hit remotes, and all combat is in Sim on the server |
| Officer speed and teleport hacks | OfficerService checks every 0.5 s against the role's max speed × 1.3; on violation, the officer snaps back. The regiment never follows the officer's reported position, only the server copy, clamped |
| Gold and item dupes | EconomyService is the only writer. Rewards run once per battle id. Purchases are deduplicated by PurchaseId. ProfileStore session locks |
| Shop exploits | ShopService checks the item exists, is for sale, is affordable and not owned, then takes gold and grants the item in one step |
| Data peeking | Balance and AI values in ServerStorage. Clients only receive their own profile view. Attributes aren't used for anything secret |
| Admin commands | A server-side ADMIN_LIST of user ids, checked on every admin action |
| Abuse in names, flags, chat | 12.2 |

**When the audit runs:**

- At the end of milestones 3, 6 and 7, Claude runs the skill's security-audit workflow (remote inventory, validation, client trust, data exposure, rate limits, report, fixes, re-check).
- Before soft launch, a "fuzz" Studio test fires random and oversized payloads at every remote for 5 minutes. It must produce no errors and no state changes.

### 12.4 Testing

- **Lune unit tests** (`tests/*.spec.luau`) run in CI on every push.
  - **Sim:**
    - Formation slot counts and spacing.
    - The volley gives the expected hit counts within tolerance over 10,000 seeded rolls.
    - Melee multipliers.
    - Morale states and rally.
    - Bearers die last.
    - Ticket drain and end conditions.
    - Respawn timers and the anti-feeding steps.
  - **Codec:** round-trip every snapshot, order and event. Reject wrong lengths.
  - **Economy:**
    - Rewards apply once per battle id.
    - Shop buy is all-or-nothing.
    - The gold rate rules hold (no gold pack beats an unlock).
  - **Receipts:** a duplicate PurchaseId, the profile missing, a failure in the middle of a grant.
  - **Migrations:** v1 to v2 to vN on sample profiles.
  - **Orders and calendar:** the ported Merge specs, plus our new orders.
- **Determinism:** the same seed and the same orders give the same battle result, byte for byte. This also catches accidental use of Roblox APIs in Sim.
- **Battle simulator** (`tools/battlesim.luau`):
  - Runs 1,000+ AI-vs-AI battles per configuration.
  - Writes a CSV of tickets over time, kills by role, how battles end and the share of drain.
  - Used to tune Balance and to measure the 10% cap: a maxed and geared regiment against a new one, 10,000 duels per role (11B.8).
- **Studio smoke test** (skill testing-patterns.md:493-531):
  - Through the MCP, start a playtest, wait 10 s, read the output.
  - Fail on any error, "Infinite yield", "HTTP 429" or "not a valid member".
  - Runs after every sync.
- **Multi-client:** Studio's 2- to 4-player local server test for orders, parties, joining mid-battle, leaving mid-battle and AFK.
- **Live tests** (published to a private test universe): purchases with real Robux (cheapest products), DataStore saves, ads (once eligible), and teleport to a reserved server for skirmish.
- **Device tests:**
  - At each gate: the low-end Android, an iPhone and a PC.
  - A 15-minute battle with the thermal check (95th-percentile frame time in minutes 13 to 15 no worse than ×1.25 minutes 1 to 3), and the memory trend over 5 battles.
- **Map baker** (`tools/mapbake.luau`, a Studio command-bar script): raycasts the map every 10 studs and writes `MapName.grid.luau` into the repo: height, terrain class (open, wood, road, ford, river, building, sunken), cover type and outward direction, crest and sunken flags, garrison zones, passable, the map's origin (10.5) and its `partCount`, for each cell or map. The grid file is what the server, the client (tutorial, path previews, cover snap, enfilade wedges), battlesim and mapcheck read. Format: one buffer string per layer (160 × 120 cells), not a nested table of 19,200 cells. The grid holds no secrets. (Lune's `roblox` library can read place files, but a baked grid is faster and diffable.) Maps use Smooth Terrain for ground and water (it doesn't count toward the 5,000-part budget) plus parts and meshes for houses, walls, fences and trees. The minimap image is a top-down screenshot Jeremy uploads (a J task per map).
- **Map checker** (`tools/mapcheck.luau`): fails a map with a baked `partCount` over 5,000, an objective unreachable on the grid, a deployment zone the wrong size, an artillery hill with no line of sight to the center, objectives not within 5% walking distance for both sides, no defilade spot (7B.23), or a garrison building without its zone and attachments (10B.8).

### 12.5 Analytics (TelemetryService, AnalyticsService)

- **Onboarding funnel:**
  1. Joined.
  2. Tutorial started.
  3. First order.
  4. First volley.
  5. Square formed.
  6. Charge tried.
  7. Tutorial won.
  8. Regiment named.
  9. First public battle started.
  10. First public battle finished.
  11. Second battle started.
- **Funnels:**
  - Battle: Camp → Deploy → first contact → end.
  - Shop: opened → item viewed → buy pressed → bought.
  - Unlock: locked role tapped → trial used → unlocked (gold or Robux).
  - Orders: board opened → claimed.
- **Custom events:**
  - battle_end: map, length, result, tickets left, drain share, humans per side.
  - perf_sample every 60 s: fps, memory, soldier count, quality tier, device type.
  - afk_handover, vote_ai, report.
  - Economy events (sources and sinks with reason codes).
- **Error log:** the Merge ErrorLog pattern (DataStore slots with player and battle context), with client errors rate-limited.

---

## Part 13. Milestones, tasks and gates

Each milestone ends with something Jeremy can play, and its gate must pass before the next milestone starts. "J" marks Jeremy's own clicks. Weeks are part-time estimates.

### M0. Setup and performance test (week 1)

| # | Task | Done when |
|---|---|---|
| 0.1 | Make the repo, toolchain, CI, Rojo project; J: new place "Regiments", API services on, Rojo plugin | CI is green on an empty project; Rojo syncs into Studio |
| 0.2 | Perf test place: 1,000 soldiers in 16 different looks with 4 skin tones and Shirt plus Pants on all (option A), options A, B and C (8.1), 154 horses (the worst case, 8B.5; from task 0.6), on-screen fps, memory and moving-BasePart readout, 3 full-size terrain regions 3,000 studs apart plus a camp region (memory recorded with 1, 2 and 3 present), one-tap switching between options and counts | Runs in Studio |
| 0.3 | J: publish the test place privately; run on low Android, iPhone, PC; read off the numbers | A table of fps and memory for 3 options × 3 counts × 3 devices |
| 0.4 | `docs/licenses.md`: one row per free asset (link, author, date checked, scripts removed, what it may be used for) | Every asset in the place is listed |
| 0.5 | `Shared/Strings.luau`: every UI string in one module (for Roblox auto-translation and later LocalizationService) | No hard-coded UI text in controllers |
| 0.6 | Asset intake (8B.1): horse candidates first, then one musket, one hat, one coat set; hand the horse to task 0.2 | `assetcheck` passes (run before 0.3) |
| **Gate 0** | Pick the soldier tech and phone budgets from the table | The chosen option keeps the 95th-percentile frame time at 33 ms or less with 1,000 soldiers and 154 horses on the low-end Android over a 3-minute capture; peak client memory (`Stats:GetTotalMemoryUsageMb()`) at or under 1,000 MB *(estimate)*; the maximum number of maps per build is read off the terrain memory numbers; and Jeremy agrees |

### M1. One regiment battle (weeks 2 to 4)

| # | Task | Done when |
|---|---|---|
| 1.1 | Sim core: RegimentSim, Formations, Movement, Combat (volley), Morale, Rng, plus from 7B: arcs and offset lines, auto-face, target selection, line of sight, hedge/wall cover with line-up snap, smoke, fire by command + unit tests | Lune tests pass |
| 1.2 | Grid + A*, from a simple test map | A regiment walks around a wood and over a bridge in column |
| 1.3 | Server BattleService tick, ReplicationService with SnapshotCodec | 2 clients see the same battle |
| 1.4 | Client: SnapshotController, SoldierRenderer (chosen tech), VfxController (smoke, sound), CameraController | 1 v 1 regiments look right at 30 fps on a phone |
| 1.5 | InputController + HUD context bar (Move drag, Fire now, Hold fire, Halt, formations) on touch, mouse and gamepad | Jeremy can command on phone and PC |
| 1.6 | Simple AI for the enemy regiment (EngageTarget, Withdraw) | The AI fights back |
| **Gate 1** | Jeremy plays 5 battles of 1 v 1 line infantry on phone and PC | All 5 finished; Jeremy rates the fun 4 or more out of 5; phone 95th-percentile frame time 33 ms or less |

### M2. Full 8v8 with AI (weeks 5 to 8)

| # | Task | Done when |
|---|---|---|
| 2.1 | All roles: light (loose), cavalry (charge, wedge), artillery (limber, round shot, canister), square | Unit tests for every formation and attack |
| 2.1b | Every Part 7B system: arcs and offset lines, soldiers turning to the target, auto-face, enfilade, target selection, line of sight, cover and line-up snap, garrisons, height, smoke, weather, fatigue, disorder, charges (bracing, bounce, countercharge, pursuit), melee wrap, routing, passage of lines, screens, artillery details, objectives, waypoints | The 7B.22 Lune specs pass; each system visible in a Studio test battle with its icon or word |
| 2.2 | Side planner and the full utility AI | AI-vs-AI battles look like battles |
| 2.3 | Tickets, objectives, respawn, refill, bearers, flags, labels, minimap, pings | A full battle runs start to end |
| 2.4 | battlesim + first Balance pass; set tickets from kill data | 1,000 sim battles: AI gate in 7.8 passes |
| 2.5 | Farmland map (10B.2, free assets, 5,000-part budget) + map checker | mapcheck passes, including symmetry |
| 2.6 | Defilade, raking fire and crossfire (7B.23), mounts with gaits (8B.5) | 7B.23 specs pass; cavalry gaits don't slide at any speed |
| **Gate 2** | 10 test battles by Jeremy (1 human + 15 AI) and a 4-player test | Jeremy rates 4+ out of 5; phone 95th-percentile frame time 33 ms or less in full battles; in battlesim, the scripted single-regiment policies "always charge", "sit in the wood" and "rush" each pass the baseline comparison in 7.8 |

### M3. Server loop and data (weeks 9 to 10)

| # | Task | Done when |
|---|---|---|
| 3.1 | MatchService states, slots, joining mid-battle, leaving, AFK, teardown | 20 battles back to back with steady memory |
| 3.2 | DataService (ProfileStore), schema v1, migrations, Dev_ prefix | Rejoin keeps data; a shutdown test saves |
| 3.3 | ProgressionService rewards (once per battle id), EconomyService with reasons | Unit tests + a live check |
| 3.4 | Camp: model (free assets), camp HUD, role picker with trials | Camp works between battles |
| **Gate 3** | Security audit #1 (skill workflow) + 4-player test | No Critical or High findings left |

### M4. Tutorial and first session (week 11)

| # | Task | Done when |
|---|---|---|
| 4.1 | TutorialService and TutorialController, TutorialField map | A new account goes from spawn to tutorial win in under 6 minutes |
| 4.2 | Naming and colors after the win (filtering), first-battles order chain, tips after losses | All funnel steps fire |
| **Gate 4** | 3 people who have never seen the game try it, watched or screen-recorded, at least one on a phone | 3 of 3 finish the tutorial without help; each gives a first order within 10 s of the first tutorial prompt |

### M5. Customization (weeks 12 to 13)

| # | Task | Done when |
|---|---|---|
| 5.1 | Catalog, uniforms (by the chosen tech), hats from free packs (scripts removed, license logged), flags (patterns, emblems, colors), officer looks | Every item shows correctly on near and far soldiers |
| 5.2 | Barracks screen (turntable, block of 12, tabs), Loadout remote | Changes save and show in the next battle |
| 5.3 | Faction sash or cockade, colorblind set | Sides are easy to tell apart in a screenshot test with any colors |
| 5.4 | Flag designer (9C): FlagCompose, masks, FlagRules, blocklist, designer screen, waving, fallback. J: turn on Enable Mesh / Image APIs | All 8 tests in 9C.7 pass |
| 5.5 | Customizer tests (9B.7) and the launch asset set (8B.2 to 8B.4) | All 6 tests in 9B.7 pass; Jeremy signs off the look sheet |
| **Gate 5** | Customization review | Jeremy signs off the look sheet and the flag golden images; the moderation sheets are reviewed; 16-look battle on the low-end Android still passes Gate 0 numbers |

### M6. Progression and economy (weeks 14 to 15)

| # | Task | Done when |
|---|---|---|
| 6.1 | Six-month gold economy sheet (income vs sinks) | Unlock times match the pace check in Part 13 (per role, from the previous unlock, orders included, ads and Commander excluded) within 20% |
| 6.2 | Skills by role, gear with capped stats, Stats.luau, officer rank, honors and veterancy titles (11B) | The 11B.8 tests pass: maxed vs new wins 53.5% to 56.5% |
| 6.3 | Orders board (port of Merge QuestService) and calendar; first win | Ported specs pass + new ones |
| 6.4 | Weekly leaderboards | Boards update every 2 minutes, one write per player |
| **Gate 6** | Security audit #2 | Clean |

### M7. Shop, products and launch prep (weeks 16 to 17)

| # | Task | Done when |
|---|---|---|
| 7.1 | ShopService and Quartermaster UI; PurchaseService (receipts, passes, subscription, ad reward); live prices | Unit tests; J creates products and pastes ids; live purchase test |
| 7.2 | Monetization audit (skill workflow monetization-audit.md) | No red flags |
| 7.3 | Social: invites, referral, notifications, quick chat, reports, BanAsync, vote-to-AI | Tested with 2 accounts |
| 7.4 | Second map (River Crossing, 10B.3), weather and objective variants | mapcheck passes |
| 7.5 | Telemetry funnels and events; error log | Events show in the Creator Hub (published test) |
| 7.6 | Skill publish checklist (every item, publish-checklist.md), maturity questionnaire (aim: Mild), store page (icon, 3+ thumbnails, description with keywords) | Checklist all ticked |
| **Gate 7** | Security audit #3 + fuzz test + the full device test | No Critical or High findings; 95th-percentile frame time 33 ms or less on the low-end Android over a full 15-minute battle, peak memory at or under 1,000 MB, no crash in 5 back-to-back battles, and minutes 13 to 15 no worse than ×1.25 minutes 1 to 3 (the thermal check); F9 console has no errors over a full session |

### M8. Soft launch (week 18 onward)

- Publish. Turn on Roblox ads at $7 a day for 10 days.
- Watch the numbers daily for 10 days: D1, D7, tutorial finish, battles per session, first-play bounce, fps by device, error log.
- **Sample size:** D7 for the last ad day is known only on day 17, and reading D7 at 3% ± 1% needs about 1,500 or more new players. If $7 a day brings fewer, treat D7 as a signal, not a pass line, and judge on D1 and tutorial finish.
- **Pass lines:** D1 12% or more, D7 3% or more, tutorial finish 80% or more, average 2 or more battles per session. **Stretch:** D1 15%, D7 4%.
- If the game passes: season 1 (pass, new uniforms), then brigades, and the second regiment of each type.
- If not: fix the biggest funnel drop first, in the skill's priority order (bugs, retention, first session, content, money).

**Total to soft launch:** about 18 weeks of part-time work, plus 2 to 3 weeks of slack for M2 *(estimate)*, so 20 to 21 weeks. The biggest risk to the schedule is Gate 2 (AI quality).

**Pace check:** targets are **per role, counted from the previous unlock, at 3 battles a day including daily orders and the first-win bonus, and excluding ads and Commander gold**. That income is about 1,400 gold a day, so light (8,000) takes about 6 days, cavalry (20,000) about 2 weeks and artillery (40,000) about 4 weeks: 68,000 gold, about 7 weeks in all. That is Jeremy's "quite a while" on purpose; the trials and the role of the week soften it. Ads (up to +600 a day) and Commander (+300 a day) shorten it, which is fine because they are paid or watched.

---

## Part 14. Risks

| Risk | Chance | Impact | What we do |
|---|---|---|---|
| 1,000 soldiers too slow on phones | Medium | High | Step-0 test first; fallbacks in 8.1; smaller regiments as a last resort |
| AI not fun enough for battles with few humans | Medium | High | Its own gate; battlesim; 10 human test battles; skirmish mode if needed |
| Touch controls feel bad (Be a General's weakness) | Medium | High | Gate 1 is about controls on a phone; the drag-from-regiment rule |
| Niche too small (musket era) | Medium | Medium | Market "command an army" first; cosmetics like Blood and Iron; 100 daily players as the first goal |
| Ticket and drain balance wrong | High at first | Medium | One config value; logged ticket curves; tune after the first 20 battles |
| Free assets have bad scripts or unclear licenses | Medium | Medium | Check every asset's scripts; only use the asset types we need; keep a license log in docs/ |
| Back-to-back battles leak memory | Medium | Medium | Trove per battle; the 20-battle memory test |
| Solo developer workload for seasons | High | Medium | 8-week seasons; map checker; content built ahead |
| Rating higher than Mild cuts young players | Low | Medium | No blood, stylized falls; answer the questionnaire honestly |
| Roblox platform changes (pricing, ads, discovery) | Medium | Low | Prices live from MarketplaceService; keep a dated facts log |

---

## Part 15. Open questions for Jeremy

1. Soldier tech after the step-0 test: we take the first option that passes. Are you OK not seeing the other options if option A works?
2. Commander subscription instead of a Double XP pass: OK? (Your XP pass now lives inside it as +50% skill XP, 11B.7.)
3. Skirmish vs AI as a free reserved server (a teleport within the same place): OK?
4. Aim for the Mild maturity label (no blood, soldiers fall): OK?
5. Do you want to hand-test each gate yourself, or should Claude run the device tests through a Remote Control session and send you numbers?
6. Keep or cut the two proposed in-battle buffs, "Officer nearby" and "Colors standing" (11B.5)? Both are off until you say.
7. Launch with 2 maps (Farmland, River Crossing) and add Ridge and Crossroads in season 1 (10B)?
8. The game plan's 8 questions: Follow behavior (8.7), fog of war (none, 7.8), one place (12.1) and join mid-battle (10.2) are now decided here; please confirm. Still open: map size, trials, season length, name.

---

## Sources

- Jeremy's Roblox skill: `/mnt/project-files/roblox-game-skill/` (SKILL.md; references: architecture-patterns, luau-mastery, tooling-ecosystem, mcp-orchestration, multiplayer-networking, performance-optimization, animation-vfx, combat-systems, datastore-persistence, inventory-systems, monetization-systems, game-design-roblox, security-hardening, sharp-edges, testing-patterns, gui-systems; workflows: new-game, performance-audit, monetization-audit, security-audit, code-review, debug-loop, publish-checklist; templates/game-scaffold)
- 80% mobile: https://www.pocketgamer.biz/80-of-roblox-users-are-on-mobile-contributing-46-of-robux-revenue
- 400 custom NPCs: https://devforum.roblox.com/t/400-custom-npcs-with-animations/4780557
- Lightweight NPCs: https://devforum.roblox.com/t/lightweight-npcs/4224897
- Humanoid vs AnimationController: https://devforum.roblox.com/t/which-is-better-for-100-unit-games-humanoid-or-custom-meshes-with-animationcontroller/3774505
- EditableMesh: https://create.roblox.com/docs/en-us/reference/engine/classes/EditableMesh.md
- Creator Rewards: https://create.roblox.com/docs/creator-rewards.md
- Subscriptions: https://create.roblox.com/docs/en-us/production/monetization/subscriptions.md
- Rewarded video ads: https://create.roblox.com/docs/production/promotion/rewarded-video-ads
- Paid random items: https://create.roblox.com/docs/production/monetization/paid-random-items.md
- Managed pricing: https://create.roblox.com/docs/production/monetization/managed-pricing.md
- Experience notifications: https://create.roblox.com/docs/production/promotion/experience-notifications.md
- Invites: https://create.roblox.com/docs/production/promotion/invite-prompts
- Referral rewards: https://create.roblox.com/docs/production/promotion/referral-system
- Content maturity: https://create.roblox.com/docs/production/promotion/content-maturity.md
- BanAsync: https://create.roblox.com/docs/reference/engine/classes/Players/BanAsync
- Discovery: https://create.roblox.com/docs/discovery.md and https://about.roblox.com/newsroom/2026/06/optimizing-discovery-great-games-reach-millions-players-roblox
- Chat age checks: https://about.roblox.com/newsroom/2025/11/roblox-requires-age-checks-limits-minor-and-adult-chat
- GameAnalytics 2025 Roblox report: https://www.gameanalytics.com/reports/2025-roblox-report
- Blood and Iron: https://www.rolimons.com/game/9528010
- Command An Army: https://allthings.how/command-an-army-on-roblox-how-star-limits-and-classes-work/
