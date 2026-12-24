--!strict
--[[
	Experience (docs/lobby-panels.md "Experience"): each unit type a player owns is a regiment that gains
	experience in battle. Experience earns stars; the player places each star on one of the
	regiment's six skills: Size (1 to 3 stars, Config/Experience.men) and five of Config/StatTiers
	(tier 1 to 5, shown as stars). Every skill starts at one star, so 22 more can be earned. Pure (Lune and Roblox): the server
	checks and changes it (ProgressionService), the designer only shows it.
]]

local Config = require("../Config/Experience")
local StatTiers = require("../Config/StatTiers")

export type Regiment = { xp: number, stars: { [string]: number } }

local Experience = {}

Experience.MAX_TIER = 5

-- The skills of a unit type, in the order the panel lists them.
local FOOT = table.freeze({ "Size", "Aim", "Reload", "Bayonet", "Discipline", "Stamina" })
local HORSE = table.freeze({ "Size", "Charge", "Aim", "Reload", "Discipline", "Stamina" })

function Experience.stats(unit: string): { string }
	return if unit == "Cavalry" then HORSE else FOOT
end

function Experience.new(unit: string): Regiment
	local stars = {}
	for _, stat in Experience.stats(unit) do
		stars[stat] = 1
	end
	return { xp = 0, stars = stars }
end

-- The most stars a skill can have.
function Experience.top(unit: string, stat: string): number
	return if stat == "Size" then #(Config.men :: any)[unit] else Experience.MAX_TIER
end

function Experience.maxStars(unit: string): number
	local n = 0
	for _, stat in Experience.stats(unit) do
		n += Experience.top(unit, stat) - 1
	end
	return n
end

-- Men in the regiment with this many Size stars.
function Experience.men(unit: string, size: number?): number
	local men = (Config.men :: any)[unit]
	return men[math.clamp(size or 1, 1, #men)]
end

-- The bots' Size stars: the marching players' average, so a battle's bots grow with its players.
function Experience.botSize(players: { { [string]: number } }): number
	local sum = 0
	for _, stars in players do
		sum += stars.Size or 1
	end
	return if #players == 0 then 1 else math.floor(sum / #players + 0.5)
end

-- What star number n costs.
function Experience.cost(n: number): number
	return Config.firstStar + (n - 1) * Config.stepStar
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

-- Stars earned and not placed yet.
function Experience.free(reg: Regiment, unit: string): number
	return math.max(0, Experience.earned(reg.xp, unit) - Experience.placed(reg, unit))
end

-- Places one star on a skill, or says why not ("stat", "noStar", "maxed").
function Experience.place(reg: Regiment, unit: string, stat: any): (boolean, string?)
	if type(stat) ~= "string" or table.find(Experience.stats(unit), stat) == nil then
		return false, "stat"
	end
	if reg.stars[stat] >= Experience.top(unit, stat) then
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

-- Experience for one battle.
function Experience.battle(share: number, kills: number, won: boolean): number
	local s = math.clamp(if share == share then share else 0, 0, 1)
	return math.floor(Config.finish * s + 0.5)
		+ math.min(Config.killCap, math.max(0, math.floor(kills)) * Config.perKill)
		+ (if won and s > 0 then Config.win else 0)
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
		for _, stat in Experience.stats(unit) do
			local n = raw.stars[stat]
			if type(n) == "number" and n == math.floor(n) and n >= 1 and n <= Experience.top(unit, stat) then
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
	Size = { does = "More men, but raw levies: each one shoots and fights worse.", gain = " men" },
	Aim = { does = "Shots land closer together.", gain = "% tighter" },
	Reload = { does = "The next volley comes sooner.", gain = "% faster" },
	Bayonet = { does = "Hits harder in melee.", gain = "% harder" },
	Charge = { does = "The charge and the sabres hit harder.", gain = "% harder" },
	Discipline = { does = "Forms up, turns and recovers quicker.", gain = "% quicker" },
	Stamina = { does = "Tires more slowly.", gain = "% less tired" },
}

local function gain(unit: string, stat: string, tier: number): string
	local tiers = (StatTiers :: any)[unit][stat]
	local percent = math.abs(tiers[tier] - 1) * 100
	-- One decimal at most, and none when it is whole ("1.3", "10").
	local text = string.gsub(string.format("%.1f", percent), "%.0$", "")
	return text .. WORDS[stat].gain
end

-- The panel's words for a skill at a tier: what it does, what it gives now, and with one more star.
function Experience.describe(unit: string, stat: string, tier: number): (string, string, string?)
	if stat == "Size" then
		local men = Experience.men(unit, tier)
		local more = if tier < Experience.top(unit, stat) then `, {Experience.men(unit, tier + 1)} with a star` else ""
		return WORDS.Size.does, `{men} men now{more}.`, nil
	end
	local now = if tier <= 1 then "No bonus yet." else `Now {gain(unit, stat, tier)}.`
	local next_ = if tier < Experience.MAX_TIER then `Next star: {gain(unit, stat, tier + 1)}.` else nil
	return WORDS[stat].does, now, next_
end

return table.freeze(Experience)
