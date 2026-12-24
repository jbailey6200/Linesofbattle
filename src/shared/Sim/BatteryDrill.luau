--!strict
--[[
	BatteryDrill: where each man of a gun's detachment stands, for the rules (Sim/Battery) and for
	drawing. Horse artillery, 10 men a gun (Jeremy Dec 24: "identical to real 6lb horse artillery").

	Studs from the gun: the origin is the ground under its axle, x to the right of the way the battery
	faces, z toward the rear (so the muzzle is at -z in action).
	Jeremy Dec 24: "a crew of 4-5 per, 2-4 on horse around it as carriers and the rest are artillery
	guards". So 1 to 5 serve the gun (1 trail, who also aims; 2 sponge; 3 load; 4 vent; 5 fire), 6 and 7
	are mounted (they drive the team and bring up the rounds) and 8 to 10 guard it with muskets. When one
	of the crew falls, the last man of the list takes his place: a guard first.
	Limbered, the gun is towed trail first behind its limber and four horses: 1 and 2 ride on the limber,
	3 to 5 behind the gun, 6 and 7 drive on the near horses, and the guards keep up beside them.
]]

local BatteryDrill = {}

export type Place = { x: number, z: number }

BatteryDrill.GUN_SPACING = 12 -- studs between two guns' middles
BatteryDrill.MEN_PER_GUN = 10
BatteryDrill.SERVING = 5 -- men it takes to serve a gun at full speed (the first places)
BatteryDrill.FIRST_GUARD = 8

BatteryDrill.Unlimbered = {
	{ x = 0, z = 7.5 },
	{ x = 3.2, z = -3 },
	{ x = -3.2, z = -3 },
	{ x = 3.2, z = 2.2 },
	{ x = -3.2, z = 2.6 },
	{ x = -2.2, z = 30 },
	{ x = -2.2, z = 39 },
	{ x = -3, z = 13 },
	{ x = 0, z = 13 },
	{ x = 3, z = 13 },
} :: { Place }

BatteryDrill.Limbered = {
	{ x = 1.3, z = -11 },
	{ x = -1.3, z = -11 },
	{ x = -2.6, z = 9 },
	{ x = 2.6, z = 9 },
	{ x = 0, z = 14 },
	{ x = -1.8, z = -21 },
	{ x = -1.8, z = -31 },
	{ x = 4.6, z = -4 },
	{ x = 4.6, z = 2 },
	{ x = 4.6, z = -10 },
} :: { Place }

return BatteryDrill
