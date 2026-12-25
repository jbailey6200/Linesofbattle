--!strict
--[[
	StatTiers (Jeremy Dec 22): five tiers of experience for every stat of a role (five stats since morale went, Dec 22); a regiment has a
	tier 1..5 in each, set per stat. This one table holds every number; Sim/Stats reads it and
	freezes a regiment's multipliers when the battle starts. Edit numbers here, no code.

	What each stat multiplies (tier 1 is a new regiment). The first star gives the most and each one after less
	(Jeremy, Dec 24: "star levels are logarithmic, basically"). Range, aim and misfires come from the weapon
	(Balance.weapons); speed of loading comes from here (docs/weapon-stats.md):
	- Aim: divides the ball's spread (Sim/Ballistics). Small: the gun decides. Gunners' Aim (laying) divides the
	  gun's aim error and is bigger, being the crew's own skill.
	- Reload: multiplies the weapon's load: a musket's 20 s is 21 s raw and 19 s with every star.
	- Discipline: multiplies formation-change, turning and disorder time.
	- Stamina: multiplies the stamina spent (Sim/Stamina, Sim/Charge).
	- Bayonet: multiplies melee and charge hits dealt (cavalry: Charge), on top of the blade's.
	Target: a raw regiment with a Masterwork gun beats a 4 star one with a Cracked gun; full stars beat none about
	7 times in 10 (tools/tiertest, tools/geartest).
]]

export type Tier = { number } -- index 1..5

local AIM = { 1, 1.04, 1.07, 1.09, 1.1 }
local LAYING = { 1, 1.12, 1.2, 1.26, 1.3 }
local RELOAD = { 1.05, 1.02, 0.99, 0.97, 0.95 }
local EASE = { 1, 0.9, 0.82, 0.76, 0.72 }
local MELEE = { 1, 1.15, 1.26, 1.34, 1.4 }

local FOOT = { Aim = AIM, Reload = RELOAD, Discipline = EASE, Stamina = EASE, Bayonet = MELEE }

local StatTiers = {
	-- 11B.2 names per role.
	Line = FOOT,
	Light = FOOT,
	Cavalry = { Aim = AIM, Reload = RELOAD, Discipline = EASE, Stamina = EASE, Charge = MELEE },
	Artillery = { Aim = LAYING, Reload = RELOAD, Discipline = EASE, Stamina = EASE, Bayonet = MELEE },
}

return StatTiers
