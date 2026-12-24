--!strict
--[[
	StatTiers (Jeremy Dec 22): five tiers of experience for every stat of a role (five stats since morale went, Dec 22); a regiment has a
	tier 1..5 in each, set per stat. This one table holds every number; Sim/Stats reads it and
	freezes a regiment's multipliers when the battle starts. Edit numbers here, no code.

	What each stat multiplies (tier 1 is a new regiment, x1 everywhere):
	- Aim: divides the ball's spread (Sim/Ballistics), so better shots hit more by geometry, not by
	  a hidden roll. Gunners' Aim divides the gun's aim error the same way.
	- Reload: multiplies the reload time (lower is faster).
	- Discipline: multiplies formation-change, turning and disorder time (faster forming, turning
	  and re-forming).
	- Stamina: multiplies fatigue gained (fatigue isn't in the Sim yet: no effect today).
	- Bayonet: multiplies melee and charge hits dealt (cavalry: Charge).
	Target (Jeremy): line v line standing and firing on open ground, all tier 5 v all tier 1, the
	tier-5 side wins about 80%; tiers 2, 3, 4 v 1 about 58, 66, 73% (tools/tiertest).
]]

export type Tier = { number } -- index 1..5

local LINE = {
	Aim = { 1, 1.015, 1.03, 1.045, 1.06 },
	Reload = { 1, 0.9875, 0.975, 0.9625, 0.95 },
	Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
	Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
	Bayonet = { 1, 1.1, 1.2, 1.3, 1.4 },
}

-- Size stars (Jeremy Dec 23): a bigger regiment is "a bunch of levies". What every man's stats are
-- multiplied by at 1, 2 and 3 Size stars (Config/Experience.men). `worth` is what one man counts for when
-- the AI weighs a fight (Sim/Odds). Tuned with tools/levytest, new regiments of the same kind:
-- the bigger one wins somewhat more than half, never always.
local NONE = { aim = 1, reload = 1, bayonet = 1, worth = 1 }
local LEVIES = {
	Line = {
		NONE,
		{ aim = 0.67, reload = 1.15, bayonet = 0.6, worth = 0.68 },
		{ aim = 0.42, reload = 1.3, bayonet = 0.47, worth = 0.5 },
	},
	Light = {
		NONE,
		{ aim = 0.46, reload = 1.2, bayonet = 0.54, worth = 0.55 },
		{ aim = 0.3, reload = 1.3, bayonet = 0.41, worth = 0.4 },
	},
	Cavalry = {
		NONE,
		{ aim = 0.43, reload = 1.2, bayonet = 0.6, worth = 0.55 },
		{ aim = 0.3, reload = 1.3, bayonet = 0.46, worth = 0.4 },
	},
}

local StatTiers = {
	Levies = LEVIES,
	-- 11B.2 names per role.
	Line = LINE,
	-- Light infantry (Dec 23): picked shots who load a rifle; Aim climbs faster than the line's (aimed
	-- fire, man by man), Reload a little faster with experience; the rest as the line.
	Light = {
		Aim = { 1, 1.025, 1.05, 1.075, 1.1 },
		Reload = { 1, 0.98, 0.96, 0.94, 0.92 },
		Discipline = LINE.Discipline,
		Stamina = LINE.Stamina,
		Bayonet = LINE.Bayonet,
	},
	Cavalry = {
		Aim = { 1, 1.2, 1.4, 1.6, 1.8 }, -- carbines
		Reload = { 1, 0.95, 0.9, 0.85, 0.8 },
		Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
		Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
		Charge = { 1, 1.1, 1.2, 1.3, 1.4 },
	},
	Artillery = {
		Aim = { 1, 1.2, 1.4, 1.6, 1.8 }, -- divides the guns' aim error
		Reload = { 1, 0.95, 0.9, 0.85, 0.8 },
		Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
		Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
		Bayonet = { 1, 1.1, 1.2, 1.3, 1.4 },
	},
}

return StatTiers
