--!strict
--[[
	StatTiers (Jeremy Dec 22): five tiers of experience for every stat of a role; a regiment has a
	tier 1..5 in each, set per stat. This one table holds every number; Sim/Stats reads it and
	freezes a regiment's multipliers when the battle starts. Edit numbers here, no code.

	What each stat multiplies (tier 1 is a new regiment, x1 everywhere):
	- Aim: divides the ball's spread (Sim/Ballistics), so better shots hit more by geometry, not by
	  a hidden roll. Gunners' Aim divides the gun's aim error the same way.
	- Reload: multiplies the reload time (lower is faster).
	- Discipline: multiplies formation-change time and disorder time.
	- Morale: multiplies the morale lost to fire, losses and charges.
	- Stamina: multiplies fatigue gained (fatigue isn't in the Sim yet: no effect today).
	- Bayonet: multiplies melee and charge hits dealt (cavalry: Charge).
	Target (Jeremy): line v line standing and firing on open ground, all tier 5 v all tier 1, the
	tier-5 side wins about 80%; tiers 2, 3, 4 v 1 about 58, 66, 73% (tools/tiertest).
]]

export type Tier = { number } -- index 1..5

local LINE = {
	Aim = { 1, 1.08, 1.16, 1.24, 1.32 },
	Reload = { 1, 0.97, 0.94, 0.91, 0.88 },
	Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
	Morale = { 1, 0.9, 0.8, 0.7, 0.6 },
	Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
	Bayonet = { 1, 1.1, 1.2, 1.3, 1.4 },
}

local StatTiers = {
	-- 11B.2 names per role.
	Line = LINE,
	Light = table.clone(LINE),
	Cavalry = {
		Aim = { 1, 1.2, 1.4, 1.6, 1.8 }, -- carbines
		Reload = { 1, 0.95, 0.9, 0.85, 0.8 },
		Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
		Morale = { 1, 0.93, 0.86, 0.79, 0.72 },
		Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
		Charge = { 1, 1.1, 1.2, 1.3, 1.4 },
	},
	Artillery = {
		Aim = { 1, 1.2, 1.4, 1.6, 1.8 }, -- divides the guns' aim error
		Reload = { 1, 0.95, 0.9, 0.85, 0.8 },
		Discipline = { 1, 0.9, 0.8, 0.7, 0.6 },
		Morale = { 1, 0.93, 0.86, 0.79, 0.72 },
		Stamina = { 1, 0.9, 0.8, 0.7, 0.6 },
		Bayonet = { 1, 1.1, 1.2, 1.3, 1.4 },
	},
}

return StatTiers
