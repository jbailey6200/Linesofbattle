# Profile schema

One session-locked profile per player, DataStore `Profiles_v1` (Studio: `Dev_Profiles_v1`), key
`Player_<UserId>`. Code: `src/shared/Lobby/Profile.luau` (schema, migrations, repair),
`src/server/Util/SessionStore.luau` (lock, load, save), `src/server/Services/DataService.luau`.

## Stored record

```lua
{
	data = <profile, below>,
	lock = { job = "<server JobId>", at = <unix time> }, -- nil when no server holds it
}
```

- A server takes the lock on load unless another holds one younger than 400 s (about two auto-saves); it then waits
  and tries again (5 tries, 3 s apart, then one every 10 s in camp or 30 s in a battle for as long as he is here). Every save refreshes the lock (auto-save every 3 minutes), the save
  on leave and at shutdown lets go. A server that finds someone else's lock when saving stops saving.
- Every write is an `UpdateAsync`; each call is retried 3 times.
- No DataStore access (a local file, or Studio with API access off): profiles live in memory for the
  session, and the log says so once.
- A load that fails in a live server: until a later try works the player has an empty stand-in that is never
  saved (Player attribute `ProfileReadOnly`; `ProfileView` `readOnly` and `loading`). Data from a newer version is never written over.

## Profile, version 7

```lua
{
	dataVersion = 7,
	gold = 0,                               -- whole number >= 0 (EconomyService is the only writer)
	owned = { [itemId] = true },            -- Config/Catalog ids: unit_, dye_, hat_, coat_, kit_, pat_, emb_, fin_
	armoury = { [weaponId] = { 0, 1, 0, 0 } }, -- copies: Cracked, Standard, Fine, Masterwork (Lobby/Armoury)
	pity = { pack_foot = 3 },               -- packs in a row with nothing Fine or better (Lobby/PackRules)
	unit = "Line",                          -- chosen unit type: Line | Light | Cavalry | Artillery
	looks = { Line = Look, Light = Look, Cavalry = Look, Artillery = Look },
	regiments = { Line = { xp = 0, stars = { Aim = 1, Reload = 1, ... } }, Light = ..., Cavalry = ... }, -- Lobby/Experience
	calendar = { day = 0, lastClaim = -1 }, -- login reward: last day claimed (0..7), UTC day number
	kills = { total = 0, week = 0, weekId = 0 }, -- enemy soldiers killed while commanding
	purchases = { recent = { [purchaseId] = unixTime }, count = 0 }, -- Robux receipts, last 100
	battles = { [battleKey] = unixTime },   -- battles already paid, last 30
	trials = { unit_light = 3, unit_cavalry = 3, unit_artillery = 3 }, -- free battles left with a locked unit type
	firstWin = -1,                          -- UTC day of the last first-win bonus
	settings = { Sound = 0.3 },             -- Config/Settings: only what he changed
	campaigns = { valley_road = { bridge = { won = true, stars = 2 } } }, -- best result of each (Campaign/CampaignRules)
	fresh = { [weaponId] = true },          -- weapons out of a pack he hasn't looked at yet (Lobby/Seen)
	seen = { [id] = true },                 -- earned finishes looked at, and guides shown (Lobby/Seen)
	onboarding = 0,                         -- last step of the first-session funnel logged (0..7)
	createdAt = 0, lastSeen = 0,
}
-- Look (Looks/LookRules):
-- { coat = "coat_lapelled",                         -- foot: coat cut (nil for cavalry)
--   hat = "hat_shako",
--   extras = { "kit_belts", "kit_knapsack" },       -- foot: worn kit, Catalog order; {} for cavalry
--   dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, blanket = 21 },
--                                                    -- palette 1..24; only the slots the worn pieces
--                                                    -- have (LookRules.slots; none for cavalry)
--   flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 },
--   arms = { musket = "wpn_musket_line", blade = "side_bayonet", finish = "fin_plain" }, tiers = { musket = 3 } }
```

- `owned` holds only what was bought or earned. What a tester may use (`Util/Tester`) is added when asked, never
  stored. A saved look may hold pieces he doesn't own now; `Lobby/Wardrobe` gives the one he wears.
- Only a profile that never existed gets the starter gold (`Profile.fresh`).
- UTC day = `floor(unixTime / 86400)`; week id = `floor((day + 3) / 7)` (weeks start Monday 00:00 UTC).
- Loading repairs every field (wrong type: the default; unknown item ids dropped; looks re-checked
  against today's catalog).

## Migrations

- **1 → 2:** version 1 was the plan's draft (bible 5.2): `activeRole` → `unit`, `calendar.lastClaim`
  `"YYYY-MM-DD"` → UTC day number, `stats.kills` → `kills.total`; gold, owned and purchases kept.
- **2 → 3 (Dec 24, the new uniform set):** each foot look gets `coat = "coat_lapelled"` and
  `extras = { "kit_belts", "kit_knapsack" }` (the old flat uniform had its belts painted on); hat and
  dyes are kept. Hat ids keep their meaning in the new set: `hat_shako` → the flared shako,
  `hat_bicorne` → bicorne, `hat_tricorne` → tricorne, so a bought hat stays owned. Slots the look
  didn't have (cords, belts, blanket...) get `LookRules.SLOT_DEFAULTS` on repair. Cavalry looks are
  unchanged.
- **3 → 4 (Dec 24, experience):** every unit type gets `regiments[unit]` with no experience and one star in
  each skill. A save with more stars placed than earned gets them all back to place again.
- **4 → 5 (Dec 24, the audit's changes):** gold, items, looks, experience, kills and receipts are kept as they are.
  New: three trials with each unit type, no first win yet, default settings. Stars on cavalry's Aim or
  Reload come back to be placed again. Someone who has a paid battle on record counts as past the
  first-session funnel. An old player gets no starter gold.
- **5 → 6 (Dec 25, weapons from packs):** a weapon bought, or earned with stars, leaves `owned` and becomes Standard copies
  in `armoury` (bayonets two, the rest one), so each regiment keeps what it carries. Finishes stay in `owned`.
- **6 → 7 (Dec 26):** `campaigns`, `fresh` and `seen`, all empty. Everything else is kept.

## Data requests

To erase or restore one player's data, in the **server** console of a live game (F9, Server tab), or in Studio's
command bar while a server runs. Nothing a player can send reaches this (`Util/ProfileAdmin`).

```lua
local Admin = require(game.ServerScriptService.Server.Util.ProfileAdmin).open()
print(Admin.erase(12345678))               -- his profile and his rows on every kills board
print(Admin.versions(12345678))            -- the backups Roblox keeps, newest first
print(Admin.restore(12345678, "<version>"))
```

- `true` means done. `false, "inUse"`: a server holds his profile. He has to leave (or a crashed server's lock
  has to run out, 400 s) first, or the server would write it back.
- Roblox keeps older versions of a removed key for about 30 days, so an erased profile can be restored until then.
- In Studio this works on the `Dev_` stores only, never the live ones.
- Answer a data request from Roblox within the time its message gives, and note the user id and the date done.
