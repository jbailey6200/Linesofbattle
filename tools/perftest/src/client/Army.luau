--!strict
--[[
	Army (perf test): 16 regiments, 8 per side, facing each other across the field.
	Every regiment marches 18 s forward, halts 2 s and fires, marches 18 s back, halts 2 s and fires:
	a volley every 20 s, staggered so the field is never quiet. Each volley kills about 5% of the
	regiment opposite; a regiment that falls under 80% strength stands up again, so the load
	stays close to the full count for a whole 3-minute capture.

	All soldiers are moved with one workspace:BulkMoveTo per frame.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Regiment = require(script.Parent.Regiment)
local Rigs = require(script.Parent.Rigs)
local Vfx = require(script.Parent.Vfx)
ReplicatedStorage:WaitForChild("Sim", 10)
local Rng = require(ReplicatedStorage.Sim.Rng)

local REGIMENTS_PER_SIDE = 8
local START_DISTANCE = 230 -- studs from the center line
local MARCH_SPEED = 8 -- studs/s, bible 7.3 line speed
local CYCLE = 40
local MARCH_SECONDS = 18
local VOLLEY_AT = { 19, 39 }
local KILL_SHARE = 0.05
local RESET_SHARE = 0.8 -- stand everyone up again below this share alive
local NEAR_BUDGET = 300 -- posed soldiers per frame (bible 8.2 PC budget)
local STEP_HZ = 1.6 -- march steps per second

local COATS: { { Color3 } } = {
	{
		Color3.fromRGB(170, 35, 35),
		Color3.fromRGB(150, 30, 45),
		Color3.fromRGB(190, 60, 40),
		Color3.fromRGB(130, 25, 25),
		Color3.fromRGB(175, 45, 60),
		Color3.fromRGB(160, 50, 30),
		Color3.fromRGB(200, 40, 40),
		Color3.fromRGB(140, 40, 40),
	},
	{
		Color3.fromRGB(35, 55, 140),
		Color3.fromRGB(30, 45, 110),
		Color3.fromRGB(50, 70, 160),
		Color3.fromRGB(25, 40, 95),
		Color3.fromRGB(45, 60, 125),
		Color3.fromRGB(60, 80, 150),
		Color3.fromRGB(35, 50, 120),
		Color3.fromRGB(40, 65, 135),
	},
}
local TROUSERS = { Color3.fromRGB(235, 232, 220), Color3.fromRGB(150, 150, 145) }
local SKINS = {
	Color3.fromRGB(255, 220, 185),
	Color3.fromRGB(225, 175, 135),
	Color3.fromRGB(165, 115, 80),
	Color3.fromRGB(95, 65, 45),
}

local Army = {}

type Unit = {
	regiment: Regiment.Regiment,
	emitter: Vfx.Emitter,
	side: number,
	index: number,
	phaseOffset: number,
	lastPhase: number,
}

local units: { Unit } = {}
local folder: Folder? = nil
local option: Rigs.Option = "A"
local soldierCount = 0
local rng = Rng.new(2026)
local partsList: { BasePart } = {}
local cframeList: { CFrame } = {}
local movingParts = 0

local function looksFor(side: number, index: number): { Rigs.Look }
	local looks: { Rigs.Look } = {}
	local coat = COATS[side][index]
	for s = 1, #SKINS do
		table.insert(looks, { coat = coat, trousers = TROUSERS[side], skin = SKINS[s] })
	end
	return looks
end

-- How far along facing a regiment stands at phase p of its cycle, and whether it is marching.
local function marchAt(p: number): (number, boolean)
	local far = MARCH_SPEED * MARCH_SECONDS
	if p < MARCH_SECONDS then
		return MARCH_SPEED * p, true
	elseif p < CYCLE / 2 then
		return far, false
	elseif p < CYCLE / 2 + MARCH_SECONDS then
		return far - MARCH_SPEED * (p - CYCLE / 2), true
	end
	return 0, false
end

function Army.destroy()
	for _, unit in units do
		Regiment.destroy(unit.regiment)
	end
	table.clear(units)
	if folder then
		folder:Destroy()
		folder = nil
	end
	soldierCount = 0
end

function Army.build(newOption: Rigs.Option, total: number, now: number)
	Army.destroy()
	option = newOption
	local root = Instance.new("Folder")
	root.Name = "PerfArmy"
	root.Parent = workspace
	folder = root

	local regimentCount = REGIMENTS_PER_SIDE * 2
	local base = math.floor(total / regimentCount)
	local extra = total % regimentCount
	local n = 0
	for side = 1, 2 do
		local facing = if side == 1 then Vector3.new(0, 0, 1) else Vector3.new(0, 0, -1)
		for index = 1, REGIMENTS_PER_SIDE do
			n += 1
			local figures = base + (if n <= extra then 1 else 0)
			local width = (math.ceil((figures - 2) / 2) - 1) * 2.5
			local spacing = width + 25
			local x = (index - (REGIMENTS_PER_SIDE + 1) / 2) * spacing
			local home = Vector3.new(x, 0, -facing.Z * START_DISTANCE)
			local regiment = Regiment.new(option, figures, home, facing, looksFor(side, index), root)
			local phaseOffset = (index - 1) * 2.5 + (side - 1) * 1.25
			table.insert(units, {
				regiment = regiment,
				emitter = Vfx.new(root),
				side = side,
				index = index,
				phaseOffset = phaseOffset,
				lastPhase = (now + phaseOffset) % CYCLE,
			})
			soldierCount += figures
		end
	end
end

local function opposite(unit: Unit): Unit
	local other = if unit.side == 1 then unit.index + REGIMENTS_PER_SIDE else unit.index
	return units[other]
end

local function crossed(last: number, p: number, mark: number): boolean
	if p >= last then
		return last < mark and p >= mark
	end
	-- wrapped around the cycle
	return last < mark or p >= mark
end

function Army.update(now: number, cameraPosition: Vector3)
	table.clear(partsList)
	table.clear(cframeList)
	movingParts = 0
	local nearLeft = NEAR_BUDGET
	local swingAngle = math.sin(now * STEP_HZ * math.pi) * 0.5

	for _, unit in units do
		local p = (now + unit.phaseOffset) % CYCLE
		local advance, marching = marchAt(p)
		for _, mark in VOLLEY_AT do
			if crossed(unit.lastPhase, p, mark) then
				local reg = unit.regiment
				Vfx.volley(unit.emitter, Regiment.frontCFrame(reg), reg.width, reg.files)
				local target = opposite(unit)
				local alive = Regiment.aliveCount(target.regiment)
				if alive < target.regiment.strength * RESET_SHARE then
					Regiment.reset(target.regiment)
				else
					Regiment.kill(target.regiment, rng, math.max(1, math.floor(alive * KILL_SHARE)), now)
				end
			end
		end
		unit.lastPhase = p
		local moved
		moved, nearLeft = Regiment.update(
			unit.regiment,
			now,
			advance,
			marching,
			swingAngle,
			cameraPosition,
			nearLeft,
			partsList,
			cframeList
		)
		movingParts += moved
	end

	if #partsList > 0 then
		workspace:BulkMoveTo(partsList, cframeList, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Moving BaseParts in the last frame (the bible's counted unit, 8.2).
function Army.movingParts(): number
	return movingParts
end

function Army.soldierCount(): number
	return soldierCount
end

function Army.option(): Rigs.Option
	return option
end

-- Center of the field and the size of the army's footprint, for the camera.
function Army.extent(): number
	return START_DISTANCE
end

return Army
