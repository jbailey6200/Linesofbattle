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

-- Testing (Jeremy, Dec 24: "everything in the designer is just reskins and should be free to me for
-- testing"): with this on, a tester has every catalog item for nothing, and can play every built
-- campaign battle. A tester is anyone in Studio
-- or, in a live server, the place's owner only (Util/Tester). Ordinary players see no difference, and
-- nothing is written to the tester's saved items. In Studio the Workspace attribute DevOrdinary = true
-- shows the game as an ordinary player gets it.
Lobby.TESTER_FREE = true

-- A brand new profile starts with this much gold: enough for one hat or one coat. Once, never again.
Lobby.STARTER_GOLD = 4000

-- Free battles with each locked unit type. One is used when the player marches out with it.
Lobby.TRIALS = 3

-- Gold prices (docs/lobby-panels.md "Shop").
Lobby.PRICES = table.freeze({
	unit_light = 4000, -- (Robux target: 349)
	-- (10,000 until Dec 25: about 55 battles, some 15 hours. A battle pays 150 to 200, so this is about a third of
	-- that from nothing, and a dozen battles for who has kept his first 4,000.)
	unit_cavalry = 6000, -- (Robux target: 599)
	unit_artillery = 6000,
	dye = 1500,
	hat = 4000,
	coat = 4000, -- the new uniform set (Config/UniformKit): coat cuts but the lapelled one
	extra = 4000, -- worn kit: sash, double sash (cross-belts and knapsack are free)
	emblem = 1000, -- emblems and the paid field patterns ("flag pieces")
})

-- Battle pay, paid on the server at the end of a battle (ProgressionService.matchEnded), in gold and in experience
-- for the regiment type commanded. Jeremy, Dec 24: "based on kills mostly", with some for wins and points taken.
-- perKill makes a usual battle pay about 130 to 150 for kills whatever the type. In whole bot battles of 15 to 20 minutes
-- (tools/camptest) a line regiment kills about 90 to 100 men, light infantry about 27, horse
-- about 210 to 225, a battery of cannon about 100 and one of mortars about 56.
Lobby.PAY = table.freeze({
	perKill = table.freeze({ Line = 1.5, Light = 5, Cavalry = 0.6, Artillery = 1.5, Mortar = 3 }) :: { [string]: number },
	killCap = 300, -- kills pay at most this much a battle
	finish = 20, -- for finishing, by the share of the battle he commanded
	perPointTaken = 10, -- each objective his regiment took ...
	pointsCap = 100, -- ... up to this much a battle
	win = 30, -- by the share too
	minSeconds = 120, -- a regiment commanded for less than this in a battle pays nothing
	privateRate = 0.5, -- on a private server the gold is halved (and nothing goes to the kills boards)
	firstWin = 100, -- extra gold for the first win of each UTC day, whole whatever the share
	firstWinXp = 50, -- ... and experience
})

-- A regiment nobody orders and whose officer doesn't move goes to a bot, and its player to camp. The
-- idle time doesn't count as commanded.
Lobby.IDLE = table.freeze({
	seconds = 60,
	warnSeconds = 15, -- the Player attribute IdleAt (server time) is set this long before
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
	unit_artillery = 0,
}) :: { [string]: number }

--[[
	Bundles: several catalog items for one price, about a quarter under their sum. Bought through ShopBuy
	with the bundle's id. Lobby/Shop.bundlePrice gives the price for one player (owning part of it lowers
	it) and is what both the shop and the server use. productId as above: 0, so gold only for now.
	once: offered once. (A bundle whose items are all owned is never sold again, whatever this says; the
	flag is for the shop's words and place.)
]]
export type Bundle = {
	id: string,
	name: string,
	blurb: string,
	items: { string },
	price: number,
	productId: number,
	once: boolean?,
}
local function bundle(b: Bundle): Bundle
	table.freeze(b.items)
	return table.freeze(b) :: any
end
Lobby.BUNDLES = table.freeze({
	bundle({ -- (Robux target: 99)
		id = "bundle_starter",
		name = "First command",
		blurb = "A tricorne and royal blue, to make the regiment yours.",
		items = { "hat_tricorne", "dye_14" },
		price = 4000, -- what a new profile starts with
		productId = 0,
		once = true,
	}),
	bundle({ -- (Robux target: 399)
		id = "bundle_grenadier",
		name = "Grenadier set",
		blurb = "Tall cap, two rows of buttons, a sash, and the flaming grenade.",
		items = { "hat_grenadier", "coat_closed_double", "kit_sash", "emb_grenade" },
		price = 9750,
		productId = 0,
	}),
	bundle({ -- (Robux target: 349)
		id = "bundle_ranger",
		name = "Ranger set",
		blurb = "Round hat, plain coat and drab, under the hunting horn.",
		items = { "hat_round", "coat_closed_single", "dye_24", "emb_horn" },
		price = 7900,
		productId = 0,
	}),
	bundle({ -- (Robux target: 349)
		id = "bundle_winter",
		name = "Winter march set",
		blurb = "Greatcoats and scooped shakos in brown, for a long road.",
		items = { "hat_shako_scooped", "coat_greatcoat", "dye_22", "pat_canton" },
		price = 7900,
		productId = 0,
	}),
	bundle({ -- (Robux target: 349)
		id = "bundle_hill",
		name = "Hill regiment set",
		blurb = "Feathered bonnets and crossed sashes, behind the stag.",
		items = { "hat_bonnet", "kit_double_sash", "dye_12", "emb_stag" },
		price = 7900,
		productId = 0,
	}),
	bundle({ -- (Robux target: 249)
		id = "bundle_dyes",
		name = "Dyer's chest",
		blurb = "Six dyes: crimson, orange, sky blue, royal blue, purple and pink.",
		items = { "dye_3", "dye_5", "dye_13", "dye_14", "dye_17", "dye_18" },
		price = 6750,
		productId = 0,
	}),
	bundle({ -- (Robux target: 199)
		id = "bundle_emblems",
		name = "Standard bearer's chest",
		blurb = "Eight emblems, from the lion to the laurel wreath.",
		items = {
			"emb_lion",
			"emb_horse",
			"emb_eagle",
			"emb_crown",
			"emb_star",
			"emb_tower",
			"emb_laurel",
			"emb_oak",
		},
		price = 6000,
		productId = 0,
	}),
}) :: { Bundle }
Lobby.PROMPT_COOLDOWN = 60 -- seconds between Robux prompts (bible 11.6)

-- Saving (docs/lobby-panels.md "Saving").
Lobby.SAVE = table.freeze({
	storeName = "Profiles_v1",
	autoSaveSeconds = 180,
	lockExpireSeconds = 400, -- a lock older than this (two auto-saves and a bit) is a crashed server's: take it
	loadAttempts = 5, -- tries while another server holds the lock (it saves on leave and lets go)
	loadRetrySeconds = 3,
	campRetrySeconds = 10, -- after those: one more try this often while he is in camp...
	battleRetrySeconds = 30, -- ... and this often in a battle, until it loads
	callAttempts = 3, -- retries of one failed DataStore call
	keepReceipts = 100,
	keepBattles = 30,
})

-- Request limits, per player (server). maxRequests in windowSeconds (Util/RateLimiter).
Lobby.LIMITS = table.freeze({
	claim = { maxRequests = 2, windowSeconds = 2 },
	buy = { maxRequests = 3, windowSeconds = 2 },
	armoury = { maxRequests = 4, windowSeconds = 2 },
	look = { maxRequests = 2, windowSeconds = 1 },
	unit = { maxRequests = 3, windowSeconds = 2 },
	board = { maxRequests = 2, windowSeconds = 4 },
	star = { maxRequests = 4, windowSeconds = 2 },
	test = { maxRequests = 4, windowSeconds = 2 },
	setting = { maxRequests = 5, windowSeconds = 2 },
	seen = { maxRequests = 6, windowSeconds = 3 },
})

-- Test builds only: "+10,000 gold" and "next login day" in the Reward panel. The server allows them
-- in Studio, or anywhere while this is true (never ship it on).
Lobby.TEST_TOOLS = false
Lobby.TEST_GOLD = 10000
Lobby.TEST_XP = 1000 -- for the regiment type in hand (the designer's "Test: +1,000" button)

return table.freeze(Lobby)
