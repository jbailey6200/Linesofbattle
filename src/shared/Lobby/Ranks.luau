--!strict
--[[
	Ranks (Jeremy, Dec 25: "a ranking system starting from lieutenant"): an officer's rank, from all the
	experience his regiments ever earned, whatever their type. Nothing new is saved: the profile already holds each
	regiment's experience, which never falls, so neither does a rank. A battle gives about 200. A rank is only shown
	(player list, name plates, the end of a battle): it changes nothing in a fight. Pure (Lune and Roblox).
]]

local Ranks = {}

export type Rank = { name: string, short: string, xp: number }

Ranks.LIST = table.freeze({
	table.freeze({ name = "Lieutenant", short = "Lt.", xp = 0 }),
	table.freeze({ name = "Captain", short = "Capt.", xp = 600 }), -- about 3 battles
	table.freeze({ name = "Major", short = "Maj.", xp = 2000 }), -- 10
	table.freeze({ name = "Lieutenant Colonel", short = "Lt. Col.", xp = 4500 }), -- 22
	table.freeze({ name = "Colonel", short = "Col.", xp = 8500 }), -- 42
	table.freeze({ name = "Brigadier", short = "Brig.", xp = 15000 }), -- 75
	table.freeze({ name = "Major General", short = "Maj. Gen.", xp = 25000 }), -- 125
	table.freeze({ name = "Lieutenant General", short = "Lt. Gen.", xp = 40000 }), -- 200
	table.freeze({ name = "General", short = "Gen.", xp = 60000 }), -- 300
	table.freeze({ name = "Field Marshal", short = "F.M.", xp = 100000 }), -- 500
}) :: { Rank }

-- All the experience of a profile's regiments.
function Ranks.total(regiments: { [string]: { xp: number } }): number
	local sum = 0
	for _, r in regiments do
		sum += math.max(0, r.xp)
	end
	return sum
end

-- The rank (1..) this much experience has reached.
function Ranks.of(xp: number): number
	local at = 1
	for i, r in Ranks.LIST do
		if xp >= r.xp then
			at = i
		end
	end
	return at
end

-- A rank by its number; anything else is the first.
function Ranks.get(n: any): Rank
	return Ranks.LIST[if type(n) == "number" then n else 1] or Ranks.LIST[1]
end

return Ranks
