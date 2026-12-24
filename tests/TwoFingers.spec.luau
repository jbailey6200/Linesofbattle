--!strict
local Pinch = require("../src/client/Input/Pinch")
local TestKit = require("./lib/TestKit")
local TwoFingers = require("../src/client/Input/TwoFingers")
local ZoomRule = require("../src/client/Input/ZoomRule")

-- Moves finger 1 and finger 2 by these steps, n times; the last scale (nil: never a pinch).
local function drag(s: any, a: { number }, b: { number }, da: { number }, db: { number }, n: number): number?
	local scale: number? = nil
	for k = 1, n do
		scale = TwoFingers.moved(s, 1, a[1] + da[1] * k, a[2] + da[2] * k) or scale
		scale = TwoFingers.moved(s, 2, b[1] + db[1] * k, b[2] + db[2] * k) or scale
	end
	return scale
end

return function(t: TestKit.Kit)
	t.describe("TwoFingers (pinch on a phone)", function()
		t.it("two thumbs pinched together, one on the thumbstick's side, is a pinch", function()
			local s = TwoFingers.new()
			TwoFingers.began(s, 1, 150, 250, 0, true)
			TwoFingers.began(s, 2, 550, 250, 0.1, false)
			t.expect(drag(s, { 150, 250 }, { 550, 250 }, { 5, 0 }, { -5, 0 }, 20) :: number).toBeNear(0.5, 1e-9)
		end)

		t.it("two free fingers pinch even when only one moves, and however far apart in time", function()
			local s = TwoFingers.new()
			TwoFingers.began(s, 1, 400, 100, 0, false)
			TwoFingers.began(s, 2, 600, 100, 3, false)
			t.expect(drag(s, { 400, 100 }, { 600, 100 }, { 0, 0 }, { -5, 0 }, 20) :: number).toBeNear(0.5, 1e-9)
		end)

		t.it("walking with one thumb while looking with the other never zooms", function()
			local s = TwoFingers.new() -- walking first, then looking
			TwoFingers.began(s, 1, 150, 250, 0, true)
			TwoFingers.began(s, 2, 550, 250, 2, false)
			t.expect(drag(s, { 150, 250 }, { 550, 250 }, { 5, 0 }, { -5, 0 }, 20)).toBe(nil)
			s = TwoFingers.new() -- both at once: forwards and look left
			TwoFingers.began(s, 1, 150, 250, 0, true)
			TwoFingers.began(s, 2, 550, 250, 0.1, false)
			t.expect(drag(s, { 150, 250 }, { 550, 250 }, { 0, -5 }, { -5, 0 }, 20)).toBe(nil)
			s = TwoFingers.new() -- both at once: walk right and look right
			TwoFingers.began(s, 1, 150, 250, 0, true)
			TwoFingers.began(s, 2, 550, 250, 0.1, false)
			t.expect(drag(s, { 150, 250 }, { 550, 250 }, { 5, 0 }, { 5, 0 }, 20)).toBe(nil)
		end)

		t.it("ends when a finger lifts, and a new finger starts a fresh pinch", function()
			local s = TwoFingers.new()
			TwoFingers.began(s, 1, 400, 100, 0, false)
			TwoFingers.began(s, 2, 600, 100, 0, false)
			TwoFingers.moved(s, 2, 500, 100)
			TwoFingers.ended(s, 2)
			t.expect(TwoFingers.moved(s, 1, 410, 100)).toBe(nil)
			TwoFingers.began(s, 3, 510, 100, 1, false)
			t.expect(TwoFingers.moved(s, 3, 460, 100) :: number).toBeNear(0.5, 1e-9)
		end)
	end)

	t.describe("ZoomRule", function()
		local function pinch(from: number, to: number): (number, boolean)
			local g, d, over = Pinch.begin(), from, false
			for k = 1, 60 do
				local m = Pinch.update(g, 1 + (to - 1) * k / 60)
				if m ~= 1 and not over then
					d, over = ZoomRule.chase(d, m, 6, 70)
				end
			end
			return d, over
		end

		t.it("one ordinary pinch from close behind the officer reaches the eagle view", function()
			local _, over = pinch(14, 1 / 3)
			t.expect(over).toBe(true)
		end)

		t.it("a small pinch only pulls back a little, and spreading comes in, never past the closest", function()
			local d, over = pinch(14, 0.8)
			t.expect(over).toBe(false)
			t.expect(d).toBeNear(14 / 0.8 ^ 1.6, 1e-6)
			local close, up = pinch(69, 6)
			t.expect(close).toBe(6)
			t.expect(up).toBe(false)
		end)
	end)
end
