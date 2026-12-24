--!strict
--[[
	Arms (docs/lobby-panels.md "Arms", Dec 23): what each unit type can carry, one item a slot. A DRAFT for
	Jeremy: the window's Arms tab reads it, and stays hidden until ON. Nothing in battle uses it yet.
	- stars: opens for a unit type once its regiment has earned this many stars (its rank's number in
	  Config/Experience), free of charge. nil: every regiment has it from the start.
	- price: gold to have it sooner.
	- changes: what it does against the slot's first item, in the panel's words; good or bad.
	- battle: the numbers behind the words (tools/armstest), to go to Balance.weapons and Sim/Stats.
]]

export type Change = { text: string, good: boolean }
export type Item = {
	id: string,
	slot: string,
	units: { string },
	name: string,
	does: string,
	changes: { Change },
	stars: number?,
	price: number?,
	battle: { [string]: number },
}

local Arms = {}

Arms.ON = false

Arms.SLOTS = table.freeze({ "musket", "blade", "extra" })
Arms.SLOT_NAMES = table.freeze({ musket = "Musket", blade = "Blade", extra = "Extra" }) :: { [string]: string }

local function up(text: string): Change
	return { text = text, good = true }
end
local function down(text: string): Change
	return { text = text, good = false }
end

local LINE, LIGHT, FOOT, HORSE = { "Line" }, { "Light" }, { "Line", "Light" }, { "Cavalry" }
local ALL = { "Line", "Light", "Cavalry" }

Arms.ITEMS = {
	{
		id = "wpn_musket_line",
		slot = "musket",
		units = LINE,
		name = "Line musket",
		does = "Good at everything.",
		changes = {},
		battle = { range = 150, reload = 20, spread = 1 },
	},
	{
		id = "wpn_musket_short",
		slot = "musket",
		units = LINE,
		name = "Short musket",
		does = "Get close and load faster.",
		changes = { up("Loads 1 second faster"), down("Range 20 studs shorter") },
		stars = 4,
		price = 3000,
		battle = { range = 130, reload = 19, spread = 1 },
	},
	{
		id = "wpn_musket_long",
		slot = "musket",
		units = LINE,
		name = "Long musket",
		does = "Fire first, from farther away.",
		changes = { up("Range 20 studs longer"), down("Loads 1 second slower") },
		stars = 14,
		price = 6000,
		battle = { range = 170, reload = 21, spread = 1 },
	},
	{
		id = "wpn_rifle",
		slot = "musket",
		units = LIGHT,
		name = "Rifle",
		does = "Shoots far and straight.",
		changes = {},
		battle = { range = 220, reload = 40, spread = 0.6 },
	},
	{
		id = "wpn_musket_light",
		slot = "musket",
		units = LIGHT,
		name = "Light musket",
		does = "For fighting close, in the woods.",
		changes = { up("Loads 10 seconds faster"), down("Range 60 studs shorter"), down("Shots spread wider") },
		stars = 4,
		price = 3000,
		battle = { range = 160, reload = 30, spread = 0.8 },
	},
	{
		id = "wpn_rifle_long",
		slot = "musket",
		units = LIGHT,
		name = "Long rifle",
		does = "Outranges everything but guns.",
		changes = { up("Range 30 studs longer"), down("Loads 6 seconds slower") },
		stars = 14,
		price = 6000,
		battle = { range = 250, reload = 46, spread = 0.6 },
	},
	{
		id = "side_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Bayonet",
		does = "Light and steady.",
		changes = {},
		battle = { bayonet = 1 },
	},
	{
		id = "side_sword_bayonet",
		slot = "blade",
		units = FOOT,
		name = "Sword bayonet",
		does = "For regiments that charge.",
		changes = { up("Hits 10% harder up close"), down("Loads 3% slower") },
		stars = 9,
		price = 4000,
		battle = { bayonet = 1.1, reload = 1.03 },
	},
	{
		id = "side_sabre",
		slot = "blade",
		units = HORSE,
		name = "Curved sabre",
		does = "Quick, and easy on the horse.",
		changes = {},
		battle = { bayonet = 1 },
	},
	{
		id = "side_heavy_sword",
		slot = "blade",
		units = HORSE,
		name = "Heavy sword",
		does = "One hard charge.",
		changes = { up("Hits 10% harder"), down("Tires 10% faster") },
		stars = 9,
		price = 4000,
		battle = { bayonet = 1.1, stamina = 1.1 },
	},
	{
		id = "eq_boots",
		slot = "extra",
		units = ALL,
		name = "Good boots",
		does = "March and charge for longer.",
		changes = { up("Tires 10% slower") },
		battle = { stamina = 0.9 },
	},
	{
		id = "eq_cartridge_box",
		slot = "extra",
		units = FOOT,
		name = "Cartridge box",
		does = "Every round ready to hand.",
		changes = { up("Loads 3% faster") },
		stars = 4,
		price = 2000,
		battle = { reload = 0.97 },
	},
	{
		id = "eq_drill_book",
		slot = "extra",
		units = ALL,
		name = "Drill book",
		does = "Change formation sooner.",
		changes = { up("Forms up 10% faster") },
		stars = 9,
		price = 2000,
		battle = { discipline = 0.9 },
	},
} :: { Item }

-- The slots a unit type has (cavalry doesn't fire, so it has no musket).
function Arms.slots(unit: string): { string }
	return if unit == "Cavalry" then { "blade", "extra" } else Arms.SLOTS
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
	for _, item in Arms.ITEMS do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- Is this item the regiment's to use? stars: how many its unit type has earned.
function Arms.has(item: Item, stars: number, owned: { [string]: boolean }): boolean
	return item.stars == nil or stars >= item.stars or owned[item.id] == true
end

-- Newly his and never looked at: the "!" (what every regiment starts with is never new).
function Arms.isNew(item: Item, stars: number, owned: { [string]: boolean }, seen: { [string]: boolean }): boolean
	return item.stars ~= nil and Arms.has(item, stars, owned) and not seen[item.id]
end

return Arms
