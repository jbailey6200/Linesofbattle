--!strict
--[[
	Stats (Jeremy Dec 22, replaces the 11B.4 capped skills): a regiment's tier 1..5 in each stat of
	its role, turned into multipliers from Config/StatTiers and frozen at battle start. Pure Luau.

	A spec may give `tier` (every stat) and/or `tiers` = { Aim = 4, Reload = 2, ... } (per stat).
	The table itself (Config/StatTiers) comes in through Battle.new's config (statTiers), so the
	Sim requires only its siblings; with no table every multiplier is 1.
]]

local Stats = {}

export type Frozen = {
	tiers: { [string]: number },
	aim: number, -- divides ball spread
	reload: number, -- multiplies reload time
	discipline: number, -- multiplies formation and disorder time
	stamina: number, -- multiplies fatigue gained
	bayonet: number, -- multiplies melee and charge hits dealt
	worth: number, -- what a man counts for in Sim/Odds: under 1 in a regiment grown by Size stars
}

local function at(t: { number }?, tier: number): number
	if t == nil then
		return 1
	end
	return t[math.clamp(math.round(tier), 1, #t)]
end

function Stats.freeze(all: any?, role: string?, tier: number?, tiers: { [string]: number }?): Frozen
	local table_ = if all then (all[role or "Line"] or all.Line) else {}
	local chosen: { [string]: number } = {}
	for stat in table_ do
		chosen[stat] = (tiers and tiers[stat]) or tier or 1
	end
	local bayonet = table_.Bayonet or table_.Charge
	local bayonetTier = chosen.Bayonet or chosen.Charge or 1
	-- tiers.Size: a bigger regiment's men are levies (Config/StatTiers).
	local levies = all and all.Levies and (all.Levies[role or "Line"] or all.Levies.Line)
	local levy = levies and levies[math.clamp((tiers and tiers.Size) or 1, 1, #levies)]
		or { aim = 1, reload = 1, bayonet = 1, worth = 1 }
	local frozen: Frozen = {
		tiers = table.freeze(chosen),
		aim = at(table_.Aim, chosen.Aim or 1) * levy.aim,
		reload = at(table_.Reload, chosen.Reload or 1) * levy.reload,
		discipline = at(table_.Discipline, chosen.Discipline or 1),
		stamina = at(table_.Stamina, chosen.Stamina or 1),
		bayonet = at(bayonet, bayonetTier) * levy.bayonet,
		worth = levy.worth,
	}
	return frozen
end

Stats.NEW = Stats.freeze(nil, "Line", 1)

return Stats
