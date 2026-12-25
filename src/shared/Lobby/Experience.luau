--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): each unit type a player owns is a regiment that gains
	experience in battle. Experience earns stars; the player places each star on one of the
	regiment's five skills (Config/StatTiers: tier 1 to 5, which the panel shows as 1 to 5 stars).
	Every skill starts at one star, so 20 more can be earned. Cavalry's Aim and Reload are its pistols' and
	carbines' (Dec 25). What a battle gives is Lobby/Pay. Pure (Lune and Roblox): the server
	checks and changes it (ProgressionService), the designer only shows it.
]]

local Config = require("../Config/Experience")
local StatTiers = require("../Config/StatTiers")

export type Regiment = { xp: number, stars: { [string]: number } }

local Experience = {}

Experience.MAX_TIER = 5

-- The skills of a unit type, in the order the panel lists them.
local FOOT = table.freeze({ "Aim", "Reload", "Bayonet", "Discipline", "Stamina" })
local HORSE = table.freeze({ "Charge", "Aim", "Reload", "Discipline", "Stamina" })

function Experience.stats(unit: string): { string }
	return if unit == "Cavalry" then HORSE else FOOT
end

-- The skills that take stars: all of them.
function Experience.placeable(unit: string): { string }
	return Experience.stats(unit)
end

function Experience.new(unit: string): Regiment
	local stars = {}
	for _, stat in Experience.stats(unit) do
		stars[stat] = 1
	end
	return { xp = 0, stars = stars }
end

function Experience.maxStars(unit: string): number
	return #Experience.stats(unit) * (Experience.MAX_TIER - 1)
end

-- What star number n costs: each a little more than the last, in whole tens.
function Experience.cost(n: number): number
	return math.floor(Config.firstStar * Config.growth ^ (n - 1) / 10 + 0.5) * 10
end

-- Stars earned from this much experience, the experience into the next one, and what the next costs
-- (nil when every star is earned).
function Experience.earned(xp: number, unit: string): (number, number, number?)
	local left = math.max(0, xp)
	local max = Experience.maxStars(unit)
	for n = 1, max do
		local cost = Experience.cost(n)
		if left < cost then
			return n - 1, left, cost
		end
		left -= cost
	end
	return max, 0, nil
end

-- Stars placed (above the one each skill starts with).
function Experience.placed(reg: Regiment, unit: string): number
	local n = 0
	for _, stat in Experience.stats(unit) do
		n += (reg.stars[stat] or 1) - 1
	end
	return n
end

-- Stars earned and not placed yet, and no more than the skills still have room for.
function Experience.free(reg: Regiment, unit: string): number
	local room = 0
	for _, stat in Experience.placeable(unit) do
		room += Experience.MAX_TIER - (reg.stars[stat] or 1)
	end
	return math.clamp(Experience.earned(reg.xp, unit) - Experience.placed(reg, unit), 0, room)
end

-- Places one star on a skill, or says why not ("stat", "noStar", "maxed").
function Experience.place(reg: Regiment, unit: string, stat: any): (boolean, string?)
	if type(stat) ~= "string" or table.find(Experience.placeable(unit), stat) == nil then
		return false, "stat"
	end
	if reg.stars[stat] >= Experience.MAX_TIER then
		return false, "maxed"
	end
	if Experience.free(reg, unit) < 1 then
		return false, "noStar"
	end
	reg.stars[stat] += 1
	return true, nil
end

function Experience.title(xp: number, unit: string): string
	local stars = Experience.earned(xp, unit)
	local name = ""
	for _, t in Config.titles do
		if stars >= t.stars then
			name = t.name
		end
	end
	return name
end

-- A saved regiment repaired: a missing or broken field gets its default, and never more stars placed
-- than earned (the stars all come back to be placed again, the experience stays).
function Experience.repair(raw: any, unit: string): Regiment
	local out = Experience.new(unit)
	if type(raw) ~= "table" then
		return out
	end
	local xp = raw.xp
	if type(xp) == "number" and xp == xp and xp > 0 and xp < math.huge then
		out.xp = math.floor(xp)
	end
	if type(raw.stars) == "table" then
		for _, stat in Experience.placeable(unit) do
			local n = raw.stars[stat]
			if type(n) == "number" and n == math.floor(n) and n >= 1 and n <= Experience.MAX_TIER then
				out.stars[stat] = n
			end
		end
	end
	if Experience.placed(out, unit) > Experience.earned(out.xp, unit) then
		out.stars = Experience.new(unit).stars
	end
	return out
end

local WORDS: { [string]: { does: string, gain: string } } = {
	Aim = { does = "Shots land a little closer. The gun does the rest.", gain = "% tighter" },
	Reload = { does = "The next volley comes sooner.", gain = "" },
	Bayonet = { does = "Hits harder in melee.", gain = "% harder" },
	Charge = { does = "The charge and the sabres hit harder.", gain = "% harder" },
	Discipline = { does = "Forms up, turns and recovers quicker.", gain = "% quicker" },
	Stamina = { does = "Tires more slowly.", gain = "% less tired" },
}

-- A battery's own words, where a skill does something else for guns (Sim/Artillery, Battery).
local GUN_WORDS: { [string]: string } = {
	Aim = "The guns are laid truer.",
	Reload = "The guns are loaded sooner.",
	Bayonet = "Gunners and guards fight harder at the guns.",
	Discipline = "Limbers up and goes into action quicker.",
}

-- One decimal at most, and none when it is whole ("1.3", "10").
local function number(n: number): string
	return (string.gsub(string.format("%.1f", n), "%.0$", ""))
end

local function gain(unit: string, stat: string, tier: number, seconds: number?): string
	local m = (StatTiers :: any)[unit][stat][tier]
	if stat == "Reload" then
		return `loads in {number((seconds or 20) * m)} s`
	end
	return number(math.abs(m - 1) * 100) .. WORDS[stat].gain
end

-- The panel's words for a skill at a tier: what it does, what it gives now, and with one more star.
-- seconds: what the regiment's own gun takes to load, before stars (Config/WeaponStats; a musket's 20).
function Experience.describe(unit: string, stat: string, tier: number, seconds: number?): (string, string, string?)
	local now = if tier <= 1 and stat ~= "Reload" then "No bonus yet." else `Now {gain(unit, stat, tier, seconds)}.`
	local next_ = if tier < Experience.MAX_TIER then `Next star: {gain(unit, stat, tier + 1, seconds)}.` else nil
	local does = if unit == "Artillery" then GUN_WORDS[stat] or WORDS[stat].does else WORDS[stat].does
	return does, now, next_
end

return table.freeze(Experience)
