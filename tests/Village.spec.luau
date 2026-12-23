--!strict
-- Through a village (Dec 23 Studio watch): foot that forms column for a gap between houses stays in
-- column through the whole built-up stretch and opens into line once, beyond it; a column halted on
-- the way and sent on again a moment later stays a column; and a march round a house goes round it
-- once, not in a loop.
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- 400 x 400 studs (x, z from -200 to 200), 10-stud cells. A street 20 studs wide along x -10..10
-- with a house each side of it at z -20..-10, 30..40 and 80..90: three gaps, 40 studs of open
-- street between them.
local function village(): Grid.Grid
	local g = Grid.new(40, 40, 10, -200, -200)
	for _, j in { 18, 23, 28 } do
		for _, i in { 16, 17, 18, 21, 22, 23 } do
			Grid.setCell(g, i, j, "building")
		end
	end
	return g
end

local function march(balance: any): ({ string }, { [number]: string }, number, any)
	local state = Battle.new({
		seed = 1,
		balance = balance,
		grid = village(),
		regiments = { { id = 1, side = 1, strength = 80, x = 0, z = -150, facing = 0 } },
	})
	Battle.order(state, 1, { kind = "Move", x = 0, z = 180 })
	local r = Battle.regiment(state, 1) :: any
	local formations: { string } = {}
	local inGap: { [number]: string } = {} -- the formation in each gap (by house row)
	local openedAt = math.huge
	for _ = 1, 1500 do
		for _, e in Battle.step(state) do
			if e.kind == "Formation" then
				table.insert(formations, `{e.formation}{if e.auto then " (auto)" else ""}`)
				if e.formation == "Line" then
					openedAt = r.z
				end
			end
		end
		for k, z in { -15, 35, 85 } do
			if math.abs(r.z - z) < 3 then
				inGap[k] = inGap[k] or r.formation
			end
		end
	end
	return formations, inGap, openedAt, r
end

return function(t: TestKit.Kit)
	t.describe("Marching through a village", function()
		t.it("forms column at the first gap and holds it through the whole built-up stretch", function()
			local formations, inGap = march(B)
			t.expect(inGap[1]).toBe("Column")
			t.expect(inGap[2]).toBe("Column")
			t.expect(inGap[3]).toBe("Column")
			t.expect(formations[1]).toBe("Column (auto)")
		end)

		t.it("opens into line once, beyond the last house, and arrives in line", function()
			local formations, _, openedAt, r = march(B)
			t.expect(#formations).toBe(2)
			t.expect(formations[2]).toBe("Line")
			t.expect(openedAt).toBeGreaterThan(90)
			t.expect(r.formation).toBe("Line")
			t.expect(r.z).toBeNear(180, 0.5)
		end)

		t.it("without the look along the way it would flick line and column between the houses", function()
			-- (So the street really does have room to open between houses: the specs above test something.)
			local formations = march(Fixtures.balanceWith({ paths = { stretchAhead = 0 } }))
			t.expect(#formations).toBeGreaterThan(2)
		end)
	end)

	t.describe("A halted auto-column", function()
		local function halted(wait: number): (any, any)
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = village(),
				regiments = { { id = 1, side = 1, strength = 80, x = 0, z = -150, facing = 0 } },
			})
			Battle.order(state, 1, { kind = "Move", x = 0, z = 180 })
			local r = Battle.regiment(state, 1) :: any
			while r.z < -20 do
				Battle.step(state)
			end
			t.expect(r.autoColumn).toBe(true)
			Battle.order(state, 1, { kind = "Halt" })
			for _ = 1, math.round(wait / B.tickSeconds) do
				Battle.step(state)
			end
			return state, r
		end

		t.it("sent on within autoColumnStand seconds, goes on in column (no line and column again)", function()
			local state, r = halted(B.paths.autoColumnStand - 1.5)
			t.expect(r.formation).toBe("Column")
			Battle.order(state, 1, { kind = "Move", x = 0, z = 180 })
			local changes = 0
			for _ = 1, 30 do
				for _, e in Battle.step(state) do
					changes += if e.kind == "Formation" then 1 else 0
				end
			end
			t.expect(changes).toBe(0)
			t.expect(r.formation).toBe("Column")
		end)

		t.it("left standing, opens into line where it is", function()
			local _, r = halted(B.paths.autoColumnStand + 0.5)
			t.expect(r.formation).toBe("Line")
			t.expect(r.autoColumn).toBe(false)
		end)
	end)

	t.describe("A march round a house", function()
		t.it("goes round it once to the spot behind it: no loop", function()
			-- One house 60 x 30 studs (x -30..30, z 0..30); the spot is just behind it.
			local g = Grid.new(40, 40, 10, -200, -200)
			for j = 20, 22 do
				for i = 17, 22 do
					Grid.setCell(g, i, j, "building")
				end
			end
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = g,
				regiments = { { id = 1, side = 1, strength = 80, x = 0, z = -80, facing = 0 } },
			})
			Battle.order(state, 1, { kind = "Move", x = 0, z = 60, facing = 0 })
			local r = Battle.regiment(state, 1) :: any
			local turned, last = 0, r.facing
			local changes = 0
			for _ = 1, 900 do
				for _, e in Battle.step(state) do
					changes += if e.kind == "Formation" then 1 else 0
				end
				turned += math.abs(RegimentSim.angleDiff(r.facing, last))
				last = r.facing
			end
			t.expect(r.move).toBe(nil)
			t.expect(RegimentSim.distance(r.x, r.z, 0, 60)).toBeLessThan(1)
			t.expect(math.deg(turned)).toBeLessThan(270)
			t.expect(changes).toBeLessThan(3) -- into column and out once at most
			t.expect(r.formation).toBe("Line")
		end)
	end)
end
