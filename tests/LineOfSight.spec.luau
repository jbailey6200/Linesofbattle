--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local LineOfSight = require("../src/shared/Sim/LineOfSight")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- 400 × 400 studs, x -200..200, z -100..300, flat unless shaped.
local function flat(): Grid.Grid
	return Grid.new(40, 40, 10, -200, -100)
end

-- A ridge along x: ground rises to `top` at z = 100 and falls away to 0 at z = 60 and z = 140.
local function ridge(top: number): Grid.Grid
	local g = flat()
	Grid.setHeights(g, function(_x: number, z: number): number
		return math.max(0, top * (1 - math.abs(z - 100) / 40))
	end)
	return g
end

local function los(g: Grid.Grid, az: number, bz: number): string
	return LineOfSight.check(g, 0, az, 5, 0, bz, 5, B)
end

return function(t: TestKit.Kit)
	t.describe("Grid", function()
		t.it("reads heights with bilinear interpolation", function()
			local g = flat()
			Grid.setCorner(g, 20, 10, 10) -- corner at x = 0, z = 0
			t.expect(Grid.heightAt(g, 0, 0)).toBeNear(10)
			t.expect(Grid.heightAt(g, 5, 0)).toBeNear(5)
			t.expect(Grid.heightAt(g, 5, 5)).toBeNear(2.5)
		end)
	end)

	t.describe("LineOfSight", function()
		t.it("is clear over flat ground", function()
			t.expect(los(flat(), 0, 150)).toBe("clear")
		end)

		t.it("is blocked by a crest between the lines", function()
			t.expect(los(ridge(12), 0, 115)).toBe("blocked")
		end)

		t.it("is partial when the line clears the ground by less than 2 studs", function()
			-- A 4-stud rise halfway: the sight line at 5 studs clears it by about 1.
			local g = flat()
			Grid.setHeights(g, function(_x: number, z: number): number
				return math.max(0, 4 - math.abs(z - 80) / 2)
			end)
			t.expect(los(g, 0, 150)).toBe("partial")
		end)

		t.it("is blocked by a building cell, or by more than 40 studs of woods", function()
			local g = flat()
			Grid.setCell(g, 20, 17, "building") -- x 0..10, z 70..80
			t.expect(LineOfSight.check(g, 5, 0, 5, 5, 150, 5, B)).toBe("blocked")
			local w = flat()
			for j = 15, 19 do -- z 50..100: 50 studs of woods
				Grid.setCell(w, 20, j, "wood")
			end
			t.expect(LineOfSight.check(w, 5, 0, 5, 5, 150, 5, B)).toBe("blocked")
			local thin = flat()
			for j = 15, 17 do -- 30 studs
				Grid.setCell(thin, 20, j, "wood")
			end
			t.expect(LineOfSight.check(thin, 5, 0, 5, 5, 150, 5, B)).toBe("clear")
		end)

		t.it("is blocked by a friendly regiment's footprint", function()
			local box = { cx = 0, cz = 60, halfWidth = 50, halfDepth = 3, facing = 0 }
			t.expect(LineOfSight.check(nil, 0, 0, 5, 0, 150, 5, B, { box })).toBe("blocked")
			t.expect(LineOfSight.check(nil, 80, 0, 5, 80, 150, 5, B, { box })).toBe("clear")
		end)

		t.it("a line 15 studs behind a crest takes 0 musket hits from a line below; on the crest it is hit", function()
			local function deaths(targetZ: number): number
				local state = Battle.new({
					seed = 1,
					balance = B,
					grid = ridge(12),
					regiments = {
						{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
						-- Facing the shooter (toward -z); its front at targetZ.
						{ id = 2, side = 2, strength = 80, x = 0, z = targetZ, facing = math.pi },
					},
				})
				Battle.order(state, 2, { kind = "FireMode", holdFire = true })
				Battle.order(state, 1, { kind = "FireNow" })
				local n = 0
				for _ = 1, 600 do
					for _, e in Battle.step(state) do
						if e.kind == "Death" then
							n += 1
						end
					end
				end
				return n
			end
			t.expect(deaths(115)).toBe(0)
			t.expect(deaths(100)).toBeGreaterThan(0)
		end)
	end)
end
