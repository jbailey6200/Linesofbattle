--!strict
local Poses = require("../src/client/Render/Poses")
local TestKit = require("./lib/TestKit")

return function(t: TestKit.Kit)
	t.describe("Poses (8.3)", function()
		t.it("has every pose, with angles inside a half turn at all times", function()
			for _, name in Poses.NAMES do
				for step = 0, 40 do
					local a = Poses.sample(name, step * 0.05, 3)
					for _, v in { a.rs, a.ls, a.rh, a.lh } do
						assert(math.abs(v) <= math.pi, `{name} out of range: {v}`)
					end
				end
			end
		end)

		t.it("raises both arms forward to present (mirrored joint signs)", function()
			local a = Poses.sample("present", 0, 1)
			t.expect(a.rs).toBeNear(-1.5)
			t.expect(a.ls).toBeNear(1.35)
		end)

		t.it("loops the march smoothly, legs opposite each other", function()
			local p = Poses.period("march")
			local a = Poses.sample("march", 0, 1)
			local b = Poses.sample("march", p, 1)
			t.expect(a.rh).toBeNear(b.rh, 1e-9)
			t.expect(a.rh).toBeNear(a.lh, 1e-9) -- mirrored frames: the same value swings the legs opposite ways
		end)

		t.it("offsets each soldier's clock by up to 0.4 s, the same on every client", function()
			for slot = 1, 82 do
				local o = Poses.offset(slot)
				assert(o >= 0 and o < 0.4, `offset {o}`)
			end
			t.expect(Poses.offset(17)).toBe(Poses.offset(17))
			t.expect(Poses.offset(1) ~= Poses.offset(2)).toBe(true)
		end)

		t.it("runs the reload in 3 steps over the reload time", function()
			local slot = 100 -- offset 0
			t.expect(Poses.offset(slot)).toBe(0)
			local s1 = Poses.sample("reload", 2, slot, 20)
			local s2 = Poses.sample("reload", 10, slot, 20)
			local s3 = Poses.sample("reload", 18, slot, 20)
			t.expect(s1.rs).toBeNear(-0.5)
			t.expect(s2.rs).toBeNear(-2.6) -- ramming: right arm high
			t.expect(s3.rs).toBeNear(-0.7)
		end)

		t.it("chooses the pose from the regiment's state", function()
			local base = {
				charging = false,
				firedAgo = 99,
				reloadPhase = 255,
				marching = false,
				holdFire = false,
				hasTarget = false,
			}
			local function with(k: string, v: any): any
				local c = table.clone(base);
				(c :: any)[k] = v
				return c
			end
			t.expect(Poses.choose(base)).toBe("stand")
			t.expect(Poses.choose(with("charging", true))).toBe("charge")
			t.expect(Poses.choose(with("firedAgo", 0.1))).toBe("fire")
			t.expect(Poses.choose(with("reloadPhase", 100))).toBe("reload")
			t.expect(Poses.choose(with("marching", true))).toBe("march")
			t.expect(Poses.choose(with("hasTarget", true))).toBe("makeReady")
			local hold = with("hasTarget", true)
			hold.holdFire = true
			t.expect(Poses.choose(hold)).toBe("present")
		end)
	end)
end
