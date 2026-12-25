--!strict
-- Dec 24 (Jeremy): "some shoot through buildings. They just shouldn't shoot at all if the building is
-- in between them and opponent." Per man: a man with a building between him and every mark in his
-- cone holds; a ball that strays into a wall stops there.
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local Fire = require("../src/shared/Sim/Fire")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

-- A 400-stud square of 10-stud cells round the origin, a house from x1 to x2 at z 50 to 70.
local function field(x1: number?, x2: number?): Grid.Grid
	local g = Grid.new(40, 40, 10, -200, -200)
	if x1 and x2 then
		for i = 0, 39 do
			local x = -200 + i * 10 + 5
			if x >= x1 and x <= x2 then
				for j = 25, 26 do
					Grid.setCell(g, i, j, "building", "building")
				end
			end
		end
	end
	return g
end

-- Mean shooters, men held by walls and hits of an 80-man line's volleys at a line 120 studs off.
local function volleys(g: Grid.Grid): (number, number, number)
	local s, w, h = 0, 0, 0
	for seed = 1, 40 do
		local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
		local target = Fixtures.regiment(2, 2, 0, 120, math.pi)
		local r = Combat.volley(shooter, target, Rng.new(seed), B, { grid = g })
		s += r.shooters + r.misfires -- (every man who pulled his trigger)
		w += r.walled
		h += r.hits
	end
	return s / 40, w / 40, h / 40
end

return function(t: TestKit.Kit)
	t.describe("Buildings (Dec 24)", function()
		t.it("no house: everyone fires as without a map", function()
			local s, w = volleys(field())
			t.expect(w).toBe(0)
			t.expect(s).toBe(78)
		end)

		t.it("a house before half the line: that half holds (bar a few who see past its end)", function()
			local s, w, h = volleys(field(0, 200))
			local _, _, open = volleys(field())
			t.expect(w > 20).toBe(true)
			t.expect(s < 60 and s > 30).toBe(true)
			t.expect(h < open).toBe(true)
		end)

		t.it("a house before all of it: nobody fires, no volley, no reload spent", function()
			local s, w, h = volleys(field(-200, 200))
			t.expect(s).toBe(0)
			t.expect(w).toBe(78)
			t.expect(h).toBe(0)
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = field(-200, 200),
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 120, facing = math.pi },
				},
			} :: any)
			local fired = 0
			for _ = 1, 100 do
				for _, e in Battle.step(state) do
					if e.kind == "Volley" then
						fired += 1
					end
				end
			end
			t.expect(fired).toBe(0)
			t.expect(state.regiments[1].reload <= 1).toBe(true)
			-- Nor can any of its men reach (a bot would move until half can).
			t.expect(Fire.reachShare(state, state.regiments[1], state.regiments[2])).toBe(0)
		end)
	end)
end
