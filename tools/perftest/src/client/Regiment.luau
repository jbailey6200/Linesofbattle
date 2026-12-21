--!strict
--[[
	Regiment (perf test): one regiment's soldiers, its alive mask and its slot layout.
	Positions come from the real Sim/Formations module, so closing ranks look the way the game will.
	Men ease to new slots over 1.5 s (bible 7.2); the dead fall once and are left where they fell.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ragdolls = require(script.Parent.Ragdolls)
local Rigs = require(script.Parent.Rigs)
ReplicatedStorage:WaitForChild("Sim", 10)
local Formations = require(ReplicatedStorage.Sim.Formations)
local RngModule = require(ReplicatedStorage.Sim.Rng)

type Rng = RngModule.Rng

local EASE_SECONDS = 1.5
local TORSO_HEIGHT = 3
local NEAR_DISTANCE = 120
local FALL_OFFSET = CFrame.new(0, -2.5, 0) * CFrame.Angles(math.pi / 2, 0, 0)

local Regiment = {}

export type Regiment = {
	option: Rigs.Option,
	strength: number,
	files: number,
	soldiers: { Rigs.Soldier },
	mask: { boolean },
	from: { Vector3 },
	to: { Vector3 },
	easeStart: number,
	easing: boolean,
	dirty: boolean,
	wasMarching: boolean,
	justFell: { number },
	home: Vector3,
	facing: Vector3,
	width: number,
	cframe: CFrame,
}

local function slotVectors(regiment: Regiment): { Vector3 }
	local positions = Formations.layout("Line", regiment.files, regiment.mask)
	local out: { Vector3 } = {}
	for i = 1, #regiment.mask do
		local p = positions[i]
		-- Dead slots keep their last spot (they are not moved anyway).
		out[i] = if p then Vector3.new(p.x, 0, p.z) else regiment.to[i] or Vector3.zero
	end
	return out
end

function Regiment.new(
	option: Rigs.Option,
	figures: number,
	home: Vector3,
	facing: Vector3,
	looks: { Rigs.Look },
	parent: Instance
): Regiment
	local strength = figures - Formations.BEARERS
	local files = Formations.defaultFiles("Line", strength)
	local folder = Instance.new("Folder")
	folder.Name = "Regiment"
	folder.Parent = parent

	local regiment: Regiment = {
		option = option,
		strength = strength,
		files = files,
		soldiers = {},
		mask = Formations.fullMask(strength),
		from = {},
		to = {},
		easeStart = 0,
		easing = false,
		dirty = true,
		wasMarching = false,
		justFell = {},
		home = home,
		facing = facing,
		width = (files - 1) * Formations.FILE_SPACING,
		cframe = CFrame.lookAt(home, home + facing),
	}
	for i = 1, figures do
		regiment.soldiers[i] = Rigs.build(option, looks[(i - 1) % #looks + 1], folder)
	end
	regiment.to = slotVectors(regiment)
	regiment.from = table.clone(regiment.to)
	return regiment
end

function Regiment.aliveCount(regiment: Regiment): number
	local n = 0
	for i = 1, regiment.strength do
		if regiment.mask[i] then
			n += 1
		end
	end
	return n
end

-- Start easing every man from where he stands now to his new slot.
local function relayout(regiment: Regiment, now: number)
	local alpha = if regiment.easing then math.clamp((now - regiment.easeStart) / EASE_SECONDS, 0, 1) else 1
	for i = 1, #regiment.to do
		regiment.from[i] = regiment.from[i]:Lerp(regiment.to[i], alpha)
	end
	regiment.to = slotVectors(regiment)
	regiment.easeStart = now
	regiment.easing = true
	regiment.dirty = true
end

-- Kill `count` random living soldiers (never the bearers while any soldier lives).
function Regiment.kill(regiment: Regiment, rng: Rng, count: number, now: number)
	local alive: { number } = {}
	for i = 1, regiment.strength do
		if regiment.mask[i] then
			table.insert(alive, i)
		end
	end
	for _ = 1, math.min(count, #alive) do
		local pick = rng:int(1, #alive)
		local slot = alive[pick]
		alive[pick] = alive[#alive]
		alive[#alive] = nil
		regiment.mask[slot] = false
		table.insert(regiment.justFell, slot)
	end
	relayout(regiment, now)
end

-- Everyone stands up again at full strength (the test runs forever).
function Regiment.reset(regiment: Regiment)
	for i = 1, #regiment.mask do
		regiment.mask[i] = true
		Ragdolls.restore(regiment.soldiers[i])
	end
	regiment.to = slotVectors(regiment)
	regiment.from = table.clone(regiment.to)
	regiment.easing = false
	regiment.dirty = true
end

function Regiment.frontCFrame(regiment: Regiment): CFrame
	return regiment.cframe * CFrame.new(0, 0, -1.5)
end

--[[
	Queues this frame's moves. advance = studs marched from home along facing; swingAngle = march leg
	angle (0 when halted). nearLeft = how many more soldiers may be posed this frame.
	Returns (moving BaseParts this frame, nearLeft).
]]
function Regiment.update(
	regiment: Regiment,
	now: number,
	advance: number,
	marching: boolean,
	swingAngle: number,
	cameraPosition: Vector3,
	nearLeft: number,
	partsOut: { BasePart },
	cframesOut: { CFrame }
): (number, number)
	local option = regiment.option
	local base = regiment.home + regiment.facing * advance + Vector3.new(0, TORSO_HEIGHT, 0)
	regiment.cframe = CFrame.lookAt(base, base + regiment.facing)
	local perSoldier = Rigs.MOVING_PARTS[option]
	local moved = 0

	for _, slot in regiment.justFell do
		local soldier = regiment.soldiers[slot]
		-- Flung back, away from the enemy (as if hit by a ball from the front).
		local ragdolled = option ~= "C" and Ragdolls.start(soldier, -regiment.facing.X, -regiment.facing.Z, slot, now)
		if not ragdolled then
			local local3 = regiment.from[slot]
			Rigs.queue(option, soldier, regiment.cframe * CFrame.new(local3) * FALL_OFFSET, nil, partsOut, cframesOut)
			moved += perSoldier
		end
	end
	table.clear(regiment.justFell)

	-- One more pass when the march stops, so posed legs come back to standing.
	if marching ~= regiment.wasMarching then
		regiment.wasMarching = marching
		regiment.dirty = true
	end
	if not (marching or regiment.easing or regiment.dirty) then
		return moved, nearLeft
	end

	local alpha = 1
	if regiment.easing then
		alpha = math.clamp((now - regiment.easeStart) / EASE_SECONDS, 0, 1)
		if alpha >= 1 then
			regiment.easing = false
			regiment.from = table.clone(regiment.to)
		end
	end

	local mask = regiment.mask
	for i = 1, #mask do
		if mask[i] then
			local local3 = if alpha >= 1 then regiment.to[i] else regiment.from[i]:Lerp(regiment.to[i], alpha)
			local cf = regiment.cframe * CFrame.new(local3)
			local swing: number? = nil
			if nearLeft > 0 and (cf.Position - cameraPosition).Magnitude < NEAR_DISTANCE then
				nearLeft -= 1
				swing = if marching then swingAngle * (if i % 2 == 0 then 1 else -1) else 0
			end
			Rigs.queue(option, regiment.soldiers[i], cf, swing, partsOut, cframesOut)
			moved += perSoldier
		end
	end
	regiment.dirty = false
	return moved, nearLeft
end

function Regiment.destroy(regiment: Regiment)
	local first = regiment.soldiers[1]
	if first and first.model.Parent then
		(first.model.Parent :: Instance):Destroy()
	end
	table.clear(regiment.soldiers)
end

return Regiment
