--!strict
-- They only load standing still (Jeremy Dec 22: "run and shoot, run and shoot" was the best tactic).
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local TestKit = require("./lib/TestKit")

local B = Balance :: any

local function battle(): any
	return Battle.new({
		seed = 3,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 25, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 25, x = 0, z = 900, facing = math.pi },
		},
	} :: any)
end

local function run(s: any, seconds: number)
	for _ = 1, math.floor(seconds / B.tickSeconds + 0.5) do
		Battle.step(s)
	end
end

return function(t: TestKit.Kit)
	t.describe("Reloading takes a halt", function()
		t.it("the count waits on the march and goes on where it was at the halt", function()
			local s = battle()
			local r = s.regiments[1]
			r.reload = 20
			run(s, 5)
			t.expect(math.abs(r.reload - 15) < 0.25).toBe(true)
			local before = r.reload
			Battle.order(s, 1, { kind = "Move", x = 0, z = 60 } :: any)
			run(s, 4)
			t.expect(r.z > 5).toBe(true)
			t.expect(math.abs(r.reload - before) < 0.25).toBe(true)
			Battle.order(s, 1, { kind = "Halt" } :: any)
			run(s, 5)
			t.expect(r.reload < before - 4).toBe(true)
		end)
	end)
end
