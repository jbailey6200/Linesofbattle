--!strict
--[[
	Arcs (bible 7B.1, 7.4 angle bands)
	- The regiment arc (±35° Line, ±15° Column) decides which enemies a regiment may target.
	- Each file then has its own cone straight ahead: full fire if a living enemy lies within ±12°,
	  oblique fire (×0.85 aim) within ±25°, none beyond. Closer lines lose more to an offset.
	- Angle bands, measured from the target's center to the attacker against the target's facing:
	  Front under 60°, Flank 60° to 135°, Rear beyond. Fire from the flank or rear is enfilade.
]]

local Formations = require("./Formations")
local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Balance = SimTypes.Balance
type Vec2 = Formations.Vec2

local Arcs = {}

local function rad(deg: number): number
	return deg * math.pi / 180
end

function Arcs.regimentHalfAngle(regiment: Regiment, balance: Balance): number
	if regiment.formation == "Column" then
		return rad(balance.arcs.columnHalfDeg)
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

--[[
	Per-shooter fire weight: 1 (full), obliqueAim (oblique) or 0, from the shooter's own cone.
	shooters: world positions keyed by slot; slots: which slots to judge; facing: the regiment's.
]]
function Arcs.fileWeights(
	shooters: { [number]: Vec2 },
	slots: { number },
	facing: number,
	enemies: { [number]: Vec2 },
	enemySlots: number,
	balance: Balance
): { [number]: number }
	local fx, fz = RegimentSim.forward(facing)
	local rx, rz = RegimentSim.right(facing)
	local full = math.tan(rad(balance.arcs.fileFullDeg))
	local oblique = math.tan(rad(balance.arcs.fileObliqueDeg))
	local weights: { [number]: number } = {}
	for _, slot in slots do
		local s = shooters[slot]
		local best = math.huge -- smallest |lateral / ahead| over enemies in front
		if s then
			for e = 1, enemySlots do
				local p = enemies[e]
				if p then
					local dx, dz = p.x - s.x, p.z - s.z
					local ahead = dx * fx + dz * fz
					if ahead > 0 then
						local ratio = math.abs(dx * rx + dz * rz) / ahead
						if ratio < best then
							best = ratio
						end
					end
				end
			end
		end
		weights[slot] = if best <= full then 1 elseif best <= oblique then balance.arcs.obliqueAim else 0
	end
	return weights
end

-- Slots allowed to fire by formation: the front `firingRanks` ranks of the current layout.
function Arcs.firingSlots(regiment: Regiment, balance: Balance): { number }
	local ranks = balance.volley.firingRanks[regiment.formation] or 1
	local layout = RegimentSim.layout(regiment)
	local out: { number } = {}
	local limit = (ranks - 0.5) * Formations.RANK_SPACING
	for i = 1, regiment.startingStrength do
		local p = layout[i]
		if p and p.z < limit then
			table.insert(out, i)
		end
	end
	return out
end

return Arcs
