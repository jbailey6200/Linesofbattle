--!strict
-- A limbered gun on the road (Jeremy Dec 24: "they move weird"): everything goes the way it points.
local GunTrain = require("../src/client/Render/Anim/GunTrain")
local TestKit = require("./lib/TestKit")

local BEHIND, PINTLE, DT = 9.4, 1.08, 1 / 30

local function apart(a: any, b: any): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

return function(t: TestKit.Kit)
	t.describe("GunTrain", function()
		t.it("no part is ever dragged sideways while the battery turns and marches", function()
			local x, z, facing = 0, 0, 0
			local train: GunTrain.Train? = nil
			local worst = 0
			for i = 0, 30 * 12 do
				if i > 0 then
					facing = math.min(facing + math.rad(24) * DT, math.pi)
					x += math.sin(facing) * 6.3 * DT
					z += math.cos(facing) * 6.3 * DT
				end
				local before = {}
				if train then
					for _, name in { "leaders", "wheelers", "limber", "gun" } do
						before[name] = table.clone((train :: any)[name])
					end
				end
				train = GunTrain.step(train, x, z, facing, BEHIND, PINTLE, DT)
				for name, p in before do
					local now = (train :: any)[name]
					local dx, dz = now.x - p.x, now.z - p.z
					worst = math.max(worst, math.abs(dx * math.cos(now.yaw) - dz * math.sin(now.yaw)) / DT)
				end
				local at = train :: any
				t.expect(math.abs(apart(at.leaders, at.wheelers) - 11.5) < 1e-6).toBe(true)
				t.expect(math.abs(apart(at.wheelers, at.limber) - 7.4) < 1e-6).toBe(true)
			end
			t.expect(worst).toBeLessThan(0.6) -- studs/s
		end)

		t.it("marching straight on, and then standing, it is on the drill's places", function()
			local train: GunTrain.Train? = nil
			local facing = 0
			for i = 1, 30 * 4 do
				facing = i * DT * math.rad(24)
				train = GunTrain.step(train, 0, 0, facing, BEHIND, PINTLE, DT)
			end
			for _ = 1, 30 * 6 do
				train = GunTrain.step(train, 0, 0, facing, BEHIND, PINTLE, DT)
			end
			local at = train :: any
			t.expect(apart(at.gun, { x = 0, z = 0 }) < 0.3).toBe(true)
			t.expect(apart(at.limber, { x = 9.4 * math.sin(facing), z = 9.4 * math.cos(facing) }) < 0.3).toBe(true)
			t.expect(math.abs(at.gun.yaw - facing) < 0.05).toBe(true)
		end)

		t.it("hands over to the drill within a second", function()
			local train: any = GunTrain.step(nil, 0, 0, 0, BEHIND, PINTLE, DT)
			local x = GunTrain.mix(train, 5, 0, 0, train.gun)
			t.expect(x).toBe(0)
			train = GunTrain.release(train, 0.5)
			x = GunTrain.mix(train, 5, 0, 0, train.gun)
			t.expect(math.abs(x - 2.5) < 1e-6).toBe(true)
			t.expect(GunTrain.release(train, 0.6)).toBe(nil)
		end)
	end)
end
