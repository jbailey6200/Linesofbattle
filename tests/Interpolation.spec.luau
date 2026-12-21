--!strict
local Interpolation = require("../src/shared/Net/Interpolation")
local TestKit = require("./lib/TestKit")

local function snap(t: number, x: number, facing: number?): any
	return {
		battleId = 1,
		tick = math.round(t * 10),
		serverTime = t,
		tickets1 = 255,
		tickets2 = 255,
		regiments = {
			{
				id = 1,
				x = x,
				z = 0,
				facing = facing or 0,
				formation = 1,
				moraleState = 1,
				strength = 80,
				morale = 100,
				orderKind = 0,
				flags = 0,
				reloadPhase = 255,
				speed = 8,
				targetId = 0,
			},
		},
	}
end

return function(t: TestKit.Kit)
	t.describe("Interpolation", function()
		local history = { snap(1.0, 100), snap(1.1, 100.8), snap(1.2, 101.6) }

		t.it("blends between the two snapshots around the render time", function()
			local p = Interpolation.sample(history, 1.15) :: any
			t.expect(p[1].x).toBeNear(101.2, 1e-6)
			-- Everything the HUD reads comes through (the regiment card needs morale and reload).
			for _, key in { "strength", "morale", "moraleState", "flags", "reloadPhase", "formation", "targetId" } do
				assert(p[1][key] ~= nil, `pose has no {key}`)
			end
		end)

		t.it("extrapolates past the newest snapshot along the last velocity, at most 300 ms", function()
			local p = Interpolation.sample(history, 1.3) :: any
			t.expect(p[1].x).toBeNear(102.4, 1e-6)
			local capped = Interpolation.sample(history, 2.0) :: any
			t.expect(capped[1].x).toBeNear(101.6 + 8 * 0.3, 1e-6)
		end)

		t.it("holds the oldest pose before the first snapshot, and returns nil with no snapshots", function()
			local p = Interpolation.sample(history, 0.5) :: any
			t.expect(p[1].x).toBe(100)
			t.expect(Interpolation.sample({}, 1)).toBe(nil)
		end)

		t.it("turns the short way round when facing wraps past a full turn", function()
			local h = { snap(1.0, 0, 2 * math.pi - 0.1), snap(1.1, 0, 0.1) }
			local p = Interpolation.sample(h, 1.05) :: any
			local f = p[1].facing % (2 * math.pi)
			t.expect(math.min(f, 2 * math.pi - f)).toBeNear(0, 1e-6)
		end)
	end)
end
