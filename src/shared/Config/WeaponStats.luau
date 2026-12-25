--!strict
--[[
	WeaponStats (docs/weapon-stats.md): what a player is shown of each weapon, on scales of 1 to 100 made from the real
	piece (tools/arms/weapon_stats.py). The battle's own numbers are Balance.weapons on the server; `range` (studs) and
	`seconds` (to load, before stars) are display copies of them (tests/Arsenal.spec checks they agree).
	TIERS: 1 Cracked, 2 Standard, 3 Fine, 4 Masterwork (Jeremy, Dec 24). The multipliers are display copies too. A tier
	never changes a weapon's range or how it loads.
]]

export type Stats = {
	scores: { [string]: number },
	load: string?, -- LOADS
	range: number?,
	seconds: number?,
	bayonet: boolean?, -- takes one
	plug: boolean?, -- goes in the muzzle: no fire while it is fixed
	hand: boolean?, -- a foot sabre: held, not on the muzzle
}
export type Tier = {
	name: string,
	accuracy: number,
	misfire: number,
	power: number,
	blade: number,
}

local WeaponStats = {}

WeaponStats.CRACKED, WeaponStats.STANDARD, WeaponStats.FINE, WeaponStats.MASTERWORK = 1, 2, 3, 4

WeaponStats.TIERS = {
	{ name = "Cracked", accuracy = 0.8, misfire = 2, power = 0.9, blade = 0.8 },
	{ name = "Standard", accuracy = 1, misfire = 1, power = 1, blade = 1 },
	{ name = "Fine", accuracy = 1.1, misfire = 0.7, power = 1.05, blade = 1.1 },
	{ name = "Masterwork", accuracy = 1.25, misfire = 0.4, power = 1.1, blade = 1.25 },
} :: { Tier }

-- The bars, in order.
WeaponStats.GUN_BARS = { "Range", "Accuracy", "Power", "Reliability", "Handling", "Reach" }
WeaponStats.BLADE_BARS = { "Reach", "Kill", "Speed" }

WeaponStats.LOADS = {
	cartridge = "Cartridge",
	loose = "Loose powder",
	rifle = "Military rifle",
	patched = "Patched rifle",
} :: { [string]: string }

WeaponStats.ITEMS = {
	wpn_musket_line = {
		scores = { Range = 33, Accuracy = 60, Power = 100, Reliability = 85, Handling = 56, Reach = 67 },
		load = "cartridge",
		range = 150,
		seconds = 20,
		bayonet = true,
	},
	wpn_line_potsdam = {
		scores = { Range = 33, Accuracy = 60, Power = 67, Reliability = 85, Handling = 59, Reach = 68 },
		load = "cartridge",
		range = 150,
		seconds = 20,
		bayonet = true,
	},
	wpn_line_springfield = {
		scores = { Range = 33, Accuracy = 60, Power = 84, Reliability = 85, Handling = 51, Reach = 67 },
		load = "cartridge",
		range = 150,
		seconds = 20,
		bayonet = true,
	},
	wpn_musket_long = {
		scores = { Range = 33, Accuracy = 60, Power = 80, Reliability = 85, Handling = 50, Reach = 70 },
		load = "cartridge",
		range = 150,
		seconds = 20,
		bayonet = true,
	},
	wpn_musket_light = {
		scores = { Range = 33, Accuracy = 58, Power = 76, Reliability = 85, Handling = 54, Reach = 66 },
		load = "cartridge",
		range = 150,
		seconds = 20,
		bayonet = true,
	},
	wpn_musket_short = {
		scores = { Range = 25, Accuracy = 50, Power = 82, Reliability = 85, Handling = 68, Reach = 52 },
		load = "cartridge",
		range = 112,
		seconds = 20,
		bayonet = true,
	},
	wpn_short_pioneer = {
		scores = { Range = 25, Accuracy = 52, Power = 69, Reliability = 85, Handling = 64, Reach = 63 },
		load = "cartridge",
		range = 112,
		seconds = 20,
		bayonet = true,
	},
	wpn_short_paget = {
		scores = { Range = 17, Accuracy = 40, Power = 43, Reliability = 85, Handling = 100, Reach = 29 },
		load = "cartridge",
		range = 75,
		seconds = 20,
		bayonet = false,
	},
	wpn_short_blunderbuss = {
		scores = { Range = 8, Accuracy = 35, Power = 48, Reliability = 85, Handling = 73, Reach = 34 },
		load = "loose",
		range = 38,
		seconds = 25,
		bayonet = false,
	},
	wpn_light_fowler = {
		scores = { Range = 27, Accuracy = 62, Power = 63, Reliability = 85, Handling = 78, Reach = 49 },
		load = "loose",
		range = 120,
		seconds = 25,
		bayonet = false,
	},
	wpn_long_jezail = {
		scores = { Range = 33, Accuracy = 62, Power = 47, Reliability = 85, Handling = 57, Reach = 72 },
		load = "rifle",
		range = 150,
		seconds = 33.4,
		bayonet = false,
	},
	wpn_rifle = {
		scores = { Range = 67, Accuracy = 95, Power = 55, Reliability = 82, Handling = 57, Reach = 64 },
		load = "rifle",
		range = 300,
		seconds = 33.4,
		bayonet = true,
	},
	wpn_rifle_harpers = {
		scores = { Range = 67, Accuracy = 95, Power = 34, Reliability = 82, Handling = 57, Reach = 46 },
		load = "rifle",
		range = 300,
		seconds = 33.4,
		bayonet = false,
	},
	wpn_rifle_jaeger = {
		scores = { Range = 50, Accuracy = 93, Power = 51, Reliability = 82, Handling = 57, Reach = 34 },
		load = "patched",
		range = 225,
		seconds = 50,
		bayonet = false,
	},
	wpn_rifle_long = {
		scores = { Range = 67, Accuracy = 98, Power = 28, Reliability = 82, Handling = 60, Reach = 59 },
		load = "patched",
		range = 300,
		seconds = 50,
		bayonet = false,
	},
	wpn_rifle_long_double = {
		scores = { Range = 50, Accuracy = 93, Power = 22, Reliability = 82, Handling = 51, Reach = 50 },
		load = "patched",
		range = 225,
		seconds = 50,
		bayonet = false,
	},
	pist_american = {
		scores = { Range = 7, Accuracy = 12, Power = 17, Reliability = 85, Handling = 69 },
		load = "loose",
		range = 30,
		seconds = 25,
		bayonet = false,
	},
	pist_sea = {
		scores = { Range = 7, Accuracy = 12, Power = 19, Reliability = 85, Handling = 73 },
		load = "loose",
		range = 30,
		seconds = 25,
		bayonet = false,
	},
	pist_french = {
		scores = { Range = 3, Accuracy = 10, Power = 12, Reliability = 85, Handling = 79 },
		load = "loose",
		range = 15,
		seconds = 25,
		bayonet = false,
	},
	pist_spanish = {
		scores = { Range = 7, Accuracy = 12, Power = 26, Reliability = 85, Handling = 79 },
		load = "loose",
		range = 30,
		seconds = 25,
		bayonet = false,
	},
	pist_duelling = {
		scores = { Range = 8, Accuracy = 30, Power = 15, Reliability = 92, Handling = 85 },
		load = "loose",
		range = 38,
		seconds = 25,
		bayonet = false,
	},
	pist_brass = {
		scores = { Range = 4, Accuracy = 8, Power = 19, Reliability = 85, Handling = 100 },
		load = "loose",
		range = 18,
		seconds = 25,
		bayonet = false,
	},
	side_bayonet = { scores = { Reach = 67, Kill = 70, Speed = 18 } },
	side_sword_bayonet = { scores = { Reach = 73, Kill = 70, Speed = 16 } },
	side_pioneer_bayonet = { scores = { Reach = 73, Kill = 70, Speed = 16 } },
	side_plug_bayonet = { scores = { Reach = 64, Kill = 70, Speed = 18 }, plug = true },
	side_briquet = { scores = { Reach = 27, Kill = 50, Speed = 96 }, hand = true },
	side_sabre = { scores = { Reach = 36, Kill = 60, Speed = 85 } },
	side_sabre_french = { scores = { Reach = 37, Kill = 63, Speed = 75 } },
	side_heavy_sword = { scores = { Reach = 37, Kill = 60, Speed = 69 } },
	side_cuirassier = { scores = { Reach = 41, Kill = 85, Speed = 60 } },
	side_sabre_officer = { scores = { Reach = 34, Kill = 50, Speed = 100 } },
	lance_french = { scores = { Reach = 91, Kill = 90, Speed = 27 } },
	lance_british = { scores = { Reach = 100, Kill = 90, Speed = 25 } },
} :: { [string]: Stats }

function WeaponStats.get(id: any): Stats?
	return if type(id) == "string" then WeaponStats.ITEMS[id] else nil
end

function WeaponStats.isTier(v: any): boolean
	return type(v) == "number" and WeaponStats.TIERS[v] ~= nil
end

function WeaponStats.tierName(tier: number): string
	local t = WeaponStats.TIERS[tier]
	return if t then t.name else ""
end

-- One score of a weapon at a tier, 1 to 100 (nil: it has no such score).
function WeaponStats.score(id: string, bar: string, tier: number): number?
	local item = WeaponStats.get(id)
	local base = item and item.scores[bar]
	if base == nil then
		return nil
	end
	local t = WeaponStats.TIERS[tier] or WeaponStats.TIERS[2]
	local v: number = base
	if bar == "Accuracy" then
		v = base * t.accuracy
	elseif bar == "Power" then
		v = base * t.power
	elseif bar == "Reliability" then
		v = 100 - (100 - base) * t.misfire
	elseif bar == "Kill" or bar == "Speed" then
		v = base * t.blade
	end
	return math.clamp(math.floor(v + 0.5), 1, 100)
end

-- The bars a weapon has, in order.
function WeaponStats.bars(id: string): { string }
	local item = WeaponStats.get(id)
	local out = {}
	if item then
		for _, bar in if item.load then WeaponStats.GUN_BARS else WeaponStats.BLADE_BARS do
			if item.scores[bar] then
				table.insert(out, bar)
			end
		end
	end
	return out
end

return WeaponStats
