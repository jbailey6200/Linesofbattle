--!strict
-- Item 22: offset ranks. Every firing man's line straight ahead clears his friends by Combat.LANE,
-- only the first two ranks fire, at every regiment size, several widths, and after losses.
local Arcs = require("../src/shared/Sim/Arcs")
local Combat = require("../src/shared/Sim/Combat")
local Fixtures = require("./lib/Fixtures")
local Formations = require("../src/shared/Sim/Formations")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- The nearest a friend comes to a firing man's line straight ahead (within LANE_AHEAD studs).
local function closest(r: any): (number, number)
	local layout = RegimentSim.layout(r)
	local positions = RegimentSim.worldPositions(r)
	local fx, fz = RegimentSim.forward(r.facing)
	local worst, deepest = math.huge, 0
	for _, slot in Arcs.firingSlots(r, B) do
		local p = positions[slot]
		deepest = math.max(deepest, layout[slot].z)
		for other, f in positions do
			if other ~= slot then
				local vx, vz = f.x - p.x, f.z - p.z
				local t = vx * fx + vz * fz
				if t > 0.3 and t < Combat.LANE_AHEAD then
					local lx, lz = vx - fx * t, vz - fz * t
					worst = math.min(worst, math.sqrt(lx * lx + lz * lz))
				end
			end
		end
	end
	return worst, deepest
end

return function(t: TestKit.Kit)
	t.describe("Offset ranks (item 22)", function()
		for _, size in { 25, 40, 60, 80 } do
			t.it(`{size} men: every firing lane is clear of friends, at several widths and after losses`, function()
				for _, files in { math.ceil(size / 2), math.ceil(size / 3), math.ceil(size / 4) } do
					local r = Fixtures.regiment(1, 1, 0, 0, 0, { strength = size })
					r.files = files
					r.ranks = math.ceil(size / files)
					local worst, deepest = closest(r)
					t.expect(worst >= Combat.LANE).toBe(true)
					-- Only the first two ranks fire.
					t.expect(deepest < 2 * Formations.RANK_SPACING - 0.01).toBe(true)
					-- Losses: the block re-forms and keeps its stagger.
					local rng = Rng.new(size + files)
					for _ = 1, math.floor(size / 3) do
						local i = rng:int(1, size)
						if r.alive[i] then
							r.alive[i] = false
							r.strength -= 1
						end
					end
					worst = closest(r)
					t.expect(worst >= Combat.LANE).toBe(true)
				end
			end)
		end
	end)
end
