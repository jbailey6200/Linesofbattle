--!strict
--[[
	Economy config (docs/lobby-panels.md): every price, gold amount, reward and limit of the camp's panels
	in one place. First guesses, to be tuned. Item prices live on the items (Config/Catalog) but are
	set from the numbers here.
]]

local Lobby = {}

-- "Until saving and the shop exist, all unit types stay open for testing" (Jeremy, Dec 23). Saving
-- and the shop exist now, so light infantry and cavalry are bought (docs/lobby-panels.md); true
-- opens every unit type to everyone again.
Lobby.ALL_UNITS_OPEN = false

-- Gold prices (docs/lobby-panels.md "Shop").
Lobby.PRICES = table.freeze({
	unit_light = 8000,
	unit_cavalry = 20000,
	dye = 1500,
	hat = 4000,
	coat = 4000, -- the new uniform set (Config/UniformKit): coat cuts but the lapelled one
	extra = 4000, -- worn kit: sash, double sash (cross-belts and knapsack are free)
	emblem = 1000, -- emblems and the paid field patterns ("flag pieces")
})

-- Battle pay, paid on the server at the end of a battle (ProgressionService.matchEnded): about 200.
Lobby.PAY = table.freeze({
	finish = 100, -- for finishing, scaled by the share of the battle you commanded a regiment
	perKill = 1, -- per enemy soldier your regiment killed while you commanded it
	killCap = 100, -- kill gold at most this much a battle
	perPointHeld = 20, -- per point your side holds at the end
	win = 60, -- your side won
	minShare = 0.25, -- a late joiner who finishes still gets at least this share of the finish pay
})

-- Login reward (docs/lobby-panels.md "Login reward"): day 1 to 7, then again from day 1. One claim
-- per UTC day; a missed day waits (it does not reset). An item already owned becomes OWNED_GOLD.
export type RewardDay = { gold: number?, item: string? }
Lobby.CALENDAR = table.freeze({
	table.freeze({ gold = 100 }),
	table.freeze({ gold = 150 }),
	table.freeze({ gold = 200 }),
	table.freeze({ item = "emblem" }), -- a flag emblem: the first of REWARD_EMBLEMS not owned
	table.freeze({ gold = 300 }),
	table.freeze({ gold = 400 }),
	table.freeze({ item = "dye" }), -- a coat dye: the first of REWARD_DYES not owned
}) :: { RewardDay }
Lobby.REWARD_EMBLEMS = table.freeze({ "emb_swords", "emb_roundel" })
Lobby.REWARD_DYES = table.freeze({ "dye_17", "dye_14", "dye_3", "dye_12" }) -- purple first (the picture)
Lobby.OWNED_GOLD = 500

-- Leaderboard (docs/lobby-panels.md "Leaderboard").
Lobby.BOARD = table.freeze({
	stored = 50, -- read from each OrderedDataStore
	shown = 10, -- shown in the panel and on the camp board
	refreshSeconds = 120,
})

-- Robux (docs/lobby-panels.md "Shop"): every product id empty (0). An item or pack with no product id
-- shows only its gold price, and the Gold tab is hidden while no pack has one. Do NOT create products
-- on Roblox: Jeremy does that or says yes first. Prices are read live (MarketplaceService).
export type Pack = { key: string, productId: number, gold: number }
Lobby.GOLD_PACKS = table.freeze({
	table.freeze({ key = "gold_small", productId = 0, gold = 2500 }),
	table.freeze({ key = "gold_medium", productId = 0, gold = 6000 }),
	table.freeze({ key = "gold_large", productId = 0, gold = 15000 }),
}) :: { Pack }
-- Catalog item id -> developer product id that unlocks it for Robux (0 = none yet).
Lobby.ITEM_PRODUCTS = table.freeze({
	unit_light = 0,
	unit_cavalry = 0,
}) :: { [string]: number }
Lobby.PROMPT_COOLDOWN = 60 -- seconds between Robux prompts (bible 11.6)

-- Saving (docs/lobby-panels.md "Saving").
Lobby.SAVE = table.freeze({
	storeName = "Profiles_v1",
	autoSaveSeconds = 180,
	lockExpireSeconds = 600, -- a lock older than this is a crashed server's: take it
	loadAttempts = 5, -- tries while another server holds the lock (it saves on leave and lets go)
	loadRetrySeconds = 3,
	callAttempts = 3, -- retries of one failed DataStore call
	keepReceipts = 100,
	keepBattles = 30,
})

-- Request limits, per player (server). maxRequests in windowSeconds (Util/RateLimiter).
Lobby.LIMITS = table.freeze({
	claim = { maxRequests = 2, windowSeconds = 2 },
	buy = { maxRequests = 3, windowSeconds = 2 },
	look = { maxRequests = 2, windowSeconds = 1 },
	unit = { maxRequests = 3, windowSeconds = 2 },
	board = { maxRequests = 2, windowSeconds = 4 },
	star = { maxRequests = 4, windowSeconds = 2 },
	test = { maxRequests = 4, windowSeconds = 2 },
})

-- Test builds only: "+10,000 gold" and "next login day" in the Reward panel. The server allows them
-- in Studio, or anywhere while this is true (never ship it on).
Lobby.TEST_TOOLS = false
Lobby.TEST_GOLD = 10000
Lobby.TEST_XP = 1000 -- for the regiment type in hand (the designer's "Test: +1,000" button)

return table.freeze(Lobby)
