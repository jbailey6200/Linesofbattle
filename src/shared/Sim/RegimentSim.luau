--!strict
--[[
	RegimentSim
	One regiment's state and the geometry the other Sim modules share: facing vectors, slot positions
	in world space, killing a slot (bearers last, bible 7.2). Pure Luau, no Roblox APIs.

	Conventions: x and z are ground coordinates in studs. facing is in radians; forward is
	(sin facing, cos facing), so facing 0 looks along +z. The regiment's (x, z) is the center of its
	front rank; slot positions come from Formations.layout (x along the front, z toward the rear).
]]

local Arsenal = require("./Arsenal")
local Battery = require("./Battery")
local Formations = require("./Formations")
local GunNames = require("../Config/GunNames")
local Stats = require("./Stats")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Vec2 = Formations.Vec2

local RegimentSim = {}

export type Spec = {
	id: number,
	side: number,
	role: SimTypes.Role?,
	weapon: SimTypes.Weapon?,
	arms: { [string]: string }?, -- Config/Arms: slot -> item id
	armTiers: { [string]: number }?, -- slot -> tier 1..4
	formation: SimTypes.SimFormation?,
	strength: number,
	x: number,
	z: number,
	facing: number,
	guns: number?, -- artillery only
	gunType: ("gun" | "howitzer" | "mortar")?,
	tier: number?, -- every stat's tier 1..5 (Config/StatTiers); default 1
	tiers: { [string]: number }?, -- per stat, beats `tier`
}

function RegimentSim.new(spec: Spec, morale: number, statTiers: any?): Regiment
	-- Light infantry skirmishes in Loose with rifles unless told otherwise (Jeremy Dec 23).
	local formation = spec.formation or Formations.openFor(spec.role)
	local gunReload: { number } = {}
	local gun = if spec.role == "Artillery" and spec.arms then GunNames.of(spec.arms.gun) else nil
	local guns = if spec.role == "Artillery" then spec.guns or Battery.guns(spec.strength) else 0
	for i = 1, guns do
		gunReload[i] = 0
	end
	return {
		id = spec.id,
		side = spec.side,
		role = spec.role or "Line",
		weapon = spec.weapon or Arsenal.firearm(spec.role, spec.arms),
		arms = spec.arms,
		armTiers = spec.armTiers,
		gunType = spec.gunType or (if GunNames.isMortar(gun) then "mortar" else "gun"),
		gun = gun,
		formation = formation,
		files = if guns > 0 then guns else Formations.defaultFiles(formation, spec.strength),
		ranks = nil,
		spacing = 1,
		x = spec.x,
		z = spec.z,
		facing = spec.facing,
		alive = Formations.fullMask(spec.strength),
		startingStrength = spec.strength,
		strength = spec.strength,
		morale = morale,
		moraleState = "Steady",
		breaks = 0,
		reload = 0,
		gunReload = gunReload,
		targetId = nil,
		assignedTargetId = nil,
		outOfArcSince = nil,
		charging = false,
		chargeTargetId = nil,
		charge = nil,
		disorderedUntil = -math.huge,
		braced = false,
		autoCountercharge = true,
		waypoints = {},
		following = false,
		followX = nil,
		followZ = nil,
		followPlannedAt = -math.huge,
		holdFire = false,
		holdFacing = false,
		lastFacingOrderAt = -math.huge,
		loadedSince = nil,
		commandFireAt = nil,
		fireNow = false,
		spentCounted = false,
		aim = 1,
		stats = Stats.freeze(statTiers, spec.role or "Line", spec.tier, spec.tiers),
		move = nil,
		path = nil,
		pathIndex = 1,
		autoColumn = false,
		needsRepath = false,
		marching = false,
		running = false,
		stamina = 100,
		lastUnderFireAt = -math.huge,
		enemyNearSince = nil,
		clearSince = nil,
		cadence = {},
		recentFire = {},
		tally = { kills = {}, losses = {}, stamp = {} },
	}
end

function RegimentSim.forward(facing: number): (number, number)
	return math.sin(facing), math.cos(facing)
end

function RegimentSim.right(facing: number): (number, number)
	return math.cos(facing), -math.sin(facing)
end

-- Local formation coordinates (x along the front, z toward the rear) to world.
function RegimentSim.toWorld(regiment: Regiment, lx: number, lz: number): (number, number)
	local fx, fz = RegimentSim.forward(regiment.facing)
	local rx, rz = RegimentSim.right(regiment.facing)
	return regiment.x + rx * lx - fx * lz, regiment.z + rz * lx - fz * lz
end

--[[
	The regiment's layout, kept until its shape or its living change (Dec 23: the layout that keeps
	men in their places costs more, and it is asked for many times a tick). Shared: don't change it.
]]
function RegimentSim.layout(regiment: Regiment): { [number]: Vec2 }
	local alive = regiment.alive
	local count, sum, sq = 0, 0, 0
	for i = 1, #alive do
		if alive[i] then
			count += 1
			sum += i
			sq += i * i
		end
	end
	local depth = RegimentSim.depth(regiment)
	local c = regiment.layoutCache
	if
		c
		and c.count == count
		and c.sum == sum
		and c.sq == sq
		and c.slots == #alive
		and c.formation == regiment.formation
		and c.files == regiment.files
		and c.depth == depth
		and c.spacing == regiment.spacing
	then
		return c.layout
	end
	local layout = Formations.layout(
		regiment.formation,
		regiment.files,
		alive,
		depth,
		regiment.spacing,
		if regiment.role == "Cavalry" then Formations.CAVALRY_RANKS else nil,
		regiment.gun
	)
	regiment.layoutCache = {
		count = count,
		sum = sum,
		sq = sq,
		slots = #alive,
		formation = regiment.formation,
		files = regiment.files,
		depth = depth,
		spacing = regiment.spacing,
		layout = layout,
	}
	return layout
end

-- World positions of every living slot, keyed by slot (bearers included).
function RegimentSim.worldPositions(regiment: Regiment): { [number]: Vec2 }
	local layout = RegimentSim.layout(regiment)
	local out: { [number]: Vec2 } = {}
	for i = 1, #regiment.alive do
		local p = layout[i]
		if p then
			local wx, wz = RegimentSim.toWorld(regiment, p.x, p.z)
			out[i] = { x = wx, z = wz }
		end
	end
	return out
end

-- Center of the living soldiers (the aim point for artillery, the reference for angle bands).
function RegimentSim.center(regiment: Regiment): (number, number)
	local layout = RegimentSim.layout(regiment)
	local sx, sz, n = 0, 0, 0
	for i = 1, #regiment.alive do
		local p = layout[i]
		if p then
			sx += p.x
			sz += p.z
			n += 1
		end
	end
	if n == 0 then
		return regiment.x, regiment.z
	end
	return RegimentSim.toWorld(regiment, sx / n, sz / n)
end

function RegimentSim.isBearer(regiment: Regiment, slot: number): boolean
	return slot > regiment.startingStrength
end

-- Slots that may be hit now: soldiers while any live, otherwise the bearers (bible 7.2).
function RegimentSim.hittableSlots(regiment: Regiment): { number }
	local out: { number } = {}
	local last = if regiment.strength > 0 then regiment.startingStrength else #regiment.alive
	local first = if regiment.strength > 0 then 1 else regiment.startingStrength + 1
	for i = first, last do
		if regiment.alive[i] then
			table.insert(out, i)
		end
	end
	return out
end

-- Kills one slot. Returns true if it was alive.
-- The depth a regiment keeps (its ordered ranks, else what its width made it at full strength).
function RegimentSim.depth(regiment: Regiment): number
	return regiment.ranks or math.ceil(regiment.startingStrength / math.max(regiment.files, 1))
end

-- The files it shows now: its depth kept, as many files as its living soldiers need (Dec 21).
function RegimentSim.liveFiles(regiment: Regiment): number
	if Formations.fixedShape(regiment.formation) then
		return regiment.files
	end
	return Formations.liveFiles(regiment.files, RegimentSim.depth(regiment), math.max(regiment.strength, 1))
end

function RegimentSim.kill(regiment: Regiment, slot: number): boolean
	if not regiment.alive[slot] then
		return false
	end
	regiment.alive[slot] = false
	if not RegimentSim.isBearer(regiment, slot) then
		regiment.strength -= 1
	end
	return true
end

function RegimentSim.isAlive(regiment: Regiment): boolean
	for i = 1, #regiment.alive do
		if regiment.alive[i] then
			return true
		end
	end
	return false
end

function RegimentSim.distance(ax: number, az: number, bx: number, bz: number): number
	local dx, dz = ax - bx, az - bz
	return math.sqrt(dx * dx + dz * dz)
end

-- Smallest signed difference a - b, in (-pi, pi].
function RegimentSim.angleDiff(a: number, b: number): number
	local d = (a - b) % (2 * math.pi)
	if d > math.pi then
		d -= 2 * math.pi
	end
	return d
end

-- Facing that looks from (ax, az) toward (bx, bz).
function RegimentSim.headingTo(ax: number, az: number, bx: number, bz: number): number
	return math.atan2(bx - ax, bz - az)
end

return RegimentSim
