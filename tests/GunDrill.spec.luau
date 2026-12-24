--!strict
-- The horse artillery as drawn: the crew's clips (GunClips) and where gun, limber, team and men are (GunDrill).
local BatteryDrill = require("../src/shared/Sim/BatteryDrill")
local GunClips = require("../src/client/Render/Anim/GunClips")
local GunDrill = require("../src/client/Render/Anim/GunDrill")
local TestKit = require("./lib/TestKit")

local GUN: any =
	{ towTurn = 0.24, towBehind = 9.4, reach = { muzzle = 0, vent = 0, trail = 0 }, seats = { [1] = {}, [2] = {} } }

local function plan(phase: any, t: number, since: number?, reload: number?, side: number?): GunDrill.Plan
	return GunDrill.plan({ phase = phase, t = t, since = since, reload = reload or 15, side = side or 1 }, GUN)
end

local function apart(a: any, b: any): number
	return math.sqrt((a.x - b.x) ^ 2 + (a.z - b.z) ^ 2)
end

return function(t: TestKit.Kit)
	t.describe("GunDrill", function()
		t.it("every joint is a true turn, and no hand is empty that should hold something", function()
			for _, job in GunDrill.JOBS do
				for s = 0, 14, 0.5 do
					local f = GunClips.sample("load", job, s)
					t.expect(#f.joints).toBe(15)
					for _, p in f.joints do
						t.expect(math.abs(p[4] ^ 2 + p[5] ^ 2 + p[6] ^ 2 + p[7] ^ 2 - 1) < 1e-3).toBe(true)
					end
				end
			end
			t.expect(GunClips.sample("load", "sponge", 5).what).toBe("staff")
			t.expect(GunClips.sample("load", "load", 6).what).toBe("round")
			t.expect(GunClips.sample("load", "load", 9).what).toBe(nil)
		end)
		t.it("the crew stands where the rules put it once loaded", function()
			local p = plan("Unlimbered", 60)
			for place = 1, 6 do
				local f = p.men[place].frame :: any
				t.expect(apart(f, BatteryDrill.Unlimbered[place]) < 0.1).toBe(true)
			end
			t.expect(apart(p.team[3], BatteryDrill.Unlimbered[7]) < 0.1).toBe(true)
			local l = plan("Limbered", 0)
			t.expect(apart(l.team[1], BatteryDrill.Limbered[6]) < 0.1).toBe(true)
			t.expect(apart(l.team[3], BatteryDrill.Limbered[7]) < 0.1).toBe(true)
			t.expect(math.abs(l.limber.z + 9.4) < 0.01).toBe(true)
			t.expect(l.gun.yaw).toBe(180)
		end)
		t.it("loading fills the reload, whatever it takes, and the gun recoils at one speed", function()
			for _, reload in { 10, 15, 25 } do
				t.expect(math.abs(GunDrill.loadTime(reload - GunClips.SHOT, reload) - 14) < 1e-6).toBe(true)
				t.expect(
					math.abs(
						plan("Unlimbered", 60, GunClips.SHOT + 0.2, reload).gun.back
							- plan("Unlimbered", 60, GunClips.SHOT + 0.2, 15).gun.back
					) < 1e-6
				).toBe(true)
			end
			t.expect(plan("Unlimbered", 60, 0.2).gun.back).toBe(0)
			t.expect(plan("Unlimbered", 60, 0.8).gun.back > 1.5).toBe(true)
			t.expect(plan("Unlimbered", 60, 14).gun.back).toBe(0)
		end)
		t.it("nothing jumps while it changes over, and the team keeps clear of the gun", function()
			for _, side in { -1, 1 } do
				local steps: { { any } } = {}
				for i = 0, 6 * 30 do
					table.insert(steps, { "Unlimbering", i / 30 })
				end
				for i = 1, 3 * 30 do
					table.insert(steps, { "Unlimbered", i / 30 })
				end
				for i = 0, 6 * 30 do
					table.insert(steps, { "Limbering", i / 30 })
				end
				table.insert(steps, { "Limbered", 0 })
				local last: GunDrill.Plan? = nil
				for _, s in steps do
					local p = plan(s[1], s[2], nil, 15, side)
					-- the trail's end as it swings round, against every horse
					local turn = math.rad(p.gun.yaw)
					local tip = { x = 9 * math.sin(turn), z = 9 * math.cos(turn) }
					for k = 1, 4 do
						if p.gun.yaw < 175 then
							t.expect(apart(p.team[k], tip) > 2.5).toBe(true)
						end
						t.expect(math.sqrt(p.team[k].x ^ 2 + p.team[k].z ^ 2) > 6).toBe(true)
					end
					if last then
						t.expect(apart(p.limber, last.limber) < 1.5).toBe(true)
						t.expect(math.abs(p.gun.tip - last.gun.tip) < 0.05).toBe(true)
						for k = 1, 4 do
							t.expect(apart(p.team[k], last.team[k]) < 2).toBe(true)
						end
					end
					last = p
				end
			end
		end)
	end)
end
