--!strict
-- Dec 24 (Jeremy): "when your regiment hits somebody and they die, a little red skull and
-- crossbones should pop up like a hit marker". The marker's shapes and its pop (Render/SkullShape);
-- who killed whom is EventCodec's `by` (Net.spec).
local SkullShape = require("../src/client/Render/SkullShape")
local TestKit = require("./lib/TestKit")

local function find(shapes: { SkullShape.Shape }, name: string): SkullShape.Shape
	for _, s in shapes do
		if s.name == name then
			return s
		end
	end
	error(`no shape {name}`)
end

return function(t: TestKit.Kit)
	t.describe("Kill marker (Dec 24)", function()
		t.it("a red skull with black angry eyes, upper teeth and no jaw, the bones crossed below it", function()
			local shapes = SkullShape.shapes()
			local cranium = find(shapes, "Cranium")
			t.expect(cranium.color).toBe(SkullShape.RED)
			-- Eyes black, slanting down toward the nose (inner ends lower: left turned clockwise).
			local l, r = find(shapes, "EyeL"), find(shapes, "EyeR")
			t.expect(l.color).toBe(SkullShape.BLACK)
			t.expect(l.rot > 0 and r.rot < 0).toBe(true)
			t.expect(l.x < 0.5 and r.x > 0.5).toBe(true)
			for _, s in shapes do
				t.expect(s.name ~= "Jaw").toBe(true)
				-- Everything in the box, give or take the knobs' reach.
				t.expect(s.x >= -0.05 and s.x <= 1.05 and s.y >= -0.05 and s.y <= 1.05).toBe(true)
			end
			-- The bones cross below the skull's middle and reach out past its sides.
			for _, name in { "Bone1", "Bone2" } do
				local b = find(shapes, name)
				t.expect(b.y > cranium.y + cranium.h / 2 - 0.1).toBe(true)
				t.expect(b.z < cranium.z).toBe(true) -- drawn under the skull
				t.expect(b.w > cranium.w).toBe(true)
			end
		end)

		t.it("pops quickly, settles, fades by 0.8 s and is gone after", function()
			local s0 = SkullShape.anim(0) :: number
			local peak = SkullShape.anim(SkullShape.POP) :: number
			local mid, fadeMid = SkullShape.anim(0.3)
			t.expect(s0 < 0.5).toBe(true)
			t.expect(peak > 1.1).toBe(true)
			t.expect(mid).toBe(1)
			t.expect(fadeMid).toBe(0)
			local _, late = SkullShape.anim(0.78)
			t.expect(late > 0.8).toBe(true)
			t.expect(SkullShape.anim(SkullShape.LIFE)).toBe(nil)
			t.expect(SkullShape.LIFE).toBeNear(0.8, 0.05)
		end)
	end)
end
