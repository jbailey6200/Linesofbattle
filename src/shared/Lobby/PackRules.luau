--!strict
--[[
	PackRules: opening a pack (Config/Packs), once, on a profile's data. Pure, so the whole of it is tested in Lune; only
	the server calls `open` (ArmouryService), with its own random source. int(a, b) gives a whole number from a to b.
	The profile's `pity` counts the packs of a kind in a row with nothing Fine or better (Packs.GUARANTEE).
]]

local Armoury = require("./Armoury")
local Packs = require("../Config/Packs")

export type Card = {
	id: string,
	tier: number?, -- weapons
	gold: number?, -- looks he already had: the gold he got for it
}

local PackRules = {}

-- Packs left, this one counted, until the guarantee: 1 means the next pack has something Fine or better.
function PackRules.until_(pity: { [string]: number }?, pack: Packs.Pack): number?
	if not pack.weapons then
		return nil
	end
	local dry = if pity then pity[pack.id] or 0 else 0
	return math.clamp(Packs.GUARANTEE - dry, 1, Packs.GUARANTEE)
end

local function rollItem(pack: Packs.Pack, int: (number, number) -> number): string
	local whole = 0
	for _, it in pack.items do
		whole += it.weight
	end
	local at = int(1, whole)
	for _, it in pack.items do
		at -= it.weight
		if at <= 0 then
			return it.id
		end
	end
	return pack.items[#pack.items].id
end

-- A tier from `from` up, by TIER_ODDS.
local function rollTier(from: number, int: (number, number) -> number): number
	local whole = 0
	for tier = from, #Packs.TIER_ODDS do
		whole += Packs.TIER_ODDS[tier]
	end
	local at = int(1, whole)
	for tier = from, #Packs.TIER_ODDS do
		at -= Packs.TIER_ODDS[tier]
		if at <= 0 then
			return tier
		end
	end
	return #Packs.TIER_ODDS
end

-- nil, or why it can't be opened ("pack", "gold").
function PackRules.refusal(data: any, id: any): string?
	local pack = Packs.get(id)
	if pack == nil then
		return "pack"
	end
	return if type(data.gold) == "number" and data.gold >= pack.price then nil else "gold" -- (NaN: no)
end

-- Takes the gold, rolls the cards and puts them in the profile. Returns the cards and the gold that came back for
-- pieces he had, or nil and why. (The caller writes nothing else: it is one change.)
function PackRules.open(data: any, id: any, int: (number, number) -> number): ({ Card }?, string?, number?)
	local why = PackRules.refusal(data, id)
	if why then
		return nil, why, nil
	end
	local pack = Packs.get(id) :: Packs.Pack
	data.gold -= pack.price
	local cards: { Card } = {}
	local back = 0
	if pack.weapons then
		local sure = PackRules.until_(data.pity, pack) == 1
		local good = false
		for k = 1, pack.cards do
			local item = rollItem(pack, int)
			local tier = rollTier(if sure and not good and k == pack.cards then Packs.GUARANTEE_TIER else 1, int)
			good = good or tier >= Packs.GUARANTEE_TIER
			Armoury.add(data.armoury, item, tier, 1)
			if data.fresh then
				data.fresh[item] = true -- (Lobby/Seen: a "!" on it until he looks)
			end
			table.insert(cards, { id = item, tier = tier })
		end
		data.pity[pack.id] = if good then 0 else (data.pity[pack.id] or 0) + 1
	else
		for _ = 1, pack.cards do
			local item = rollItem(pack, int)
			if data.owned[item] == true then
				local gold = pack.repeatGold or 0
				back += gold
				table.insert(cards, { id = item, gold = gold })
			else
				data.owned[item] = true
				table.insert(cards, { id = item })
			end
		end
		data.gold += back
	end
	return cards, nil, back
end

return PackRules
