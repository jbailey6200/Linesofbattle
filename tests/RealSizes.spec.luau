--!strict
-- Dec 24: the unit types at the sizes they march out with (Catalog.UNITS: line 40, light 20, horse 20).
-- A few seeds each, so the bands are wide; tools/duel and tools/spacingtest give the real numbers.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Catalog = require("../src/shared/Config/Catalog")
local Formations = require("../src/shared/Sim/Formations")
local StatTiers = require("../src/shared/Config/StatTiers")
local TestKit = require("./lib/TestKit")

local SEEDS = 10

local function spec(id: number, role: string, x: number, z: number, facing: number): any
	return { id = id, side = id, role = role, strength = Catalog.UNITS[role].men, x = x, z = z, facing = facing }
end

-- Side 1's wins of SEEDS: a wipe-out, else the smaller share of its men lost after `seconds`.
local function wins(a: any, b: any, seconds: number, prepare: (s: any, seed: number) -> ()): number
	local n = 0
	for seed = 1, SEEDS do
		local s: any = Battle.new({
			seed = seed,
			balance = Balance :: any,
			statTiers = StatTiers,
			regiments = { table.clone(a), table.clone(b) },
		} :: any)
		s.regiments[2].holdFacing = true
		prepare(s, seed)
		local r1, r2 = s.regiments[1], s.regiments[2]
		while s.time < seconds and r1.strength > 0 and r2.strength > 0 do
			Battle.step(s)
		end
		if r1.strength / r1.startingStrength > r2.strength / r2.startingStrength then
			n += 1
		end
	end
	return n
end

local function charge(s: any)
	Battle.order(s, 1, { kind = "Charge", targetId = 2 })
end

return function(t: TestKit.Kit)
	t.describe("Unit types at their real sizes", function()
		t.it("horse on a line's flank mostly wins, on its front seldom, on a square never, on light always", function()
			local flank = wins(spec(1, "Cavalry", -150, -5, math.pi / 2), spec(2, "Line", 0, 0, 0), 60, charge)
			local front = wins(spec(1, "Cavalry", 0, 0, 0), spec(2, "Line", 0, 100, math.pi), 60, charge)
			local square = wins(spec(1, "Cavalry", 0, 0, 0), spec(2, "Line", 0, 100, math.pi), 40, function(s: any)
				s.regiments[2].formation = "Square"
				s.regiments[2].files = Formations.defaultFiles("Square", 40)
				charge(s)
			end)
			local light = wins(spec(1, "Cavalry", 0, 0, 0), spec(2, "Light", 0, 100, math.pi), 60, charge)
			t.expect(flank >= 7).toBe(true)
			t.expect(front <= 4).toBe(true)
			t.expect(square).toBe(0)
			t.expect(light).toBe(SEEDS)
		end)

		t.it("light beats a line at 160 studs, loses to it at 100, and falls to a charge", function()
			local function stand() end
			t.expect(wins(spec(1, "Light", 0, 0, 0), spec(2, "Line", 0, 160, math.pi), 90, stand)).toBe(SEEDS)
			local close = wins(spec(1, "Light", 0, 0, 0), spec(2, "Line", 0, 100, math.pi), 180, stand)
			-- (The real Baker, Dec 25: it hits less often a minute than the tuned rifle did and has the range instead.)
			t.expect(close <= 4).toBe(true)
			t.expect(wins(spec(1, "Line", 0, 0, 0), spec(2, "Light", 0, 100, math.pi), 60, charge)).toBe(SEEDS)
		end)
	end)

	t.describe("Open order", function()
		t.it("the most a drag can order no longer wins every fire fight", function()
			-- Side 1's wins when it is the open one, less its wins when the other is: 10 at the old 2.5.
			local function sideWins(openSide: number): number
				return wins(spec(1, "Line", 0, 0, 0), spec(2, "Line", 0, 120, math.pi), 400, function(s: any)
					s.regiments[openSide].spacing = Formations.MAX_SPACING
				end)
			end
			local open = sideWins(1) - sideWins(2)
			t.expect(open <= 7).toBe(true)
			t.expect(Formations.MAX_SPACING <= 1.2).toBe(true)
		end)
	end)
end
