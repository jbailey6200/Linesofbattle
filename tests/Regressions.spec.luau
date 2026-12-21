--!strict
-- Regressions from the Dec 21 code audit (tools/audit-dec21 on branch audit-dec21): one spec per fix.
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function battle(specs: { any }, seed: number?): any
	return Battle.new({ seed = seed or 1, balance = B, regiments = specs })
end

local function cavalry(id: number, side: number, x: number, z: number, facing: number): any
	return { id = id, side = side, role = "Cavalry", strength = 30, x = x, z = z, facing = facing }
end

local function line(id: number, side: number, x: number, z: number, facing: number): any
	return { id = id, side = side, strength = 80, x = x, z = z, facing = facing }
end

-- Steps `ticks` ticks, calling `each(i, state)` before each one; returns charge events by kind.
local function run(state: any, ticks: number, each: ((number, any) -> ())?): { [string]: number }
	local seen: { [string]: number } = {}
	for i = 1, ticks do
		if each then
			each(i, state)
		end
		for _, e in Battle.step(state) do
			if e.kind == "Charge" then
				seen[e.what] = (seen[e.what] or 0) + 1
			end
		end
	end
	return seen
end

return function(t: TestKit.Kit)
	t.describe("Audit fixes, Dec 21", function()
		t.it("1. repeated charge orders don't re-run the impact or the run limit", function()
			local once, spammed = 0, 0
			for seed = 1, 10 do
				for _, spam in { false, true } do
					local s = battle({ cavalry(1, 1, -112, -2, math.pi / 2), line(2, 2, 0, 0, 0) }, seed)
					s.regiments[2].holdFire = true
					Battle.order(s, 1, { kind = "Charge", targetId = 2 })
					local seen = run(s, 90, function(i: number, st: any)
						if spam and i % 3 == 0 then
							Battle.order(st, 1, { kind = "Charge", targetId = 2 })
						end
					end)
					t.expect(seen.impact).toBe(1)
					local lost = 80 - s.regiments[2].strength
					if spam then
						spammed += lost
					else
						once += lost
					end
				end
			end
			t.expect(spammed).toBe(once)
		end)

		t.it("1. a charge that misses ends after the run limit even when the order is repeated", function()
			local s = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 110, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local charging = 0
			run(s, 300, function(i: number, st: any)
				if i % 10 == 0 then
					Battle.order(st, 1, { kind = "Charge", targetId = 2 })
				end
				-- keep the target running away so the charge never connects
				st.regiments[2].z += 3
				if st.regiments[1].charge ~= nil then
					charging += 1
				end
			end)
			-- At most a 4 s run per 10 s cooldown over 30 s: 3 runs, about 12 s.
			t.expect(charging * B.tickSeconds).toBeLessThan(13)
		end)
		t.it("2. a charger that breaks on the way drops its charge and never lands it", function()
			local s = battle({ cavalry(1, 1, 0, 0, 0), line(2, 2, 0, 60, math.pi) })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			run(s, 12)
			t.expect(s.regiments[1].charge ~= nil).toBe(true)
			s.regiments[1].morale = 10
			local seen = run(s, 40)
			t.expect(s.regiments[1].moraleState).toBe("Broken")
			t.expect(s.regiments[1].charge).toBe(nil)
			t.expect(seen.impact).toBe(nil)
			t.expect(s.regiments[2].strength).toBe(80)
		end)
	end)
end
