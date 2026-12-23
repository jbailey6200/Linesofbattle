--!strict
--[[
	Catalog (bible 5.3, docs/lobby-panels.md): every item the camp's designer and shop know, by id.
	Ids are strings with a type prefix and are saved in profiles, so they are never renamed or reused:
	- unit_  a unit type unlock (Light, Cavalry; Line is free)
	- dye_   a palette dye, dye_1 .. dye_24 (Config/Palette; 12 free)
	- hat_   a hat (foot) or the cavalry's helmet and uniform
	- pat_   a flag field pattern
	- emb_   a flag emblem
	Only looks that are already in the game: the flat uniform's dyes (SoldierFactory FLAT_*), the hats
	in Assets/Hats, the two pack uniforms for cavalry, and flag pieces built from parts. The new
	uniform set stays pinned; uniforms are keyed by name (UNITS[..].uniform) so it can drop in.
	Pure data (Lune and Roblox).
]]

local Lobby = require("./Economy")
local Palette = require("./Palette")

export type UnitType = "Line" | "Light" | "Cavalry"

export type Item = {
	id: string,
	kind: "unit" | "dye" | "hat" | "pattern" | "emblem",
	name: string,
	price: number, -- gold; 0 for free items
	free: boolean,
	shop: boolean, -- sold in the shop
	units: { UnitType }?, -- hats: who may wear it
	slots: { string }?, -- hats: the dye slots that uniform really has with this hat
	asset: string?, -- hats: Assets/Hats model (nil: the flat uniform's own shako)
	figure: string?, -- cavalry hats: the Assets/Uniforms figure worn whole
	colours: number?, -- patterns: field colours used (1..3)
	unit: UnitType?, -- units
	dye: number?, -- dyes: palette index
}

local Catalog = {}

Catalog.UNIT_TYPES = table.freeze({ "Line", "Light", "Cavalry" }) :: { UnitType }

-- Each unit type: its name, the item that unlocks it (nil: free), its uniform and hats.
export type UnitDef = { name: string, item: string?, uniform: string, hats: { string }, men: number }
Catalog.UNITS = table.freeze({
	Line = table.freeze({
		name = "Line infantry",
		item = nil,
		uniform = "flat_line",
		hats = table.freeze({ "hat_shako", "hat_bicorne", "hat_tricorne" }),
		men = 40,
	}),
	Light = table.freeze({
		name = "Light infantry",
		item = "unit_light",
		uniform = "flat_line",
		hats = table.freeze({ "hat_shako", "hat_bicorne", "hat_tricorne" }),
		men = 40,
	}),
	Cavalry = table.freeze({
		name = "Cavalry",
		item = "unit_cavalry",
		uniform = "pack_cavalry",
		hats = table.freeze({ "hat_cav_shako", "hat_cav_bearskin" }),
		men = 30,
	}),
}) :: { [string]: UnitDef }

-- The dye slots, in the order the designer shows them, and their names.
Catalog.SLOTS = table.freeze({ "coat", "facings", "trousers", "hat", "plume" })
Catalog.SLOT_NAMES = table.freeze({
	coat = "Coat",
	facings = "Facings",
	trousers = "Trousers",
	hat = "Hat",
	plume = "Plume",
}) :: { [string]: string }

local FOOT_SHAKO_SLOTS = table.freeze({ "coat", "facings", "trousers", "hat", "plume" })
local FOOT_HAT_SLOTS = table.freeze({ "coat", "facings", "trousers", "hat" }) -- no plume on these hats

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

add({
	id = "hat_shako",
	kind = "hat",
	name = "Shako",
	price = 0,
	free = true,
	shop = false,
	units = { "Line", "Light" },
	slots = FOOT_SHAKO_SLOTS,
})
add({
	id = "hat_bicorne",
	kind = "hat",
	name = "Bicorne",
	price = Lobby.PRICES.hat,
	free = false,
	shop = true,
	units = { "Line", "Light" },
	slots = FOOT_HAT_SLOTS,
	asset = "hat_bicorne_athwart",
})
add({
	id = "hat_tricorne",
	kind = "hat",
	name = "Tricorne",
	price = Lobby.PRICES.hat,
	free = false,
	shop = true,
	units = { "Line", "Light" },
	slots = FOOT_HAT_SLOTS,
	asset = "hat_tricorne",
})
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

-- Flag emblems, built from parts (no pictures: emblems that need pictures wait).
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

-- May this unit type wear this hat?
function Catalog.hatFits(hatId: string, unit: string): boolean
	local hat = items[hatId]
	if hat == nil or hat.kind ~= "hat" or hat.units == nil then
		return false
	end
	return table.find(hat.units, unit :: any) ~= nil
end

return table.freeze(Catalog)
