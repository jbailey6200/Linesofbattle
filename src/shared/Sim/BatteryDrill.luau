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
	The guards' places are for a gun with others to its right; the right-hand gun's stand on its left
	(BatteryDrill.place), so both guns' are between the two, clear of the trail, the team and the crew.
]]

local BatteryDrill = {}

export type Place = { x: number, z: number }

BatteryDrill.GUN_SPACING = 16 -- studs between two guns' middles: a gun, its guards and the round's carrier need the room
BatteryDrill.MEN_PER_GUN = 10
BatteryDrill.SERVING = 5 -- men it takes to serve a gun at full speed (the first places)
BatteryDrill.FIRST_GUARD = 8
BatteryDrill.RIDERS = { 6, 7 } -- the places with a horse to fight from

BatteryDrill.Unlimbered = {
	{ x = -2.6, z = 9.6 },
	{ x = 4.2, z = -4.5 },
	{ x = -4.2, z = -4.3 },
	{ x = 4.35, z = 2.3 },
	{ x = -4.45, z = 2.75 },
	{ x = -1.6, z = 17.2 }, -- at the limber, for the next round
	{ x = -1.45, z = 23.1 }, -- on the near leader, facing the battle
	{ x = 6.7, z = 1 },
	{ x = 6.7, z = 3.5 },
	{ x = 6.7, z = 6 },
} :: { Place }

BatteryDrill.Limbered = {
	{ x = 1.4, z = -9.4 },
	{ x = -1.4, z = -9.4 },
	{ x = -2, z = 7 },
	{ x = 2, z = 7 },
	{ x = 0, z = 9.5 },
	{ x = -1.45, z = -16.8 },
	{ x = -1.45, z = -28.3 },
	{ x = 5.2, z = -4 },
	{ x = 5.2, z = 2 },
	{ x = 5.2, z = -10 },
} :: { Place }

-- A small mortar on the move: two men have it between them (1 and 3), the sponge marches ahead and the match behind,
-- one follows with its box of shells, the spare men after him and the guards beside it (tools/guns/drill_royal.py has
-- the first five).
BatteryDrill.Carried = {
	{ x = 2.35, z = 0.97 },
	{ x = 3.6, z = -4.2 },
	{ x = -2.35, z = -0.63 },
	{ x = 4.3, z = 4 },
	{ x = 0, z = 7 },
	{ x = -1.6, z = 10.5 },
	{ x = 1.6, z = 10.5 },
	{ x = 7, z = -2 },
	{ x = 7, z = 1.5 },
	{ x = 7, z = 5 },
} :: { Place }

-- Place i of a gun that stands gx along the battery's front, or nil. The rules' x runs the other way than a
-- man's right hand (RegimentSim.right: +X facing +Z), so it is turned over here, and the gun at gx < 0 is the
-- right-hand one (Dec 25: the guards stood in the way of the man who brings the rounds).
function BatteryDrill.place(limbered: boolean, i: number, gx: number, carried: boolean?): Place?
	local moving = if carried then BatteryDrill.Carried else BatteryDrill.Limbered
	local p = (if limbered then moving else BatteryDrill.Unlimbered)[i]
	if p == nil then
		return nil
	elseif i < BatteryDrill.FIRST_GUARD or gx >= 0 then
		return { x = -p.x, z = p.z }
	elseif limbered then
		return { x = p.x, z = p.z }
	end
	-- In action, behind the other gun's three, beyond the man who brings up the rounds.
	return { x = BatteryDrill.GUN_SPACING - p.x, z = p.z + 7.5 }
end

return BatteryDrill
