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
		t.it("a driver has both hands on the reins, one arm the other turned over", function()
			local at: { [string]: number } = {}
			for j, name in GunClips.JOINTS do
				at[name] = j
			end
			t.expect(#GunClips.DRIVER).toBe(#GunClips.JOINTS)
			local r, l = GunClips.DRIVER[at.RightElbow], GunClips.DRIVER[at.LeftElbow]
			t.expect(l[4]).toBeNear(r[4], 1e-6)
			t.expect(l[4]).toBeGreaterThan(0.5) -- bent
			t.expect(GunClips.DRIVER[at.LeftShoulder][5]).toBeNear(-GunClips.DRIVER[at.RightShoulder][5], 1e-6)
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
			t.expect(math.abs((l.limber :: any).z + 9.4) < 0.01).toBe(true)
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
			t.expect(math.abs(plan("Unlimbered", 60, 0.2).gun.back) < 1e-3).toBe(true)
			t.expect(plan("Unlimbered", 60, 0.8).gun.back > 1.5).toBe(true)
			t.expect(math.abs(plan("Unlimbered", 60, 14).gun.back) < 1e-3).toBe(true)
		end)
		t.it("each bigger piece has its own drill: more men, a harder kick, its own time", function()
			for drill, crew in
				{
					nine = 6,
					twelve = 8,
					austrian12 = 8,
					unicorn = 6,
					mortar = 6,
					teninch = 6,
					royal = 4,
				}
			do
				local gun: any = table.clone(GUN)
				local mortar = drill == "mortar" or drill == "teninch" or drill == "royal"
				gun.drill, gun.limber = drill, if mortar then "" else "limber"
				local function at(since: number?): GunDrill.Plan
					return GunDrill.plan({ phase = "Unlimbered", t = 60, since = since, reload = 30, side = 1 }, gun)
				end
				local ready, seconds = at(nil), GunClips.seconds("load", drill)
				local serving = 0
				for place, man in ready.men do
					local f = man.frame
					if f then
						serving += 1
						local job = (GunDrill.CREWS[drill] or GunDrill.JOBS :: any)[place]
						-- What he ends the loading as, he starts the shot as.
						local f2, f3 =
							GunClips.sample("load", job, seconds, drill), GunClips.sample("fire", job, 0, drill)
						t.expect(apart(f2, f3) < 0.05).toBe(true)
						local shot = GunClips.sample("fire", job, GunClips.SHOT, drill)
						t.expect(apart(shot, GunClips.sample("load", job, 0, drill)) < 0.3).toBe(true)
						for s = 0, seconds, 0.4 do
							for _, p in GunClips.sample("load", job, s, drill).joints do
								t.expect(math.abs(p[4] ^ 2 + p[5] ^ 2 + p[6] ^ 2 + p[7] ^ 2 - 1) < 1e-3).toBe(true)
							end
						end
					end
				end
				t.expect(serving).toBe(crew)
				t.expect(math.abs(GunDrill.loadTime(30 - GunClips.SHOT, 30, drill) - seconds) < 1e-6).toBe(true)
				local back = at(GunClips.SHOT + 0.4).gun.back
				t.expect(if mortar then back > 0.3 else back > 2).toBe(true)
				t.expect(math.abs(at(29).gun.back) < 1e-3).toBe(true)
			end
		end)
		t.it("a mortar needs no team, stands its tube up to load and lays it at 45 degrees to fire", function()
			local gun: any = table.clone(GUN)
			gun.drill, gun.limber = "mortar", ""
			local highest = 0
			for since = 0, 20, 0.25 do
				local p = GunDrill.plan({ phase = "Limbered", t = 1, since = since, reload = 20.8, side = 1 }, gun)
				t.expect(p.limber).toBe(nil)
				t.expect(#p.team).toBe(0)
				highest = math.max(highest, p.gun.tube :: number)
			end
			t.expect(math.abs(highest - 88) < 0.2).toBe(true)
			local ready = GunDrill.plan({ phase = "Unlimbered", t = 1, reload = 15, side = 1 }, gun)
			t.expect(math.abs((ready.gun.tube :: number) - 45) < 0.1).toBe(true)
			t.expect(GunClips.sample("load", "left", 9, "mortar").what).toBe("shell")
			t.expect(GunClips.sample("load", "left", 12, "mortar").what).toBe(nil)
			t.expect(GunClips.sample("load", "chief", 7, "mortar").what).toBe("powder")
			t.expect(GunClips.sample("load", "chief", 16, "mortar").what).toBe("plumb")
		end)
		t.it("the little mortar's tube never moves, and one man carries its shell", function()
			for s = 0, GunClips.seconds("load", "royal"), 0.25 do
				local _, _, _, tube = GunClips.track("royal", s)
				t.expect(math.abs(tube - 45) < 0.1).toBe(true)
			end
			t.expect(GunClips.sample("load", "load", 5.5, "royal").what).toBe("powder")
			t.expect(GunClips.sample("load", "load", 8.5, "royal").what).toBe("shell")
			t.expect(GunClips.sample("load", "load", 10, "royal").what).toBe(nil)
		end)
		t.it("nothing jumps while it changes over, and the team keeps clear of the gun", function()
			for _, side in { -1, 1 } do
				local steps: { { any } } = {}
				for i = 0, 6 * 30 do
					table.insert(steps, { "Unlimbering", i / 30 })
				end
				for i = 1, 5 * 30 do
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

		t.it("no man or horse of either gun goes through a guard, in action or changing (Dec 24)", function()
			local nearest = math.huge
			for _, phase in { "Unlimbering", "Unlimbered", "Limbering" } do
				for at = 0, if phase == "Unlimbered" then 18 else 6, 0.2 do
					local crew: { { x: number, z: number, room: number } } = {}
					local guards: { { x: number, z: number } } = {}
					for _, gx in { -8, 8 } do -- as BatteryView puts them on the field
						local side = if gx < 0 then 1 else -1
						local since = if phase == "Unlimbered" and at > 3 then at - 3 else nil
						local p = plan(phase, at, since, 15, side)
						for _, man in p.men do
							local f = man.frame :: any
							if f then
								table.insert(crew, { x = gx - f.x, z = f.z, room = 0 })
							end
						end
						for _, horse in p.team do
							table.insert(crew, { x = gx - horse.x, z = horse.z, room = 1 })
						end
						for i = BatteryDrill.FIRST_GUARD, BatteryDrill.MEN_PER_GUN do
							local wx, wz = GunDrill.guard({ phase = phase, t = at, side = side } :: any, i)
							local home = BatteryDrill.place(false, i, gx) :: BatteryDrill.Place
							table.insert(guards, { x = if wx then gx - wx else gx + home.x, z = wz or home.z })
						end
					end
					for _, g in guards do
						for _, c in crew do
							nearest = math.min(nearest, apart(g, c) - c.room)
						end
					end
				end
			end
			t.expect(nearest > 2.2).toBe(true)
		end)
	end)
end
