--!strict
--[[
	Packs (docs/lobby-panels.md "Packs"; Jeremy, Dec 24: "everything was unlocked via packs. Those packs are bought with
	gold"): what is in each pack and how likely, in ten-thousandths, so the odds shown are exactly the odds rolled
	(Lobby/PackRules rolls on the server only). Gold can be bought for Robux, so Roblox counts these as paid random items:
	the shop shows every item's odds before a pack is bought, says what the guarantee is, and sells the pieces one by one
	instead to players whose PolicyService says paid random items are restricted.
	First guesses, to be tuned: about three battles a weapon pack.
	- weapons: `cards` weapons; each is a weapon by `items` (weights out of 100) in a condition by TIER_ODDS (out of 100).
	- looks: one colour, finish or flag piece, all of a kind equally likely; one already owned pays `repeatGold`.
]]

local Arms = require("./Arms")
local Catalog = require("./Catalog")
local WeaponStats = require("./WeaponStats")

export type Pack = {
	id: string,
	name: string,
	blurb: string,
	price: number, -- gold
	cards: number,
	items: { { id: string, weight: number } }, -- weapons: out of 100. looks: out of 10,000
	weapons: boolean,
	repeatGold: number?,
}

local Packs = {}

Packs.WHOLE = 10000

-- How a weapon comes out of a pack: Cracked, Standard, Fine, Masterwork, out of 100 (Jeremy, Dec 25: "30% cracked, 65%
-- standard, 5% fine, no masterwork in packs"). A Masterwork is only ever made, from two Fine ones.
Packs.TIER_ODDS = table.freeze({ 30, 65, 5, 0 }) :: { number }
-- The guarantee: this many packs of a kind in a row with nothing Fine can't happen: in the last of them the last
-- card is Fine.
Packs.GUARANTEE = 5
Packs.GUARANTEE_TIER = WeaponStats.FINE

-- Gold for selling a weapon back to the quartermaster, by tier: always less than it costs to find one.
Packs.SELL = table.freeze({ 50, 110, 240, 520 }) :: { number }
-- What each tier costs one by one, for players who can't be offered packs. A Masterwork is not sold either.
Packs.DIRECT = table.freeze({ 400, 900, 2000 }) :: { number }

-- Every item as likely as the next, out of 10,000 (the first few one more, so it is whole).
local function even(ids: { string }): { { id: string, weight: number } }
	local out = {}
	local each, over = Packs.WHOLE // #ids, Packs.WHOLE % #ids
	for i, id in ids do
		table.insert(out, { id = id, weight = each + (if i <= over then 1 else 0) })
	end
	return out
end

local function sold(kinds: { [string]: boolean }): { string }
	local out = {}
	for _, id in Catalog.ORDER do
		local item = Catalog.get(id) :: Catalog.Item
		if kinds[item.kind] and item.shop and not item.free then
			table.insert(out, id)
		end
	end
	return out
end

local function weapons(list: { any }): { { id: string, weight: number } }
	local out = {}
	for i = 1, #list, 2 do
		table.insert(out, { id = list[i], weight = list[i + 1] })
	end
	return out
end

Packs.LIST = {
	{
		id = "pack_foot",
		name = "Foot armoury",
		blurb = "Three weapons for line and light infantry: long arms and bayonets.",
		price = 600,
		cards = 3,
		weapons = true,
		-- The common issue pieces turn up most, the fine sporting ones least.
		items = weapons({
			"wpn_musket_line",
			8,
			"wpn_line_potsdam",
			8,
			"wpn_line_springfield",
			8,
			"wpn_musket_long",
			8,
			"wpn_musket_light",
			7,
			"wpn_short_pioneer",
			6,
			"wpn_short_blunderbuss",
			5,
			"wpn_light_fowler",
			5,
			"wpn_long_jezail",
			4,
			"wpn_rifle",
			4,
			"wpn_rifle_harpers",
			4,
			"wpn_rifle_jaeger",
			3,
			"wpn_rifle_long",
			3,
			"wpn_rifle_long_double",
			2,
			"side_bayonet",
			6,
			"side_sword_bayonet",
			5,
			"side_pioneer_bayonet",
			5,
			"side_plug_bayonet",
			4,
			"side_briquet",
			5,
		}),
	},
	{
		id = "pack_horse",
		name = "Horse armoury",
		blurb = "Three weapons for cavalry: swords, lances, pistols and carbines.",
		price = 600,
		cards = 3,
		weapons = true,
		items = weapons({
			"side_sabre",
			8,
			"side_sabre_french",
			8,
			"side_heavy_sword",
			8,
			"side_cuirassier",
			6,
			"side_sabre_officer",
			5,
			"lance_french",
			5,
			"lance_british",
			4,
			"pist_american",
			7,
			"pist_sea",
			6,
			"pist_spanish",
			6,
			"pist_french",
			5,
			"pist_brass",
			4,
			"pist_duelling",
			4,
			"wpn_short_paget",
			9,
			"wpn_musket_short",
			8,
			"wpn_musket_light",
			7,
		}),
	},
	{
		id = "pack_colours",
		name = "Dyer's crate",
		blurb = "One dye or weapon finish.",
		price = 800,
		cards = 1,
		weapons = false,
		items = even(sold({ dye = true, arms = true })),
		repeatGold = 320,
	},
	{
		id = "pack_flags",
		name = "Standard crate",
		blurb = "One flag emblem or pattern.",
		price = 500,
		cards = 1,
		weapons = false,
		items = even(sold({ emblem = true, pattern = true })),
		repeatGold = 200,
	},
} :: { Pack }

function Packs.get(id: any): Pack?
	for _, p in Packs.LIST do
		if p.id == id then
			return p
		end
	end
	return nil
end

-- The packs a weapon comes from (the dragoon musket: both).
function Packs.from(itemId: string): { Pack }
	local out = {}
	for _, p in Packs.LIST do
		for _, it in p.items do
			if it.id == itemId then
				table.insert(out, p)
			end
		end
	end
	return out
end

export type Odd = { id: string, name: string, tier: number?, odds: number } -- odds out of 10,000

-- Everything one card can be, and how likely: exactly what is rolled. Sums to 10,000.
function Packs.odds(pack: Pack): { Odd }
	local out: { Odd } = {}
	for _, it in pack.items do
		local item = (Arms.get(it.id) or Catalog.get(it.id)) :: any
		if pack.weapons then
			for tier, share in Packs.TIER_ODDS do
				if share > 0 then
					table.insert(out, { id = it.id, name = item.name, tier = tier, odds = it.weight * share })
				end
			end
		else
			table.insert(out, { id = it.id, name = item.name, odds = it.weight })
		end
	end
	return out
end

-- "4.80%": odds out of 10,000 are whole hundredths of a percent, so nothing is rounded.
function Packs.percent(odds: number): string
	return string.format("%d.%02d%%", odds // 100, odds % 100)
end

return Packs
