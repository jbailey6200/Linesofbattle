--!strict
--[[
	Arms (docs/lobby-panels.md "Arms", docs/weapon-stats.md): the weapons and finishes a regiment can be given. What a
	weapon does in battle is Balance.weapons and Balance.blades (Sim/Arsenal); what a player is shown of it, and the
	four tiers, Config/WeaponStats. Config/Catalog lists every one of these as an item of kind "arms"; the picks are
	saved in the unit's look (Looks/LookRules `arms`, and `tiers` for each weapon's tier), one a slot.
	- Weapons come from packs (Config/Packs) and are kept in the profile's armoury by tier (Lobby/Armoury): one copy
	  arms one unit type. No weapon asks for stars (Jeremy, Dec 24: "if you have a relatively unseasoned regiment, but
	  you give them a good gun, that should be allowed").
	- issue: the unit types that are given a Standard one of these, free and for good.
	- Line and light infantry share one list; carbines are for horse, and its slot may stay empty.
	- Finishes are looks only. price: sold for gold. stars: earned, never sold: opens for a unit type at this many.
	Each id is a mesh or a finish picture of Config/ArmsKit; docs/arms-models.md names the real piece behind it.
]]

export type Item = {
	id: string,
	slot: string,
	units: { string },
	name: string,
	does: string, -- how it looks, in a few words
	issue: { string }?,
	stars: number?,
	price: number?,
}

local GunNames = require("./GunNames")

local Arms = {}

local GOLD = { finish = 3500, gilt = 7000 }

Arms.SLOTS = table.freeze({ "musket", "blade", "finish" })
Arms.HORSE_SLOTS = table.freeze({ "blade", "pistol", "carbine", "finish" })
Arms.GUN_SLOTS = table.freeze({ "gun" }) -- artillery: one gun type a battery
Arms.MAY_BE_EMPTY = table.freeze({ carbine = true }) :: { [string]: boolean }
Arms.SLOT_NAMES = table.freeze({
	musket = "Long arm",
	blade = "Blade",
	pistol = "Pistol",
	carbine = "Carbine",
	finish = "Finish",
	gun = "Gun",
}) :: { [string]: string }

local FOOT, HORSE = { "Line", "Light" }, { "Cavalry" }
local ALL = { "Line", "Light", "Cavalry" }

Arms.ITEMS = {
	{
		id = "wpn_musket_line",
		slot = "musket",
		units = FOOT,
		name = "Line musket",
		does = "Three brass bands, bright barrel.",
		issue = { "Line" },
	},
	{
		id = "wpn_line_potsdam",
		slot = "musket",
		units = FOOT,
		name = "Fusilier musket",
		does = "Broad brass bands and a deep stock.",
	},
	{
		id = "wpn_line_springfield",
		slot = "musket",
		units = FOOT,
		name = "Armoury musket",
		does = "Steel bands on dark walnut.",
	},
	{
		id = "wpn_musket_long",
		slot = "musket",
		units = FOOT,
		name = "Long musket",
		does = "The longest barrel in the line.",
	},
	{
		id = "wpn_musket_light",
		slot = "musket",
		units = FOOT,
		name = "Light musket",
		does = "Steel-bound, off a dragoon's saddle.",
	},
	{
		id = "wpn_short_pioneer",
		slot = "musket",
		units = FOOT,
		name = "Pioneer musket",
		does = "Short and plain, for the axe men.",
	},
	{
		id = "wpn_short_blunderbuss",
		slot = "musket",
		units = FOOT,
		name = "Blunderbuss",
		does = "A mouth like a trumpet.",
	},
	{
		id = "wpn_light_fowler",
		slot = "musket",
		units = FOOT,
		name = "Fowling piece",
		does = "A gentleman's slim hunting gun.",
	},
	{
		id = "wpn_long_jezail",
		slot = "musket",
		units = FOOT,
		name = "Desert long gun",
		does = "Brass bands and inlay end to end.",
	},
	{
		id = "wpn_rifle",
		slot = "musket",
		units = FOOT,
		name = "Rifle",
		does = "Browned barrel, brass patch box.",
		issue = { "Light" },
	},
	{
		id = "wpn_rifle_harpers",
		slot = "musket",
		units = FOOT,
		name = "Frontier rifle",
		does = "Half stock, bare steel rib.",
	},
	{
		id = "wpn_rifle_jaeger",
		slot = "musket",
		units = FOOT,
		name = "Hunter's rifle",
		does = "Short, blond and heavy in the butt.",
	},
	{
		id = "wpn_rifle_long",
		slot = "musket",
		units = FOOT,
		name = "Long rifle",
		does = "Slim maple and a very long barrel.",
	},
	{
		id = "wpn_rifle_long_double",
		slot = "musket",
		units = FOOT,
		name = "Double rifle",
		does = "Two barrels, one over the other.",
	},
	{
		id = "wpn_short_paget",
		slot = "carbine",
		units = HORSE,
		name = "Horse carbine",
		does = "A stubby little gun on a sling.",
	},
	{
		id = "wpn_musket_short",
		slot = "carbine",
		units = HORSE,
		name = "Short musket",
		does = "A trim steel-bound carbine.",
	},
	{
		id = "side_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Bayonet",
		does = "A plain spike round the muzzle.",
		issue = FOOT,
	},
	{
		id = "side_sword_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Sword bayonet",
		does = "A short sword at the muzzle.",
	},
	{
		id = "side_pioneer_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Long bayonet",
		does = "Longer, on a heavy socket.",
	},
	{
		id = "side_plug_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Plug bayonet",
		does = "An old dagger with an ivory grip.",
	},
	{
		id = "side_briquet",
		slot = "blade",
		units = FOOT,
		name = "Foot sabre",
		does = "Short, brass-hilted, drawn from the hip.",
	},
	{
		id = "side_sabre",
		slot = "blade",
		units = HORSE,
		name = "Curved sabre",
		does = "A broad blade, plain steel guard.",
		issue = HORSE,
	},
	{
		id = "side_sabre_french",
		slot = "blade",
		units = HORSE,
		name = "Hussar sabre",
		does = "Three brass bars round the hand.",
	},
	{
		id = "side_cuirassier",
		slot = "blade",
		units = HORSE,
		name = "Cuirassier sword",
		does = "Long, straight, brass-hilted.",
	},
	{
		id = "side_heavy_sword",
		slot = "blade",
		units = HORSE,
		name = "Heavy sword",
		does = "Straight and square, a trooper's tool.",
	},
	{
		id = "side_sabre_officer",
		slot = "blade",
		units = HORSE,
		name = "Officer's sabre",
		does = "Deep curve, ivory grip.",
	},
	{
		id = "lance_french",
		slot = "blade",
		units = HORSE,
		name = "Lance",
		does = "A red and white pennon over the line.",
	},
	{
		id = "lance_british",
		slot = "blade",
		units = HORSE,
		name = "Long lance",
		does = "Longer still, with a wrist loop.",
	},
	{
		id = "pist_american",
		slot = "pistol",
		units = HORSE,
		name = "Service pistol",
		does = "Steel bands, issued by the crate.",
		issue = HORSE,
	},
	{
		id = "pist_spanish",
		slot = "pistol",
		units = HORSE,
		name = "Miquelet pistol",
		does = "A foreign lock and a steel butt.",
	},
	{
		id = "pist_brass",
		slot = "pistol",
		units = HORSE,
		name = "Brass pistol",
		does = "Brass barrel, folding spike.",
	},
	{
		id = "pist_french",
		slot = "pistol",
		units = HORSE,
		name = "Hussar pistol",
		does = "One brass band, one brass butt.",
	},
	{
		id = "pist_sea",
		slot = "pistol",
		units = HORSE,
		name = "Sea pistol",
		does = "Long and plain, made for boarding.",
	},
	{
		id = "pist_duelling",
		slot = "pistol",
		units = HORSE,
		name = "Duelling pistol",
		does = "Eight-sided barrel, saw-back grip.",
	},
	{
		id = "fin_plain",
		slot = "finish",
		units = ALL,
		name = "Plain",
		does = "As issued.",
	},
	{
		id = "fin_black",
		slot = "finish",
		units = ALL,
		name = "Blackened",
		does = "No shine at all.",
		price = GOLD.finish,
	},
	{
		id = "fin_white",
		slot = "finish",
		units = ALL,
		name = "Parade white",
		does = "White stock, bright steel.",
		price = GOLD.finish,
	},
	{
		id = "fin_red",
		slot = "finish",
		units = ALL,
		name = "Crimson",
		does = "Red lacquered stock.",
		price = GOLD.finish,
	},
	{
		id = "fin_gilt",
		slot = "finish",
		units = ALL,
		name = "Royal gilt",
		does = "Gold from butt to muzzle.",
		price = GOLD.gilt,
	},
	{
		id = "fin_veteran",
		slot = "finish",
		units = ALL,
		name = "Veteran brass",
		does = "Only for Veteran regiments.",
		stars = 14,
	},
	{
		id = "fin_elite",
		slot = "finish",
		units = ALL,
		name = "Elite blue",
		does = "Only for Elite regiments.",
		stars = 20,
	},
} :: { Item }

-- The dragoon musket is on both lists (French dragoons and light companies both carried it): the same item in horse's
-- carbine slot.
local SECOND_SLOT: { [string]: { [string]: string } } = { wpn_musket_light = { Cavalry = "carbine" } }

-- Artillery's guns (Config/GunNames, GunStats; Jeremy, Dec 25: "add it to the camp's unit choice"): every one is the
-- battery's to pick, free; none is in a pack, and they have no tiers.
Arms.GUNS = {} :: { Item }
for _, g in
	{
		{ "british", "Light 6-pounder", "Quick to load, and the fastest on the road." },
		{ "french", "Year XI 6-pounder", "Reaches further than the light six." },
		{ "austrian", "Cavalry 6-pounder", "Short reach, wide canister." },
		{ "nine", "9-pounder", "A six's pace of fire with a heavier ball." },
		{ "twelve", "12-pounder", "The longest reach. Slow to load and to move." },
		{ "austrian12", "Austrian 12-pounder", "A heavy ball from a shorter gun." },
		{ "unicorn", "Half-pood unicorn", "The heaviest shot of the field guns." },
		{ "russian12", "Light 12-pounder", "A twelve's ball on a lighter gun." },
		{ "mortar", "12-inch mortar", "The biggest burst. Never moves." },
		{ "teninch", "10-inch mortar", "Reaches almost anywhere. Never moves." },
		{ "royal", "Royal mortar", "Small bombs, thrown often. Its crew can carry it." },
	}
do
	table.insert(Arms.GUNS, {
		id = GunNames.PREFIX .. g[1],
		slot = "gun",
		units = { "Artillery" },
		name = g[2],
		does = g[3],
		issue = { "Artillery" },
	})
end

local byId: { [string]: Item } = {}
for _, list in { Arms.ITEMS, Arms.GUNS } do
	for _, item in list do
		byId[item.id] = item
	end
end

-- The slots a unit type has.
function Arms.slots(unit: string): { string }
	return if unit == "Cavalry" then Arms.HORSE_SLOTS elseif unit == "Artillery" then Arms.GUN_SLOTS else Arms.SLOTS
end

-- A weapon kept by the copy and tier in the armoury (not a finish, nor a battery's gun).
function Arms.isWeapon(id: any): boolean
	local item = Arms.get(id)
	return item ~= nil and item.slot ~= "finish" and item.slot ~= "gun"
end

-- May this unit type carry this item in this slot?
function Arms.fits(id: any, slot: string, unit: string): boolean
	local item = Arms.get(id)
	if item == nil then
		return false
	end
	local second = SECOND_SLOT[item.id]
	if second and second[unit] == slot then
		return true
	end
	return item.slot == slot and table.find(item.units, unit) ~= nil
end

function Arms.list(unit: string, slot: string): { Item }
	local out = {}
	for _, item in if slot == "gun" then Arms.GUNS else Arms.ITEMS do
		if Arms.fits(item.id, slot, unit) then
			table.insert(out, item)
		end
	end
	return out
end

function Arms.get(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

-- Is it given to this unit type, free (at Standard)?
function Arms.issued(id: string, unit: string): boolean
	local item = byId[id]
	return item ~= nil and item.issue ~= nil and table.find(item.issue :: { string }, unit) ~= nil
end

-- What a unit type carries until its player picks something else: what it is issued, and the plain finish. A slot
-- that may be empty is.
function Arms.default(unit: string): { [string]: string }
	local out = {}
	for _, slot in Arms.slots(unit) do
		if not Arms.MAY_BE_EMPTY[slot] then
			local list = Arms.list(unit, slot)
			out[slot] = list[1].id
			for _, item in list do
				if Arms.issued(item.id, unit) then
					out[slot] = item.id
					break
				end
			end
		end
	end
	return out
end

-- Is this finish the regiment's to use? stars: how many its unit type has earned.
function Arms.hasFinish(item: Item, stars: number, owned: { [string]: any }): boolean
	if owned[item.id] == true then
		return true
	end
	if item.stars then
		return stars >= item.stars
	end
	return item.price == nil
end

-- A finish earned and never looked at: the "!" (what a regiment starts with, or was bought, is never new).
function Arms.isNew(item: Item, stars: number, seen: { [string]: boolean }): boolean
	return item.stars ~= nil and stars >= item.stars and not seen[item.id]
end

return Arms
