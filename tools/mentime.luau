--!strict
--[[
	mentime (stage 2 item 11): what the per-man walk (Sim/Men) costs the server.
	  lune run tools/mentime [ticks = 600]
	16 regiments, 8 a side, two lines 120 studs apart among two dozen trees, that march at each other and fight under the
	real Balance and AI, at 25, 40, 60 and 80 men each. Prints the mean and worst Battle.step time
	with the men off and on.
]]

local process = require("@lune/process")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Men = require("../src/shared/Sim/Men")

local TICKS = tonumber(process.args[1]) or 600

-- Two dozen trees scattered over the ground between and around the lines.
local TREES = {}
for i = 0, 23 do
	table.insert(TREES, { x = (i % 8 - 3.5) * 90 + (i * 37) % 23, z = -20 + (i // 8) * 70 + (i * 17) % 11, r = 1.2 })
end

local function regiments(size: number): { any }
	local out = {}
	for i = 1, 8 do
		local x = (i - 4.5) * 90
		table.insert(out, { id = i, side = 1, strength = size, x = x, z = 0, facing = 0 })
		table.insert(out, { id = 8 + i, side = 2, strength = size, x = x, z = 120, facing = math.pi })
	end
	return out
end

local function time(size: number, men: boolean): (number, number, number)
	Men.enabled = men
	local planners = { AIPlanner.new(1, 7), AIPlanner.new(2, 7) }
	local s = Battle.new({
		seed = 7,
		balance = Balance :: any,
		regiments = regiments(size),
		ai = AIPlanner.hook(planners),
		obstacles = TREES, -- men walk round them (Steer)
	})
	local total, worst = 0, 0
	for _ = 1, TICKS do
		local t0 = os.clock()
		Battle.step(s)
		local dt = os.clock() - t0
		total += dt
		worst = math.max(worst, dt)
	end
	local drift = 0
	if men then
		local n = 0
		for _, r in s.regiments do
			local mean = Men.drift(r)
			drift += mean
			n += 1
		end
		drift /= math.max(n, 1)
	end
	return total / TICKS * 1000, worst * 1000, drift
end

print(`16 regiments (8 v 8), {TICKS} ticks of 0.1 s each, Battle.step time in ms`)
print("men each | off mean | off worst | on mean | on worst | added | mean man-to-spot (studs)")
for _, size in { 25, 40, 60, 80 } do
	local offMean, offWorst = time(size, false)
	local onMean, onWorst, drift = time(size, true)
	print(
		string.format(
			"%8d | %8.3f | %9.3f | %7.3f | %8.3f | %5.3f | %.2f",
			size,
			offMean,
			offWorst,
			onMean,
			onWorst,
			onMean - offMean,
			drift
		)
	)
end
Men.enabled = true
