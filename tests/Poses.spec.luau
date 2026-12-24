--!strict
local roblox = require("@lune/roblox")
local Poses = require("../src/client/Render/Poses")

local CFrame = roblox.CFrame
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

		-- The real R6 joint maths (the same C0 / C1 as SoldierFactory), for a rig facing -Z.
		local ROT_RIGHT = CFrame.new(0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0)
		local ROT_LEFT = CFrame.new(0, 0, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0)
		local GRIP_C0 = CFrame.new(0, -1, -0.55) * CFrame.Angles(-math.pi / 2, 0, 0) * CFrame.Angles(0, math.pi, 0)
		local GRIP_C1 = CFrame.new(0, 0, 1.2)
		local function rig(a: Poses.Angles): (any, any, any)
			local torso = CFrame.new(0, 3, 0)
			local rArm = torso
				* (CFrame.new(1, 0.5, 0) * ROT_RIGHT)
				* CFrame.Angles(0, 0, a.rs)
				* (CFrame.new(-0.5, 0.5, 0) * ROT_RIGHT):Inverse()
			local lArm = torso
				* (CFrame.new(-1, 0.5, 0) * ROT_LEFT)
				* CFrame.Angles(0, 0, a.ls)
				* (CFrame.new(0.5, 0.5, 0) * ROT_LEFT):Inverse()
			local musket = rArm * GRIP_C0 * CFrame.Angles(a.m, 0, 0) * GRIP_C1:Inverse()
			return rArm, lArm, musket
		end

		t.it("raises both arms toward the rig's front (-Z) to present, musket level forward", function()
			local rArm, lArm, musket = rig(Poses.sample("present", 0, 1))
			t.expect((-rArm.UpVector).Z).toBeLessThan(-0.95) -- the arm points forward
			t.expect((-lArm.UpVector).Z).toBeLessThan(-0.9)
			t.expect(musket.LookVector.Z).toBeLessThan(-0.95) -- muzzle forward
			t.expect(math.abs(musket.LookVector.Y)).toBeLessThan(0.15) -- level
			local muzzle = musket.Position + musket.LookVector * 2.25
			t.expect(muzzle.Y).toBeGreaterThan(3) -- at shoulder height, not in the ground
		end)

		t.it("shoulders the musket muzzle up when standing or marching, and stands it upright to reload", function()
			for _, name in { "stand", "march" } do
				local _, _, musket = rig(Poses.sample(name, 0, 1))
				t.expect(musket.LookVector.Y).toBeGreaterThan(0.95)
			end
			for _, at in { 2, 10, 18 } do
				local _, _, musket = rig(Poses.sample("reload", at, 100, 20))
				t.expect(musket.LookVector.Y).toBeGreaterThan(0.9)
			end
			-- Unposed (mid LOD) rigs: Transform identity, arm hanging = shouldered.
			local _, _, still = rig({ rs = 0, ls = 0, rh = 0, lh = 0, m = 0 })
			t.expect(still.LookVector.Y).toBeGreaterThan(0.99)
			local _, _, charging = rig(Poses.sample("charge", 0, 100))
			t.expect(charging.LookVector.Z).toBeLessThan(-0.95) -- bayonet levelled forward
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
			t.expect(s1.rs).toBeNear(0.5)
			t.expect(s2.rs > 1 and s2.rs < 1.6).toBe(true) -- ramming at chest height
			t.expect(s3.rs).toBeNear(0.7)
			-- Dec 24: the arm never goes up in the air (above the shoulder) at any point of it.
			for k = 0, 200 do
				local s = Poses.sample("reload", k / 10, slot, 20)
				assert(s.rs <= 1.6, `right arm up at {k / 10} s: {s.rs}`)
			end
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
