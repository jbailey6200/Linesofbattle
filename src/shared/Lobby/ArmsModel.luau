--!strict
--[[
	ArmsModel: the Arms tab's words and numbers (docs/lobby-panels.md "Arms") as plain data, tested in Lune;
	UI/Lobby/ArmsView draws them. The rules are Lobby/Armoury's; this only words them.
	- list: the tiles of a slot, his own first; a slot that may stay empty starts with "None" (ArmsModel.NONE).
	- tile: what a weapon's tile says ("In use: Fine", "Yours: Fine, 3 in all", "From packs").
	- card: the weapon picked: its bars against what the regiment carries now, its four conditions and how many he has
	  of each, what two of them make and what one sells for.
]]

local Armoury = require("./Armoury")
local Arms = require("../Config/Arms")
local Catalog = require("../Config/Catalog")
local GunNames = require("../Config/GunNames")
local GunStats = require("../Config/GunStats")
local Packs = require("../Config/Packs")
local WeaponStats = require("../Config/WeaponStats")

export type State = {
	unit: string,
	worn: { [string]: string }, -- slot -> item id, tried on or saved
	tiers: { [string]: number }, -- slot -> tier of the worn one
	saved: { [string]: string }, -- what the regiment really carries
	savedTiers: { [string]: number },
	stock: Armoury.Stock,
	reload: number?, -- his Reload stars' share of the loading time (Config/StatTiers)
}
export type Tile = { words: string, tier: number?, mine: boolean, worn: boolean }
export type Bar = { name: string, score: number, delta: number? } -- delta: against what is carried now
export type TierRow = { tier: number, name: string, count: string, mine: boolean, chosen: boolean }
export type Card = {
	id: string,
	name: string,
	load: string,
	note: string?,
	tiers: { TierRow },
	bars: { Bar },
	combine: { text: string, sure: string }?,
	sell: { text: string, sure: string }?,
	user: string?, -- the unit type that has the only copy
}

local ArmsModel = {}

ArmsModel.NONE = "none"

local function tierIn(tiers: { [string]: number }, slot: string): number
	return tiers[slot] or WeaponStats.STANDARD
end

-- Copies of any tier.
function ArmsModel.total(armoury: Armoury.Counts, id: string): number
	local n = 0
	for tier = 1, #WeaponStats.TIERS do
		n += Armoury.count(armoury, id, tier)
	end
	return n
end

-- The best tier of it this unit type may be given now, or nil.
function ArmsModel.best(stock: Armoury.Stock, unit: string, id: string): number?
	for tier = #WeaponStats.TIERS, 1, -1 do
		if Armoury.mayCarry(stock, unit, id, tier) then
			return tier
		end
	end
	return nil
end

function ArmsModel.list(unit: string, slot: string, stock: Armoury.Stock): { string }
	local his, rest = {}, {}
	for _, item in Arms.list(unit, slot) do
		local mine = Arms.issued(item.id, unit) or stock.all or ArmsModel.total(stock.armoury, item.id) > 0
		table.insert(if mine then his else rest, item.id)
	end
	if Arms.MAY_BE_EMPTY[slot] then
		table.insert(his, 1, ArmsModel.NONE)
	end
	for _, id in rest do
		table.insert(his, id)
	end
	return his
end

function ArmsModel.tile(s: State, slot: string, id: string): Tile
	if id == ArmsModel.NONE then
		local worn = s.worn[slot] == nil
		return {
			words = if not worn then "" elseif s.saved[slot] == nil then "In use" else "Trying",
			mine = true,
			worn = worn,
		}
	end
	if slot == "gun" then -- a battery's to pick, all of them, in one condition
		local worn = s.worn[slot] == id
		return {
			words = if not worn
				then `Reaches {math.floor(GunStats.reach(id) + 0.5)}`
				elseif s.saved[slot] == id then "In use"
				else "Trying",
			mine = true,
			worn = worn,
		}
	end
	local best = ArmsModel.best(s.stock, s.unit, id)
	if s.worn[slot] == id then
		local tier = tierIn(s.tiers, slot)
		local kept = s.saved[slot] == id and tierIn(s.savedTiers, slot) == tier
		local word = if kept then "In use" else "Trying"
		return {
			words = `{word}: {WeaponStats.tierName(tier)}`,
			tier = tier,
			mine = Armoury.mayCarry(s.stock, s.unit, id, tier),
			worn = true,
		}
	end
	local n = ArmsModel.total(s.stock.armoury, id)
	if best then
		return {
			words = `Yours: {WeaponStats.tierName(best)}{if n > 1 then `, {n} in all` else ""}`,
			tier = best,
			mine = true,
			worn = false,
		}
	elseif n > 0 then
		return { words = "In use elsewhere", mine = false, worn = false }
	end
	return { words = "From packs", mine = false, worn = false }
end

local function unitName(unit: string): string
	return Catalog.UNITS[unit].name
end

-- A gun: its bars against the one the battery has now. No tiers, nothing to combine or sell.
local function gunCard(s: State, id: string, name: string): Card
	local bars: { Bar } = {}
	local now = s.saved.gun
	for _, bar in GunStats.BARS do
		local score = GunStats.score(id, bar) or 0
		local other = if now and now ~= id then GunStats.score(now, bar) else nil
		table.insert(bars, { name = bar, score = score, delta = if other then score - other else nil })
	end
	return {
		id = id,
		name = name,
		load = string.format("Loads in %.0f s", GunStats.seconds(id) * (s.reload or 1)),
		note = if GunNames.isCarried(id)
			then "Set up forward. Its crew can pick it up and carry it, slowly"
			elseif GunNames.isMortar(id) then "Set up forward. It never moves"
			else nil,
		tiers = {},
		bars = bars,
	}
end

function ArmsModel.card(s: State, slot: string): Card?
	local id = s.worn[slot]
	local item = if id then Arms.get(id) else nil
	if item and slot == "gun" then
		return gunCard(s, id, item.name)
	end
	local stats = WeaponStats.get(id)
	if item == nil or stats == nil then
		return nil
	end
	local tier = tierIn(s.tiers, slot)
	local bars: { Bar } = {}
	local nowId, nowTier = s.saved[slot], tierIn(s.savedTiers, slot)
	local trying = nowId ~= nil and (nowId ~= id or nowTier ~= tier)
	for _, bar in WeaponStats.bars(id) do
		local score = WeaponStats.score(id, bar, tier) :: number
		local now = if trying then WeaponStats.score(nowId, bar, nowTier) else nil
		table.insert(bars, { name = bar, score = score, delta = if now then score - now else nil })
	end
	local load, note = "", nil :: string?
	if stats.load and stats.seconds then
		load = string.format("%s, loads in %.1f s", WeaponStats.LOADS[stats.load], stats.seconds * (s.reload or 1))
		if slot == "musket" and not stats.bayonet then
			note = "Takes no bayonet"
		end
	elseif stats.plug then
		note = "No firing while it is fixed"
	elseif stats.hand then
		note = "Instead of a bayonet"
	elseif slot == "blade" then
		local gun = WeaponStats.get(s.worn.musket)
		if gun and gun.bayonet == false then
			note = "Your long arm takes no bayonet"
		end
	end
	local tiers: { TierRow } = {}
	for k, t in WeaponStats.TIERS do
		local n = Armoury.count(s.stock.armoury, id, k)
		local issued = Armoury.issued(s.unit, id, k)
		table.insert(tiers, {
			tier = k,
			name = t.name,
			count = if n > 0 then `x{n}` elseif issued then "Issued" elseif s.stock.all then "Free" else "None",
			mine = Armoury.mayCarry(s.stock, s.unit, id, k),
			chosen = k == tier,
		})
	end
	local combine, sell = nil, nil
	if Armoury.combineRefusal(s.stock.armoury, id, tier) == nil then
		local next_ = WeaponStats.tierName(tier + 1)
		combine = {
			text = `Combine 2 to {next_}`,
			sure = `Two of these make one {next_}. Tap again.`,
		}
	end
	if Armoury.sellRefusal(s.stock, id, tier) == nil then
		local gold = Packs.SELL[tier]
		sell = {
			text = `Sell for {gold}`,
			sure = `Sell one {WeaponStats.tierName(tier)} for {gold} gold? Tap again.`,
		}
	end
	local user = nil
	if not Armoury.mayCarry(s.stock, s.unit, id, tier) then
		for _, unit in Armoury.users(s.stock.looks, id, tier) do
			user = if unit ~= s.unit then unitName(unit) else user
		end
	end
	return {
		id = id,
		name = item.name,
		load = load,
		note = note,
		tiers = tiers,
		bars = bars,
		combine = combine,
		sell = sell,
		user = user,
	}
end

return ArmsModel
