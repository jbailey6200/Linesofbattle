--!strict
--[[
	Catalog (bible 5.3, docs/lobby-panels.md): every item the camp's designer and shop know, by id.
	Ids are strings with a type prefix and are saved in profiles, so they are never renamed or reused:
	- unit_  a unit type unlock (Light, Cavalry, Artillery; Line is free)
	- dye_   a palette dye, dye_1 .. dye_24 (Config/Palette; 12 free)
	- hat_   a hat (foot: the new uniform set's 12) or the cavalry's helmet and uniform
	- coat_  a coat cut of the new uniform set (foot)
	- kit_   worn kit of the new uniform set (foot): cross-belts, knapsack, sash, double sash
	- pat_   a flag field pattern
	- emb_   a flag emblem
	- wpn_, side_, lance_, pist_, fin_   the weapons and their finishes (Config/Arms)
	Foot wear the new uniform set (Config/UniformKit, Config/UniformAssets; tools/uniforms): a coat
	cut, a hat and worn kit, each item named by its `kit` key there. Its pieces are named by what dyes
	them (`pieces`, every one but "fixed"); PIECE_SLOT says which look dye each follows. The old hat
	ids keep their meaning: hat_shako is the flared shako, hat_bicorne and hat_tricorne the new
	bicorne and tricorne (`asset`: the old Assets/Hats model, worn while UIConfig.NEW_UNIFORMS is
	off). Cavalry keep their two pack uniforms. Pure data (Lune and Roblox).
]]

local Arms = require("./Arms")
local WeaponStats = require("./WeaponStats")
local FlagEmblems = require("./FlagEmblems")
local Lobby = require("./Economy")
local Palette = require("./Palette")

export type UnitType = "Line" | "Light" | "Cavalry" | "Artillery"

export type Item = {
	id: string,
	kind: "unit" | "dye" | "hat" | "coat" | "extra" | "pattern" | "emblem" | "arms",
	name: string,
	price: number, -- gold; 0 for free items
	free: boolean,
	shop: boolean, -- sold in the shop
	units: { UnitType }?, -- hats, coats, extras: who may wear it
	slots: { string }?, -- cavalry hats: the dye slots of that pack uniform (none)
	kit: string?, -- hats, extras: the item in Config/UniformKit; coats: the cut in Config/UniformAssets.coats
	skirts: string?, -- coats: the Config/UniformKit.skirts item worn with this cut (the greatcoat's)
	pieces: { string }?, -- hats, coats, extras: the dyed pieces of the item (Config/UniformKit names)
	excludes: { string }?, -- extras: may not be worn with these
	asset: string?, -- hats: Assets/Hats model (nil: the flat uniform's own shako)
	figure: string?, -- cavalry hats: the Assets/Uniforms figure worn whole
	colours: number?, -- patterns: field colours used (1..3)
	unit: UnitType?, -- units
	dye: number?, -- dyes: palette index
	slot: string?, -- arms: the Config/Arms slot
	stars: number?, -- arms: not sold, opens at this many stars earned
}

local Catalog = {}

Catalog.UNIT_TYPES = table.freeze({ "Line", "Light", "Cavalry", "Artillery" }) :: { UnitType }

-- Each unit type: its name, the item that unlocks it (nil: free), its uniform and hats.
export type UnitDef = {
	name: string,
	item: string?,
	uniform: string,
	hats: { string },
	coats: { string }, -- (none: cavalry)
	extras: { string },
	men: number,
}
local FOOT_HATS = table.freeze({
	"hat_shako",
	"hat_shako_straight",
	"hat_shako_scooped",
	"hat_bicorne",
	"hat_tricorne",
	"hat_round",
	"hat_field_cap",
	"hat_bearskin",
	"hat_grenadier",
	"hat_crested",
	"hat_dragoon",
	"hat_bonnet",
})
local FOOT_COATS = table.freeze({ "coat_lapelled", "coat_closed_single", "coat_closed_double", "coat_greatcoat" })
-- The cuirass (Config/UniformKit extras) is left out: it covers the chest and back where the belts,
-- sashes and knapsack sit, so it clashes with all of them, and it is a horseman's armour.
local FOOT_EXTRAS = table.freeze({ "kit_belts", "kit_knapsack", "kit_sash", "kit_double_sash" })
Catalog.UNITS = table.freeze({
	Line = table.freeze({
		name = "Line infantry",
		item = nil,
		uniform = "flat_line",
		hats = FOOT_HATS,
		coats = FOOT_COATS,
		extras = FOOT_EXTRAS,
		men = 40,
	}),
	Light = table.freeze({
		name = "Light infantry",
		item = "unit_light",
		uniform = "flat_line",
		hats = FOOT_HATS,
		coats = FOOT_COATS,
		extras = FOOT_EXTRAS,
		men = 20,
	}),
	Cavalry = table.freeze({
		name = "Cavalry",
		item = "unit_cavalry",
		uniform = "pack_cavalry",
		hats = table.freeze({ "hat_cav_shako", "hat_cav_bearskin" }),
		coats = table.freeze({}),
		extras = table.freeze({}),
		men = 20,
	}),
	Artillery = table.freeze({
		name = "Artillery",
		item = "unit_artillery",
		uniform = "flat_line",
		hats = FOOT_HATS,
		coats = FOOT_COATS,
		extras = FOOT_EXTRAS,
		men = 20, -- two guns
	}),
}) :: { [string]: UnitDef }

-- The dye slots, in the order the designer shows them, and their names. Every foot look has the
-- first three (the body and the coat picture's facings); the others only when a worn piece has them.
Catalog.SLOTS = table.freeze({
	"coat",
	"facings",
	"trousers",
	"hat",
	"plume",
	"cord",
	"belts",
	"blanket",
	"sash",
	"sash_under",
	"tartan",
	"tartan_2",
})
Catalog.BODY_SLOTS = table.freeze({ "coat", "facings", "trousers" })
Catalog.SLOT_NAMES = table.freeze({
	coat = "Coat",
	facings = "Facings",
	trousers = "Trousers",
	hat = "Hat",
	plume = "Plume",
	cord = "Cords",
	belts = "Belts",
	blanket = "Blanket",
	sash = "Sash",
	sash_under = "Under sash",
	tartan = "Tartan",
	tartan_2 = "Tartan band",
}) :: { [string]: string }
-- Config/UniformKit piece name -> the look's dye slot it wears ("fixed" pieces keep their picture).
Catalog.PIECE_SLOT = table.freeze({
	coat = "coat",
	coat_left = "coat",
	coat_right = "coat",
	facing = "facings",
	felt = "hat",
	plume = "plume",
	cord = "cord",
	strap = "belts",
	blanket = "blanket",
	sash = "sash",
	sash_under = "sash_under",
	tartan = "tartan",
	tartan_2 = "tartan_2",
}) :: { [string]: string }

local items: { [string]: Item } = {}
local order: { string } = {}

local function add(item: Item)
	assert(items[item.id] == nil, `duplicate catalog id {item.id}`)
	items[item.id] = table.freeze(item) :: any
	table.insert(order, item.id)
end

add({
	id = "unit_light",
	kind = "unit",
	name = "Light infantry",
	price = Lobby.PRICES.unit_light,
	free = false,
	shop = true,
	unit = "Light",
})
add({
	id = "unit_cavalry",
	kind = "unit",
	name = "Cavalry",
	price = Lobby.PRICES.unit_cavalry,
	free = false,
	shop = true,
	unit = "Cavalry",
})
add({
	id = "unit_artillery",
	kind = "unit",
	name = "Artillery",
	price = Lobby.PRICES.unit_artillery,
	free = false,
	shop = true,
	unit = "Artillery",
})

for n, d in Palette.DYES do
	add({
		id = Palette.itemId(n),
		kind = "dye",
		name = d.name,
		price = if d.free then 0 else Lobby.PRICES.dye,
		free = d.free,
		shop = not d.free,
		dye = n,
	})
end

local FOOT = table.freeze({ "Line", "Light", "Artillery" }) :: { UnitType }
-- Foot hats: id, name, Config/UniformKit item, dyed pieces, free?, old Assets/Hats model.
local HATS: { { any } } = {
	{ "hat_shako", "Flared shako", "shako-flared", { "cord", "facing", "felt", "plume" }, true },
	{ "hat_shako_straight", "Straight shako", "shako-straight", { "cord", "facing", "felt", "plume" } },
	{ "hat_shako_scooped", "Scooped shako", "shako-scooped", { "cord", "felt", "plume" } },
	{ "hat_bicorne", "Bicorne", "bicorne", { "cord", "facing", "felt", "plume" }, false, "hat_bicorne_athwart" },
	{ "hat_tricorne", "Tricorne", "tricorne", { "cord", "facing", "felt", "plume" }, false, "hat_tricorne" },
	{ "hat_round", "Round hat", "round-hat", { "cord", "facing", "felt", "plume" } },
	{ "hat_field_cap", "Field cap", "field-cap", { "cord", "facing", "felt" }, true },
	{ "hat_bearskin", "Bearskin", "bearskin", { "cord", "facing", "plume" } },
	{ "hat_grenadier", "Grenadier cap", "grenadier", { "coat", "cord", "facing", "plume" } },
	{ "hat_crested", "Crested helmet", "fur-crested-helmet", { "facing", "felt", "plume" } },
	{ "hat_dragoon", "Dragoon helmet", "dragoon-helmet", { "felt", "plume" } },
	{
		"hat_bonnet",
		"Highland bonnet",
		"highland-bonnet",
		{ "cord", "facing", "felt", "plume", "tartan", "tartan_2" },
	},
}
for _, h in HATS do
	local free = h[5] == true
	add({
		id = h[1],
		kind = "hat",
		name = h[2],
		price = if free then 0 else Lobby.PRICES.hat,
		free = free,
		shop = not free,
		units = FOOT,
		kit = h[3],
		pieces = table.freeze(h[4]),
		asset = h[6],
	})
end
-- Coat cuts: id, name, Config/UniformAssets coat, free?, skirts item, its dyed pieces.
local COATS: { { any } } = {
	{ "coat_lapelled", "Lapelled coat", "line-infantry", true },
	{ "coat_closed_single", "Closed coat, one row", "closed-single" },
	{ "coat_closed_double", "Closed coat, two rows", "closed-double" },
	{ "coat_greatcoat", "Greatcoat", "greatcoat", false, "greatcoat", { "coat", "coat_left", "coat_right", "facing" } },
}
for _, c in COATS do
	local free = c[4] == true
	add({
		id = c[1],
		kind = "coat",
		name = c[2],
		price = if free then 0 else Lobby.PRICES.coat,
		free = free,
		shop = not free,
		units = FOOT,
		kit = c[3],
		skirts = c[5],
		pieces = table.freeze(c[6] or {}),
	})
end
-- Worn kit: id, name, Config/UniformKit item, dyed pieces, free?, not with.
local EXTRAS: { { any } } = {
	{ "kit_belts", "Cross-belts", "cross-belts", { "strap" }, true },
	{ "kit_knapsack", "Knapsack", "knapsack", { "blanket", "strap" }, true },
	{ "kit_sash", "Sash", "sash", { "sash" }, false, { "kit_double_sash" } },
	{ "kit_double_sash", "Double sash", "double-sash", { "sash", "sash_under" }, false, { "kit_sash" } },
}
for _, e in EXTRAS do
	local free = e[5] == true
	add({
		id = e[1],
		kind = "extra",
		name = e[2],
		price = if free then 0 else Lobby.PRICES.extra,
		free = free,
		shop = not free,
		units = FOOT,
		kit = e[3],
		pieces = table.freeze(e[4]),
		excludes = if e[6] then table.freeze(e[6]) else nil,
	})
end
-- Cavalry wear a pack uniform whole, in its maker's colours: no dye slots.
add({
	id = "hat_cav_shako",
	kind = "hat",
	name = "Shako and red coat",
	price = 0,
	free = true,
	shop = false,
	units = { "Cavalry" },
	slots = {},
	figure = "uniform_red_swiss",
})
add({
	id = "hat_cav_bearskin",
	kind = "hat",
	name = "Bearskin and blue coat",
	price = Lobby.PRICES.hat,
	free = false,
	shop = true,
	units = { "Cavalry" },
	slots = {},
	figure = "uniform_borodino_bearskin",
})

-- Flag field patterns, drawn from parts on the bearers' flag (SoldierFactory) and from frames in
-- the panels (UI/Lobby/FlagView). `colours`: how many field colours it uses.
add({ id = "pat_plain", kind = "pattern", name = "Plain", price = 0, free = true, shop = false, colours = 1 })
add({ id = "pat_hoist", kind = "pattern", name = "Hoist band", price = 0, free = true, shop = false, colours = 2 })
add({ id = "pat_pales", kind = "pattern", name = "Three pales", price = 0, free = true, shop = false, colours = 3 })
add({ id = "pat_bands", kind = "pattern", name = "Three bands", price = 0, free = true, shop = false, colours = 3 })
add({
	id = "pat_cross",
	kind = "pattern",
	name = "Cross",
	price = Lobby.PRICES.emblem,
	free = false,
	shop = true,
	colours = 2,
})
add({
	id = "pat_canton",
	kind = "pattern",
	name = "Canton",
	price = Lobby.PRICES.emblem,
	free = false,
	shop = true,
	colours = 2,
})
add({
	id = "pat_saltire",
	kind = "pattern",
	name = "Saltire",
	price = Lobby.PRICES.emblem,
	free = false,
	shop = true,
	colours = 2,
})

-- Flag emblems. Muskets, sabres, lozenge and roundel can be built from parts; the rest need the sheet.
add({ id = "emb_none", kind = "emblem", name = "None", price = 0, free = true, shop = false })
add({ id = "emb_muskets", kind = "emblem", name = "Crossed muskets", price = 0, free = true, shop = false })
add({ id = "emb_diamond", kind = "emblem", name = "Lozenge", price = 0, free = true, shop = false })
add({
	id = "emb_swords",
	kind = "emblem",
	name = "Crossed sabres",
	price = Lobby.PRICES.emblem,
	free = false,
	shop = true,
})
add({
	id = "emb_roundel",
	kind = "emblem",
	name = "Roundel",
	price = Lobby.PRICES.emblem,
	free = false,
	shop = true,
})

if FlagEmblems.SHEET ~= "" then
	for _, e in
		{
			{ "emb_lances", "Crossed lances" },
			{ "emb_cannon", "Cannon" },
			{ "emb_grenade", "Flaming grenade" },
			{ "emb_lion", "Lion" },
			{ "emb_horse", "Horse" },
			{ "emb_stag", "Stag" },
			{ "emb_eagle", "Crowned eagle" },
			{ "emb_drum", "Drum" },
			{ "emb_horn", "Hunting horn" },
			{ "emb_shako", "Shako" },
			{ "emb_helmet", "Plumed helmet" },
			{ "emb_baton", "Marshal's baton" },
			{ "emb_medal", "Medal" },
			{ "emb_crown", "Crown" },
			{ "emb_star", "Star" },
			{ "emb_sun", "Sun" },
			{ "emb_anchor", "Anchor" },
			{ "emb_tower", "Castle tower" },
			{ "emb_laurel", "Laurel wreath" },
			{ "emb_oak", "Oak branch" },
		}
	do
		add({ id = e[1], kind = "emblem", name = e[2], price = Lobby.PRICES.emblem, free = false, shop = true })
	end
end

-- Weapons (from packs, kept by tier in the armoury: Lobby/Armoury) and finishes (looks only), one a slot.
for _, a in Arms.ITEMS do
	add({
		id = a.id,
		kind = "arms",
		name = a.name,
		price = a.price or 0,
		free = a.slot == "finish" and a.price == nil and a.stars == nil,
		shop = a.price ~= nil,
		units = a.units :: any,
		slot = a.slot,
		stars = a.stars,
	})
end

for _, g in Arms.GUNS do
	add({
		id = g.id,
		kind = "arms",
		name = g.name,
		price = 0,
		free = true,
		shop = false,
		units = g.units :: any,
		slot = g.slot,
	})
end

Catalog.ITEMS = table.freeze(items)
Catalog.ORDER = table.freeze(order) -- every id, in shop order

function Catalog.get(id: any): Item?
	if type(id) ~= "string" then
		return nil
	end
	return items[id]
end

function Catalog.isUnit(u: any): boolean
	return type(u) == "string" and Catalog.UNITS[u] ~= nil
end

-- Every item of one kind, in order.
function Catalog.ofKind(kind: string): { Item }
	local out = {}
	for _, id in order do
		if items[id].kind == kind then
			table.insert(out, items[id])
		end
	end
	return out
end

-- May this unit type wear this item of this kind ("hat", "coat", "extra")?
function Catalog.fits(id: any, kind: string, unit: string): boolean
	local item = if type(id) == "string" then items[id] else nil
	if item == nil or item.kind ~= kind or item.units == nil then
		return false
	end
	return table.find(item.units, unit :: any) ~= nil
end

-- May this unit type wear this hat?
function Catalog.hatFits(hatId: string, unit: string): boolean
	return Catalog.fits(hatId, "hat", unit)
end

-- Two extras that may not be worn together (sash and double sash).
function Catalog.clash(a: string, b: string): boolean
	local ia, ib = items[a], items[b]
	return (ia ~= nil and ia.excludes ~= nil and table.find(ia.excludes, b) ~= nil)
		or (ib ~= nil and ib.excludes ~= nil and table.find(ib.excludes, a) ~= nil)
end

-- Seconds the gun a regiment carries takes to load, before stars, for the HUD's countdown (Config/WeaponStats, a
-- display copy of Balance.weapons). arms: what it carries; nil: what its unit type is issued.
function Catalog.reloadSeconds(role: string?, arms: { [string]: string }?): number
	if role == "Artillery" then
		return 15
	end
	local a = arms or Arms.default(role or "Line")
	local gun = WeaponStats.get(if role == "Cavalry" then a.carbine or a.pistol else a.musket)
	return if gun and gun.seconds then gun.seconds elseif role == "Light" then 33.4 else 20
end

return table.freeze(Catalog)
