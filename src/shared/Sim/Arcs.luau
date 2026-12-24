--!strict
--[[
	Arcs (bible 7B.1, 7.4 angle bands)
	- The regiment arc (±45° Line and Column, Dec 24) decides which enemies a regiment may target.
	- Each firing man whose own heading to the target's centre is within ±45° of the front (Loose:
	  its wide arc) aims at that centre; the rest hold their shot (Arcs.bearing).
	- Angle bands, measured from the target's center to the attacker against the target's facing:
	  Front under 60°, Flank 60° to 135°, Rear beyond. Fire from the flank or rear is enfilade.
]]

local Formations = require("./Formations")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance
type Vec2 = Formations.Vec2
-- An enemy man a firing man may aim at (Combat.volley's list): `down` once struck this volley.
export type Mark = { slot: number, x: number, z: number, down: boolean }

local Arcs = {}

local function rad(deg: number): number
	return deg * math.pi / 180
end

function Arcs.regimentHalfAngle(regiment: Regiment, balance: Balance): number
	if regiment.formation == "Column" then
		return rad(balance.arcs.columnHalfDeg)
	elseif regiment.formation == "Square" then
		return math.pi -- every face can fire
	elseif regiment.formation == "Loose" then
		return rad(balance.arcs.looseHalfDeg) -- skirmishers turn to fire where they stand
	end
	return rad(balance.arcs.regimentHalfDeg)
end

-- Is the point inside the regiment's firing arc (measured from its front center)?
function Arcs.inArc(regiment: Regiment, px: number, pz: number, balance: Balance): boolean
	local heading = RegimentSim.headingTo(regiment.x, regiment.z, px, pz)
	return math.abs(RegimentSim.angleDiff(heading, regiment.facing)) <= Arcs.regimentHalfAngle(regiment, balance)
end

-- Which band of the target the attacker stands in.
function Arcs.band(target: Regiment, ax: number, az: number, balance: Balance): SimTypes.Band
	if target.formation == "Square" then
		return "Front" -- squares have no flank or rear
	end
	local cx, cz = RegimentSim.center(target)
	local heading = RegimentSim.headingTo(cx, cz, ax, az)
	local off = math.abs(RegimentSim.angleDiff(heading, target.facing)) * 180 / math.pi
	if off < balance.arcs.frontBandDeg then
		return "Front"
	elseif off <= balance.arcs.flankBandDeg then
		return "Flank"
	end
	return "Rear"
end

-- Hit multiplier for fire arriving in a band (7B.1, 7B.23).
function Arcs.enfilade(band: SimTypes.Band, balance: Balance): number
	if band == "Flank" then
		return balance.arcs.enfiladeFlank
	elseif band == "Rear" then
		return balance.arcs.enfiladeRear
	end
	return 1
end

-- How far off the front a firing man may turn to aim (Dec 24): ±45° in Line, Column and a
-- Square's face; a skirmisher ±looseManHalfDeg (Loose keeps its wide regiment arc for picking a
-- target, but its men bear on a narrower cone: a screen is wide).
function Arcs.manHalfAngle(regiment: Regiment, balance: Balance): number
	if regiment.formation == "Loose" then
		return rad(balance.arcs.looseManHalfDeg)
	end
	return rad(balance.arcs.manHalfDeg)
end

--[[
	Which of `slots` bear on the point (cx, cz), a target's centre: his own heading to it is within
	`half` radians of `facing` (Targeting's tie-break between near targets). shooters: world
	positions keyed by slot.
]]
function Arcs.bearing(
	shooters: { [number]: Vec2 },
	slots: { number },
	facing: number,
	cx: number,
	cz: number,
	half: number
): { number }
	local out: { number } = {}
	for _, slot in slots do
		local s = shooters[slot]
		if s then
			local off = math.abs(RegimentSim.angleDiff(RegimentSim.headingTo(s.x, s.z, cx, cz), facing))
			if off <= half then
				table.insert(out, slot)
			end
		end
	end
	return out
end

--[[
	Where a firing man at `from` aims (Dec 24, Jeremy: "had a lot of guys shoot to the right because
	i was not perfectly in line with them"): the centre of the target's living men (those not
	`down`) within `half` radians of `facing` from him and within `range` studs. When the whole
	target is in his cone, as it mostly is, that is the target's centre; a target too wide for his
	cone (a long line close up) is cut to the part he can bear on. nil: nobody there, he holds.
]]
function Arcs.aimPoint(from: Vec2, facing: number, half: number, range: number, men: { Mark }): (number?, number?)
	local sx, sz, n = 0, 0, 0
	local range2 = range * range
	for _, e in men do
		if not e.down then
			local dx, dz = e.x - from.x, e.z - from.z
			if dx * dx + dz * dz <= range2 and math.abs(RegimentSim.angleDiff(math.atan2(dx, dz), facing)) <= half then
				sx, sz, n = sx + e.x, sz + e.z, n + 1
			end
		end
	end
	if n == 0 then
		return nil, nil
	end
	return sx / n, sz / n
end

--[[
	A Square fires from the face toward the target: returns that face's slots and its outward
	facing. (tx, tz) is the target point in world space.
]]
function Arcs.squareFace(regiment: Regiment, tx: number, tz: number): ({ number }, number)
	local layout = RegimentSim.layout(regiment)
	-- Target in local formation space (x along the front, z toward the rear).
	local fx, fz = RegimentSim.forward(regiment.facing)
	local rx, rz = RegimentSim.right(regiment.facing)
	local dx, dz = tx - regiment.x, tz - regiment.z
	local lx, lz = dx * rx + dz * rz, -(dx * fx + dz * fz)
	local half = 0
	for i = 1, regiment.startingStrength do
		local p = layout[i]
		if p then
			half = math.max(half, math.abs(p.x))
		end
	end
	local cz = half -- the square's center sits half a side behind its front face
	local ox, oz = lx, lz - cz
	local face: string
	if math.abs(ox) > math.abs(oz) then
		face = if ox > 0 then "right" else "left"
	else
		face = if oz < 0 then "front" else "rear"
	end
	local out: { number } = {}
	for i = 1, regiment.startingStrength do
		local p = layout[i]
		if p then
			local on = (face == "front" and p.z < 1)
				or (face == "rear" and p.z > 2 * half - 1)
				or (face == "right" and p.x > half - 1)
				or (face == "left" and p.x < -half + 1)
			if on then
				table.insert(out, i)
			end
		end
	end
	local turn = if face == "front"
		then 0
		elseif face == "right" then math.pi / 2
		elseif face == "rear" then math.pi
		else -math.pi / 2
	return out, regiment.facing + turn
end

-- Slots allowed to fire by formation: the front `firingRanks` ranks of the current layout.
function Arcs.firingSlots(regiment: Regiment, balance: Balance): { number }
	local ranks = balance.volley.firingRanks[regiment.formation] or 1
	local layout = RegimentSim.layout(regiment)
	local out: { number } = {}
	local limit = (ranks - 0.5) * Formations.rankStep(regiment.formation, regiment.spacing)
	for i = 1, regiment.startingStrength do
		local p = layout[i]
		if p and p.z < limit then
			table.insert(out, i)
		end
	end
	return out
end

return Arcs
