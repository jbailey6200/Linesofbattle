--!strict
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

-- Reference values from the mulberry32 reference (JavaScript Math.imul version).
local REFERENCE: { { seed: number, values: { number } } } = {
	{ seed = 0, values = { 1144304738, 1416247, 958946056, 627933444, 2007157716 } },
	{ seed = 1, values = { 2693262067, 11749833, 2265367787, 4213581821, 4159151403 } },
	{ seed = 1234, values = { 314799534, 3021131492, 3877737075, 4168477787, 175938938 } },
	{ seed = 4294967295, values = { 3850105811, 813802916, 3073704848, 4054706436, 3630262831 } },
}

return function(t: TestKit.Kit)
	t.describe("Rng", function()
		t.it("matches the mulberry32 reference stream", function()
			for _, case in REFERENCE do
				local rng = Rng.new(case.seed)
				for _, expected in case.values do
					t.expect(rng:nextU32()).toBe(expected)
				end
			end
		end)

		t.it("gives the same sequence for the same seed", function()
			local a, b = Rng.new(42), Rng.new(42)
			for _ = 1, 1000 do
				t.expect(a:next()).toBe(b:next())
			end
		end)

		t.it("gives different sequences for different seeds", function()
			local a, b = Rng.new(1), Rng.new(2)
			local same = 0
			for _ = 1, 100 do
				if a:nextU32() == b:nextU32() then
					same += 1
				end
			end
			t.expect(same).toBeLessThan(2)
		end)

		t.it("keeps next() in [0, 1) with a mean near 0.5", function()
			local rng = Rng.new(7)
			local sum = 0
			local n = 100000
			for _ = 1, n do
				local v = rng:next()
				assert(v >= 0 and v < 1, `out of range: {v}`)
				sum += v
			end
			t.expect(sum / n).toBeNear(0.5, 0.01)
		end)

		t.it("keeps int(min, max) inclusive and covers every value", function()
			local rng = Rng.new(99)
			local counts = table.create(6, 0)
			for _ = 1, 60000 do
				local v = rng:int(1, 6)
				assert(v >= 1 and v <= 6 and math.floor(v) == v, `bad int: {v}`)
				counts[v] += 1
			end
			for face = 1, 6 do
				t.expect(counts[face]).toBeNear(10000, 500)
			end
		end)

		t.it("hits chance(p) at about p", function()
			local rng = Rng.new(2026)
			local hits = 0
			for _ = 1, 100000 do
				if rng:chance(0.3) then
					hits += 1
				end
			end
			t.expect(hits / 100000).toBeNear(0.3, 0.01)
			t.expect(Rng.new(1):chance(0)).toBe(false)
			t.expect(Rng.new(1):chance(1)).toBe(true)
		end)

		t.it("saves and restores its state", function()
			local rng = Rng.new(5)
			rng:next()
			local saved = rng:getState()
			local copy = rng:clone()
			local first = rng:next()
			t.expect(copy:next()).toBe(first)
			rng:setState(saved)
			t.expect(rng:next()).toBe(first)
		end)

		t.it("rejects bad arguments", function()
			t.expect(function()
				Rng.new(0 / 0)
			end).toThrow()
			t.expect(function()
				Rng.new(1):int(5, 1)
			end).toThrow()
			t.expect(function()
				Rng.new(1):int(1.5, 3)
			end).toThrow()
		end)
	end)
end
