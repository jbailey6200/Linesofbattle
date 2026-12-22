--!strict
local HorseFall = require("../src/client/Render/Anim/HorseFall")
local TestKit = require("./lib/TestKit")

local UP, HALF = 2.6, 0.8

return function(t: TestKit.Kit)
	t.describe("A shot horse (Dec 22)", function()
		t.it("goes down smoothly onto its side, sliding on from a gallop and dropping where it stood", function()
			for _, speed in { 0, 8, 28 } do
				local last = HorseFall.at(0, speed, UP, HALF)
				t.expect(math.abs(last.height - UP) < 1e-6 and last.roll == 0 and last.ahead == 0).toBe(true)
				for k = 1, 120 do
					local p = HorseFall.at(k / 60, speed, UP, HALF)
					t.expect(p.ahead >= last.ahead - 1e-9 and p.ahead - last.ahead <= 28 / 60 + 1e-6).toBe(true)
					t.expect(p.roll >= last.roll - 1e-9 and p.roll - last.roll < 0.08).toBe(true)
					t.expect(p.height <= last.height + 1e-9 and last.height - p.height < 0.12).toBe(true)
					last = p
				end
				t.expect(math.abs(last.height - HALF) < 1e-6).toBe(true)
				t.expect(math.abs(last.pitch) < 1e-6 and last.legs == 0).toBe(true)
				t.expect(last.roll).toBe(HorseFall.ROLL)
			end
			t.expect(HorseFall.at(2, 0, UP, HALF).ahead).toBe(0)
			t.expect(HorseFall.at(2, 28, UP, HALF).ahead > 8).toBe(true)
		end)

		t.it("lies as long as the men's bodies, then sinks away", function()
			t.expect(HorseFall.at(HorseFall.LIE, 0, UP, HALF).gone).toBe(false)
			t.expect(HorseFall.at(HorseFall.LIE + HorseFall.SINK, 0, UP, HALF).gone).toBe(true)
		end)
	end)
end
