--!strict
--[[
	Armoury (docs/lobby-panels.md "Packs"; Jeremy, Dec 24): the weapons a player has, by tier, and what he may do with
	them. One copy arms one unit type. The Standard piece a unit type is issued (Config/Arms `issue`) is free, never runs
	out, and isn't in here, so it can't be sold or combined.
	- Two of one weapon and tier make one of the next tier. Always: nothing is rolled.
	- A copy in use can't be sold. Combining may use it up: the regiment then carries what was made of it.
	Pure (Lune and Roblox): the server does it (ArmouryService), the panels use it to say what a button does.
]]

local Arms = require("../Config/Arms")
local Catalog = require("../Config/Catalog")
local Packs = require("../Config/Packs")
local WeaponStats = require("../Config/WeaponStats")

export type Counts = { [string]: { number } } -- weapon id -> copies of tier 1, 2, 3, 4
-- looks: the saved looks by unit type. all: he has every weapon in every tier for nothing (a tester, Util/Tester).
export type Stock = { armoury: Counts, looks: { [string]: any }, all: boolean? }

local Armoury = {}

Armoury.MOST = 9999

function Armoury.count(armoury: Counts, id: string, tier: number): number
	local c = armoury[id]
	return if c then c[tier] or 0 else 0
end

function Armoury.add(armoury: Counts, id: string, tier: number, n: number)
	local c = armoury[id]
	if c == nil then
		c = { 0, 0, 0, 0 }
		armoury[id] = c
	end
	c[tier] = math.clamp(c[tier] + n, 0, Armoury.MOST)
	if c[1] + c[2] + c[3] + c[4] == 0 then
		armoury[id] = nil
	end
end

function Armoury.issued(unit: string, id: string, tier: number): boolean
	return tier == WeaponStats.STANDARD and Arms.issued(id, unit)
end

-- The tier of the weapon in a slot of a look.
function Armoury.tierOf(look: any, slot: string): number
	local tier = if type(look) == "table" and type(look.tiers) == "table" then look.tiers[slot] else nil
	return if WeaponStats.isTier(tier) then tier else WeaponStats.STANDARD
end

-- The unit types whose saved look takes a copy of this weapon and tier, in Catalog order.
function Armoury.users(looks: { [string]: any }, id: string, tier: number): { string }
	local out = {}
	for _, unit in Catalog.UNIT_TYPES do
		local look = looks[unit]
		if type(look) == "table" and type(look.arms) == "table" and not Armoury.issued(unit, id, tier) then
			for slot, worn in look.arms do
				if worn == id and Armoury.tierOf(look, slot) == tier then
					table.insert(out, unit)
					break
				end
			end
		end
	end
	return out
end

-- Copies no regiment carries.
function Armoury.spare(stock: Stock, id: string, tier: number): number
	return math.max(0, Armoury.count(stock.armoury, id, tier) - #Armoury.users(stock.looks, id, tier))
end

-- May this unit type be given it now: issued, or a copy left when every other unit type has its own.
function Armoury.mayCarry(stock: Stock, unit: string, id: string, tier: number): boolean
	if stock.all or Armoury.issued(unit, id, tier) then
		return true
	end
	local others = 0
	for _, u in Armoury.users(stock.looks, id, tier) do
		others += if u ~= unit then 1 else 0
	end
	return Armoury.count(stock.armoury, id, tier) > others
end

-- Does the look he saved really have its copy (a tester who stopped being one may have saved more than he has)?
-- The unit types take theirs in Catalog order.
function Armoury.carries(stock: Stock, unit: string, id: string, tier: number): boolean
	if stock.all or Armoury.issued(unit, id, tier) then
		return true
	end
	local at = table.find(Armoury.users(stock.looks, id, tier), unit) or 1
	return Armoury.count(stock.armoury, id, tier) >= at
end

local function known(id: any, tier: any): boolean
	return Arms.isWeapon(id) and WeaponStats.isTier(tier)
end

-- Can two of these be made into one of the next tier? nil, or why not ("arms", "best", "two").
function Armoury.combineRefusal(armoury: Counts, id: any, tier: any): string?
	if not known(id, tier) then
		return "arms"
	elseif tier >= WeaponStats.MASTERWORK then
		return "best"
	elseif Armoury.count(armoury, id, tier) < 2 then
		return "two"
	end
	return nil
end

-- data: a profile. Returns (ok, reason).
function Armoury.combine(data: any, id: any, tier: any): (boolean, string?)
	local why = Armoury.combineRefusal(data.armoury, id, tier)
	if why then
		return false, why
	end
	Armoury.add(data.armoury, id, tier, -2)
	Armoury.add(data.armoury, id, tier + 1, 1)
	-- A regiment that carried one of the two carries what was made of them.
	local users = Armoury.users(data.looks, id, tier)
	local short = #users - Armoury.count(data.armoury, id, tier)
	for i, unit in users do
		if i > short then
			break
		end
		if Armoury.mayCarry({ armoury = data.armoury, looks = data.looks }, unit, id, tier + 1) then
			for slot, worn in data.looks[unit].arms do
				if worn == id then
					data.looks[unit].tiers[slot] = tier + 1
				end
			end
		end
	end
	return true, nil
end

-- nil, or why it can't be sold ("arms", "none", "inUse").
function Armoury.sellRefusal(stock: Stock, id: any, tier: any): string?
	if not known(id, tier) then
		return "arms"
	elseif Armoury.count(stock.armoury, id, tier) < 1 then
		return "none"
	elseif Armoury.spare(stock, id, tier) < 1 then
		return "inUse"
	end
	return nil
end

-- Takes one copy. Returns (gold to pay him, nil), or (nil, why).
function Armoury.sell(data: any, id: any, tier: any): (number?, string?)
	local why = Armoury.sellRefusal({ armoury = data.armoury, looks = data.looks }, id, tier)
	if why then
		return nil, why
	end
	Armoury.add(data.armoury, id, tier, -1)
	return Packs.SELL[tier], nil
end

-- One by one, for a player who can't be offered packs: takes the gold, gives the copy. (price, nil) or (nil, why).
function Armoury.buy(data: any, id: any, tier: any): (number?, string?)
	if not known(id, tier) then
		return nil, "arms"
	end
	local price = Packs.DIRECT[tier]
	if price == nil then
		return nil, "made"
	end
	if not (data.gold >= price) then -- (NaN: no)
		return nil, "gold"
	end
	data.gold -= price
	Armoury.add(data.armoury, id, tier, 1)
	return price, nil
end

-- A saved armoury, repaired: known weapons, whole counts.
function Armoury.repair(raw: any): Counts
	local out: Counts = {}
	if type(raw) ~= "table" then
		return out
	end
	for id, counts in raw do
		if Arms.isWeapon(id) and type(counts) == "table" then
			for tier = 1, #WeaponStats.TIERS do
				local n = counts[tier]
				if type(n) == "number" and n == n and n >= 1 then
					Armoury.add(out, id, tier, math.floor(math.min(n, Armoury.MOST)))
				end
			end
		end
	end
	return out
end

return Armoury
