--!strict
--[[
	Arms (docs/lobby-panels.md "Arms", Dec 23): what each unit type can carry, one item a slot. A DRAFT for
	Jeremy: the window's Arms tab reads it, and stays hidden until ON. Nothing in battle uses it yet.
	- stars: earned. Opens free for a unit type at this many stars (a rank's number in Config/Experience).
	- price and robux: sold, for gold or for Robux. robux is the draft price for the pictures; the game shows
	  the product's own live price, and no product exists until Jeremy makes it or says yes.
	  Buying the gold for it (15 a Robux) always costs more than buying the item.
	- None of these: every regiment has it from the start.
	- Nothing sold is only better: a sold musket or blade gives something up, pure bonuses are earned, and a
	  finish is only a look. A sold weapon can be tried in one battle first.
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
	robux: number?,
	battle: { [string]: number },
}

local Arms = {}

Arms.ON = false

Arms.SLOTS = table.freeze({ "musket", "blade", "extra", "finish" })
Arms.HORSE_SLOTS = table.freeze({ "blade", "pistol", "extra", "finish" }) -- horse has pistols, not muskets
Arms.SLOT_NAMES = table.freeze({
	musket = "Musket",
	blade = "Blade",
	pistol = "Pistol",
	extra = "Extra",
	finish = "Finish",
}) :: { [string]: string }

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
		battle = { range = 130, reload = 19, spread = 1 },
	},
	{
		id = "wpn_musket_long",
		slot = "musket",
		units = LINE,
		name = "Long musket",
		does = "Fire first, from farther away.",
		changes = { up("Range 20 studs longer"), down("Loads 1 second slower") },
		price = 9000,
		robux = 399,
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
		battle = { range = 160, reload = 30, spread = 0.8 },
	},
	{
		id = "wpn_rifle_long",
		slot = "musket",
		units = LIGHT,
		name = "Long rifle",
		does = "Outranges everything but guns.",
		changes = { up("Range 30 studs longer"), down("Loads 6 seconds slower") },
		price = 9000,
		robux = 399,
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
		price = 4500,
		robux = 199,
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
		price = 4500,
		robux = 199,
		battle = { bayonet = 1.1, stamina = 1.1 },
	},
	{
		id = "lance_french",
		slot = "blade",
		units = HORSE,
		name = "Lance",
		does = "All in the first blow.",
		changes = { up("Hits 15% harder in a charge"), down("Hits 10% softer after it") },
		stars = 9,
		battle = { charge = 1.15, bayonet = 0.9 },
	},
	{
		id = "lance_british",
		slot = "blade",
		units = HORSE,
		name = "Long lance",
		does = "Longer still, and clumsier.",
		changes = { up("Hits 25% harder in a charge"), down("Hits 20% softer after it") },
		stars = 14,
		battle = { charge = 1.25, bayonet = 0.8 },
	},
	-- Pistols: every rider has one, and they all shoot the same (Balance weapons.pistol; when riders fire:
	-- Sim/Fire). Which one is only a look, and earned.
	{
		id = "pist_american",
		slot = "pistol",
		units = HORSE,
		name = "Service pistol",
		does = "One shot, up close, standing still.",
		changes = {},
		battle = {},
	},
	{
		id = "pist_french",
		slot = "pistol",
		units = HORSE,
		name = "Hussar pistol",
		does = "Shoots like the service pistol.",
		changes = {},
		stars = 4,
		battle = {},
	},
	{
		id = "pist_sea",
		slot = "pistol",
		units = HORSE,
		name = "Sea pistol",
		does = "Shoots like the service pistol.",
		changes = {},
		stars = 9,
		battle = {},
	},
	{
		id = "pist_duelling",
		slot = "pistol",
		units = HORSE,
		name = "Duelling pistol",
		does = "Shoots like the service pistol.",
		changes = {},
		stars = 14,
		battle = {},
	},
	{
		id = "eq_boots",
		slot = "extra",
		units = ALL,
		name = "Good boots",
		does = "March for longer.",
		changes = { up("Tires 10% slower") },
		battle = { stamina = 0.9 },
	},
	{
		id = "eq_cartridge_box",
		slot = "extra",
		units = FOOT,
		name = "Cartridge box",
		does = "Rounds to hand.",
		changes = { up("Loads 3% faster") },
		stars = 4,
		battle = { reload = 0.97 },
	},
	{
		id = "eq_drill_book",
		slot = "extra",
		units = ALL,
		name = "Drill book",
		does = "Form up sooner.",
		changes = { up("Forms up 10% faster") },
		stars = 9,
		battle = { discipline = 0.9 },
	},
	-- Finishes: how the musket and the blade look, on every man. One small palette picture each.
	{ id = "fin_plain", slot = "finish", units = ALL, name = "Plain", does = "As issued.", changes = {}, battle = {} },
	{
		id = "fin_black",
		slot = "finish",
		units = ALL,
		name = "Blackened",
		does = "No shine at all.",
		changes = {},
		price = 3500,
		robux = 149,
		battle = {},
	},
	{
		id = "fin_white",
		slot = "finish",
		units = ALL,
		name = "Parade white",
		does = "White stock, bright steel.",
		changes = {},
		price = 3500,
		robux = 149,
		battle = {},
	},
	{
		id = "fin_red",
		slot = "finish",
		units = ALL,
		name = "Crimson",
		does = "Red lacquered stock.",
		changes = {},
		price = 3500,
		robux = 149,
		battle = {},
	},
	{
		id = "fin_gilt",
		slot = "finish",
		units = ALL,
		name = "Royal gilt",
		does = "Gold from butt to muzzle.",
		changes = {},
		price = 7000,
		robux = 299,
		battle = {},
	},
	{
		id = "fin_veteran",
		slot = "finish",
		units = ALL,
		name = "Veteran brass",
		does = "Only for Veteran regiments.",
		changes = {},
		stars = 14,
		battle = {},
	},
	{
		id = "fin_elite",
		slot = "finish",
		units = ALL,
		name = "Elite blue",
		does = "Only for Elite regiments.",
		changes = {},
		stars = 20,
		battle = {},
	},
} :: { Item }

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
	for _, item in Arms.ITEMS do
		if item.id == id then
			return item
		end
	end
	return nil
end

-- Is this item the regiment's to use? stars: how many its unit type has earned.
function Arms.has(item: Item, stars: number, owned: { [string]: boolean }): boolean
	if item.stars then
		return stars >= item.stars
	end
	return item.price == nil or owned[item.id] == true
end

-- Earned and never looked at: the "!" (what a regiment starts with, or was bought, is never new).
function Arms.isNew(item: Item, stars: number, owned: { [string]: boolean }, seen: { [string]: boolean }): boolean
	return item.stars ~= nil and Arms.has(item, stars, owned) and not seen[item.id]
end

return Arms
