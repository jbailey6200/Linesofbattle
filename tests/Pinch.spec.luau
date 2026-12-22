--!strict
local Pinch = require("../src/client/Input/Pinch")
local TestKit = require("./lib/TestKit")

-- Feeds a gesture's scale values; returns the product of the multipliers.
local function run(scales: { number }): number
	local g = Pinch.begin()
	local total = 1
	for _, s in scales do
		total *= Pinch.update(g, s)
	end
	return total
end

return function(t: TestKit.Kit)
	t.describe("Pinch (item 20)", function()
		t.it("a slow pinch in 200 tiny steps zooms by the whole gesture (the old 2%-per-event never did)", function()
			local scales = {}
			for k = 1, 200 do
				table.insert(scales, 1 - 0.5 * k / 200) -- fingers together: half the spread
			end
			t.expect(run(scales)).toBeNear(2, 1e-9) -- camera twice as far
		end)

		t.it("a fast pinch in 3 big steps gives the same", function()
			t.expect(run({ 0.8, 0.6, 0.5 })).toBeNear(2, 1e-9)
		end)

		t.it("spreading the fingers zooms in", function()
			local scales = {}
			for k = 1, 50 do
				table.insert(scales, 1 + k / 50) -- twice the spread
			end
			t.expect(run(scales)).toBeNear(0.5, 1e-9)
		end)

		t.it("reversing direction in one gesture ends where the fingers end", function()
			t.expect(run({ 0.9, 0.7, 0.8, 1.0, 1.25 })).toBeNear(1 / 1.25, 1e-9)
		end)

		t.it("a wobble under the deadzone (a two-finger pan or twist) doesn't zoom", function()
			t.expect(run({ 1.01, 0.99, 1.02, 0.985, 1.0 })).toBe(1)
		end)
	end)
end
