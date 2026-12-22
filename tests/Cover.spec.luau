--!strict
local Cover = require("../src/shared/Sim/Cover")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- A grid with a row of linear cover across x at cell row j = 10 (z 0..10), outward toward +z.
local function withRow(kind: Grid.CoverType, fromI: number?, toI: number?): Grid.Grid
	local g = Grid.new(40, 40, 10, -200, -100)
	for i = fromI or 0, toI or 39 do
		Grid.setCell(g, i, 10, nil, kind, 0)
	end
	return g
end

-- A line facing +z with its front just behind the cover line (cell centers at z = 5).
local function regimentAt(z: number)
	return Fixtures.regiment(1, 1, 0, z, 0)
end

local function coverOf(g: Grid.Grid, r: any, ax: number, az: number): (number, number)
	return Cover.forRegiment(g, RegimentSim.worldPositions(r), r.startingStrength, ax, az, B)
end

return function(t: TestKit.Kit)
	t.describe("Cover", function()
		t.it("a wall in front gives ×0.5; the same wall seen from behind gives ×1.0", function()
			local g = withRow("wall")
			local r = regimentAt(9) -- R7: ranks 4 apart; all three ranks (z 9, 5, 1) stand in the cover row
			t.expect((coverOf(g, r, 0, 150))).toBeNear(0.5)
			t.expect((coverOf(g, r, 0, -150))).toBeNear(1.0)
		end)

		t.it("a hedge gives ×0.75 within ±70° of its outward direction only", function()
			local g = withRow("hedge")
			local r = regimentAt(9) -- R7: ranks 4 apart; all three ranks (z 9, 5, 1) stand in the cover row
			t.expect((coverOf(g, r, 100, 150))).toBeNear(0.75) -- 34° off
			t.expect((coverOf(g, r, 300, 30))).toBeNear(1.0) -- about 84° off
		end)

		t.it("woods cover in every direction", function()
			local g = Grid.new(40, 40, 10, -200, -100)
			for j = 9, 10 do
				for i = 0, 39 do
					Grid.setCell(g, i, j, "wood", "woods")
				end
			end
			local r = regimentAt(9) -- R7: ranks 4 apart; all three ranks (z 9, 5, 1) stand in the cover row
			t.expect((coverOf(g, r, 0, 150))).toBeNear(0.6)
			t.expect((coverOf(g, r, 0, -150))).toBeNear(0.6)
		end)

		t.it(
			"a regiment half behind a wall gets half the benefit, and fire costs morale ×0.7 once half are covered",
			function()
				local g = withRow("wall", 0, 19) -- x -200..0 only
				local r = regimentAt(9) -- R7: ranks 4 apart; all three ranks (z 9, 5, 1) stand in the cover row
				local cover, share = coverOf(g, r, 0, 150)
				t.expect(cover).toBeNear(0.75, 0.02)
				t.expect(share).toBeNear(0.5, 0.02)
				t.expect(Cover.moraleMult(0.5, B)).toBe(0.7)
				t.expect(Cover.moraleMult(0.4, B)).toBe(1)
			end
		)

		t.it("snaps a move within 15 studs of a hedge to 2 studs behind it, facing outward", function()
			local g = withRow("hedge")
			local x, z, f = Cover.snap(g, 12, -4, math.rad(20), B)
			t.expect(x).toBeNear(12)
			t.expect(z).toBeNear(3) -- hedge line through cell centers at z = 5, front 2 studs behind
			t.expect(f).toBeNear(0)
		end)

		t.it("does not snap with a facing more than 45° off, or more than 15 studs away", function()
			local g = withRow("hedge")
			local x, z, f = Cover.snap(g, 12, -4, math.rad(60), B)
			t.expect(z).toBe(-4)
			t.expect(f).toBeNear(math.rad(60))
			local _, z2 = Cover.snap(g, 12, -20, 0, B)
			t.expect(z2).toBe(-20)
			t.expect(x).toBe(12)
		end)
	end)
end
