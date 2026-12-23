--!strict
-- Fair by mirror (north won 34 of 48 AI matches, Dec 22): Millfield is the same from either side, so
-- the two AI generals, given the same luck, must march mirror images of each other until they meet.
-- The two horse both rode for the windmill, even to a hair; the one a hair behind (float noise of
-- the turned facings, always the south) gave it up as "the enemy's horse is nearer".
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local Rng = require("../src/shared/Sim/Rng")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local FOOT, HORSE = 3, 1

return function(t: TestKit.Kit)
	t.describe("AI v AI on Millfield", function()
		t.it("both sides march mirror images of each other until they meet", function()
			local specs = {}
			for side = 1, 2 do
				for k = 1, FOOT + HORSE do
					local at = (Millfield.STARTS :: any)[side][k]
					local horse = k > FOOT
					table.insert(specs, {
						id = (k - 1) * 2 + side,
						side = side,
						role = if horse then "Cavalry" else "Line",
						strength = if horse then 30 else 40,
						x = at.x,
						z = at.z,
						facing = at.facing,
					})
				end
			end
			local s = Battle.new({
				seed = 1,
				balance = Balance,
				regiments = specs,
				statTiers = StatTiers,
				grid = Millfield.grid(),
				obstacles = Millfield.obstacles(),
				camps = Millfield.CAMPS :: any,
				hold = Objectives.new(Millfield.NODES :: any, TakeAndHold :: any),
			} :: any)
			local planners = { AIPlanner.new(1, 1), AIPlanner.new(2, 1) }
			for _, p in planners do
				p.rng = Rng.new(12345) -- the same luck
			end
			s.ai = AIPlanner.hook(planners)
			local worst, at = 0, ""
			for _ = 1, 400 do -- 40 s: the horse used to part at 32
				Battle.step(s)
				for k = 1, FOOT + HORSE do
					local a = Battle.regiment(s, (k - 1) * 2 + 1) :: any
					local b = Battle.regiment(s, (k - 1) * 2 + 2) :: any
					local off = math.sqrt((a.x - b.x) ^ 2 + (a.z + b.z) ^ 2)
					if off > worst then
						worst, at = off, `{a.role} {k} at {s.time} s`
					end
				end
			end
			if worst >= 1 then
				error(`out of mirror by {worst} studs ({at})`)
			end
		end)
	end)
end
