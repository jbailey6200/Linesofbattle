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

- A server takes the lock on load unless another holds one younger than 10 minutes; it then waits and
  tries again (5 tries, 3 s apart). Every save refreshes the lock (auto-save every 3 minutes), the save
  on leave and at shutdown lets go. A server that finds someone else's lock when saving stops saving.
- Every write is an `UpdateAsync`; each call is retried 3 times.
- No DataStore access (a local file, or Studio with API access off): profiles live in memory for the
  session, and the log says so once.
- A load that fails in a live server: the player plays on a default copy that is never saved
  (Player attribute `ProfileReadOnly`). Data from a newer version is never written over.

## Profile, version 4

```lua
{
	dataVersion = 4,
	gold = 0,                               -- whole number >= 0 (EconomyService is the only writer)
	owned = { [itemId] = true },            -- Config/Catalog ids: unit_, dye_, hat_, coat_, kit_, pat_, emb_
	unit = "Line",                          -- chosen unit type: Line | Light | Cavalry
	looks = { Line = Look, Light = Look, Cavalry = Look },
	regiments = { Line = { xp = 0, stars = { Aim = 1, Reload = 1, ... } }, Light = ..., Cavalry = ... }, -- Lobby/Experience
	calendar = { day = 0, lastClaim = -1 }, -- login reward: last day claimed (0..7), UTC day number
	kills = { total = 0, week = 0, weekId = 0 }, -- enemy soldiers killed while commanding
	purchases = { recent = { [purchaseId] = unixTime }, count = 0 }, -- Robux receipts, last 100
	battles = { [battleKey] = unixTime },   -- battles already paid, last 30
	createdAt = 0, lastSeen = 0,
}
-- Look (Looks/LookRules):
-- { coat = "coat_lapelled",                         -- foot: coat cut (nil for cavalry)
--   hat = "hat_shako",
--   extras = { "kit_belts", "kit_knapsack" },       -- foot: worn kit, Catalog order; {} for cavalry
--   dyes = { coat = 1, facings = 9, trousers = 20, hat = 23, plume = 9, cord = 19, belts = 19, blanket = 21 },
--                                                    -- palette 1..24; only the slots the worn pieces
--                                                    -- have (LookRules.slots; none for cavalry)
--   flag = { pattern = "pat_hoist", colours = { 1, 9, 19 }, emblem = "emb_muskets", emblemColour = 7 } }
```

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
