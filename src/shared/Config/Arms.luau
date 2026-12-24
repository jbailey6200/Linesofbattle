--!strict
--[[
	Arms (docs/lobby-panels.md "Arms"): the weapons and finishes a regiment can be given. LOOKS ONLY (Jeremy,
	Dec 24: "everything in the designer is just reskins"): nothing here changes a number in battle, and nothing
	in Sim or Balance may read it. Config/Catalog lists every one of these as an item of kind "arms"; the picks
	are saved in the unit's look (Looks/LookRules `arms`), one item a slot.
	- price: sold for gold. First guesses, like the rest of Config/Economy.
	- stars: earned, never sold: opens for a unit type at this many stars (a rank's number in Config/Experience).
	- Neither: every regiment has it from the start. The first item of a unit type's slot always is one of these.
	Each id is a mesh or a finish picture of Config/ArmsKit; docs/arms-models.md names the real piece behind it.
]]

export type Item = {
	id: string,
	slot: string,
	units: { string },
	name: string,
	does: string, -- how it looks, in a few words
	stars: number?,
	price: number?,
}

local Arms = {}

local GOLD = { weapon = 4000, pistol = 2000, finish = 3500, gilt = 7000 }

Arms.SLOTS = table.freeze({ "musket", "blade", "finish" })
Arms.HORSE_SLOTS = table.freeze({ "blade", "pistol", "finish" }) -- horse has pistols, not muskets
Arms.SLOT_NAMES = table.freeze({
	musket = "Musket",
	blade = "Blade",
	pistol = "Pistol",
	finish = "Finish",
}) :: { [string]: string }

local LINE, LIGHT, FOOT, HORSE = { "Line" }, { "Light" }, { "Line", "Light" }, { "Cavalry" }
local ALL = { "Line", "Light", "Cavalry" }

Arms.ITEMS = {
	{
		id = "wpn_musket_line",
		slot = "musket",
		units = LINE,
		name = "Line musket",
		does = "Three brass bands, bright barrel.",
	},
	{
		id = "wpn_line_potsdam",
		slot = "musket",
		units = LINE,
		name = "Fusilier musket",
		does = "Broad brass bands and a deep stock.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_line_springfield",
		slot = "musket",
		units = LINE,
		name = "Armoury musket",
		does = "Steel bands on dark walnut.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_musket_long",
		slot = "musket",
		units = LINE,
		name = "Long musket",
		does = "The longest barrel in the line.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_short_paget",
		slot = "musket",
		units = LINE,
		name = "Horse carbine",
		does = "A stubby little gun on a sling.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_short_pioneer",
		slot = "musket",
		units = LINE,
		name = "Pioneer musket",
		does = "Short and plain, for the axe men.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_short_blunderbuss",
		slot = "musket",
		units = LINE,
		name = "Blunderbuss",
		does = "A mouth like a trumpet.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_musket_short",
		slot = "musket",
		units = LINE,
		name = "Short musket",
		does = "A trim steel-bound carbine.",
		stars = 4,
	},
	{ id = "wpn_rifle", slot = "musket", units = LIGHT, name = "Rifle", does = "Browned barrel, brass patch box." },
	{
		id = "wpn_light_fowler",
		slot = "musket",
		units = LIGHT,
		name = "Fowling piece",
		does = "A gentleman's slim hunting gun.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_rifle_harpers",
		slot = "musket",
		units = LIGHT,
		name = "Frontier rifle",
		does = "Half stock, bare steel rib.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_rifle_jaeger",
		slot = "musket",
		units = LIGHT,
		name = "Hunter's rifle",
		does = "Short, blond and heavy in the butt.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_rifle_long",
		slot = "musket",
		units = LIGHT,
		name = "Long rifle",
		does = "Slim maple and a very long barrel.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_rifle_long_double",
		slot = "musket",
		units = LIGHT,
		name = "Double rifle",
		does = "Two barrels, one over the other.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_long_jezail",
		slot = "musket",
		units = LIGHT,
		name = "Desert long gun",
		does = "Brass bands and inlay end to end.",
		price = GOLD.weapon,
	},
	{
		id = "wpn_musket_light",
		slot = "musket",
		units = LIGHT,
		name = "Light musket",
		does = "Steel-bound, off a dragoon's saddle.",
		stars = 4,
	},
	{ id = "side_bayonet", slot = "blade", units = FOOT, name = "Bayonet", does = "A plain spike round the muzzle." },
	{
		id = "side_sword_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Sword bayonet",
		does = "A short sword at the muzzle.",
		price = GOLD.weapon,
	},
	{
		id = "side_pioneer_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Long bayonet",
		does = "Longer, on a heavy socket.",
		price = GOLD.weapon,
	},
	{
		id = "side_plug_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Plug bayonet",
		does = "An old dagger with an ivory grip.",
		price = GOLD.weapon,
	},
	{
		id = "side_sabre",
		slot = "blade",
		units = HORSE,
		name = "Curved sabre",
		does = "A broad blade, plain steel guard.",
	},
	{
		id = "side_sabre_french",
		slot = "blade",
		units = HORSE,
		name = "Hussar sabre",
		does = "Three brass bars round the hand.",
		price = GOLD.weapon,
	},
	{
		id = "side_cuirassier",
		slot = "blade",
		units = HORSE,
		name = "Cuirassier sword",
		does = "Long, straight, brass-hilted.",
		price = GOLD.weapon,
	},
	{
		id = "side_heavy_sword",
		slot = "blade",
		units = HORSE,
		name = "Heavy sword",
		does = "Straight and square, a trooper's tool.",
		price = GOLD.weapon,
	},
	{
		id = "side_sabre_officer",
		slot = "blade",
		units = HORSE,
		name = "Officer's sabre",
		does = "Deep curve, ivory grip.",
		price = GOLD.weapon,
	},
	{
		id = "lance_french",
		slot = "blade",
		units = HORSE,
		name = "Lance",
		does = "A red and white pennon over the line.",
		stars = 9,
	},
	{
		id = "lance_british",
		slot = "blade",
		units = HORSE,
		name = "Long lance",
		does = "Longer still, with a wrist loop.",
		stars = 14,
	},
	{
		id = "pist_american",
		slot = "pistol",
		units = HORSE,
		name = "Service pistol",
		does = "Steel bands, issued by the crate.",
	},
	{
		id = "pist_spanish",
		slot = "pistol",
		units = HORSE,
		name = "Miquelet pistol",
		does = "A foreign lock and a steel butt.",
		price = GOLD.pistol,
	},
	{
		id = "pist_brass",
		slot = "pistol",
		units = HORSE,
		name = "Brass pistol",
		does = "Brass barrel, folding spike.",
		price = GOLD.pistol,
	},
	{
		id = "pist_french",
		slot = "pistol",
		units = HORSE,
		name = "Hussar pistol",
		does = "One brass band, one brass butt.",
		stars = 4,
	},
	{
		id = "pist_sea",
		slot = "pistol",
		units = HORSE,
		name = "Sea pistol",
		does = "Long and plain, made for boarding.",
		stars = 9,
	},
	{
		id = "pist_duelling",
		slot = "pistol",
		units = HORSE,
		name = "Duelling pistol",
		does = "Eight-sided barrel, saw-back grip.",
		stars = 14,
	},
	{ id = "fin_plain", slot = "finish", units = ALL, name = "Plain", does = "As issued." },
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

local byId: { [string]: Item } = {}
for _, item in Arms.ITEMS do
	byId[item.id] = item
end

-- The slots a unit type has.
function Arms.slots(unit: string): { string }
	return if unit == "Cavalry" then Arms.HORSE_SLOTS else Arms.SLOTS
end

function Arms.list(unit: string, slot: string): { Item }
	local out = {}
	for _, item in Arms.ITEMS do
		if item.slot == slot and table.find(item.units, unit) then
			table.insert(out, item)
		end
	end
	return out
end

function Arms.get(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

-- What a unit type carries until its player picks something else: the first of each slot.
function Arms.default(unit: string): { [string]: string }
	local out = {}
	for _, slot in Arms.slots(unit) do
		out[slot] = Arms.list(unit, slot)[1].id
	end
	return out
end

-- May this unit type carry this item in this slot?
function Arms.fits(id: any, slot: string, unit: string): boolean
	local item = Arms.get(id)
	return item ~= nil and item.slot == slot and table.find(item.units, unit) ~= nil
end

-- Is this item the regiment's to use? stars: how many its unit type has earned.
function Arms.has(item: Item, stars: number, owned: { [string]: any }): boolean
	if owned[item.id] == true then
		return true
	end
	if item.stars then
		return stars >= item.stars
	end
	return item.price == nil
end

-- Earned and never looked at: the "!" (what a regiment starts with, or was bought, is never new).
function Arms.isNew(item: Item, stars: number, seen: { [string]: boolean }): boolean
	return item.stars ~= nil and stars >= item.stars and not seen[item.id]
end

return Arms
