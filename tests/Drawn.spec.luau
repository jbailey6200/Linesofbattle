--!strict
-- Dec 25: no living man in sight jumps from one frame to the next, with the client's real drawing
-- (tests/lib/Drawn). Studio had measured hops of up to 16 studs in a long melee.
local Bouts = require("../src/client/Render/Anim/Bouts")
local Brawl = require("../src/shared/Sim/Brawl")
local Drawn = require("./lib/Drawn")
local HillField = require("../src/shared/Maps/HillField")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local N: { [string]: number } = { Line = 40, Cavalry = 20 }

local function charge(a: string, b: string, far: number, sees: ((at: any) -> boolean)?): (number, number, number)
	local log = Drawn.battle({
		regiments = {
			{ id = 1, side = 1, role = a, strength = N[a], x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, role = b, strength = N[b], x = 0, z = 60, facing = math.pi },
		},
		orders = { { id = 1, order = { kind = "Charge", targetId = 2 } } },
		seconds = 25,
		least = 0.01,
		camera = { x = far, y = 12, z = 40 },
		onScreen = sees,
	})
	local worst, fought = 0, 0
	for _, s in log.steps do
		if s.seen then
			worst = math.max(worst, s.studs)
			fought += if s.state ~= "ranks" then 1 else 0
		end
	end
	return worst, fought, log.frames
end

return function(t: TestKit.Kit)
	t.describe("Drawn: men move, they don't jump", function()
		t.it("line on line and horse on line, near the camera", function()
			for _, a in { "Line", "Cavalry" } do
				local worst, fought = charge(a, "Line", 40)
				t.expect(fought).toBeGreaterThan(1000) -- (they did meet)
				t.expect(worst).toBeLessThan(1.5)
			end
		end)

		t.it("a melee whose men are in sight while its regiments' centres and ends are not", function()
			local worst, fought = charge("Line", "Line", 200, function(at: any): boolean
				return at.X > 8 and at.X < 35
			end)
			t.expect(fought).toBeGreaterThan(1000)
			t.expect(worst).toBeLessThan(3)
		end)

		t.it("three melees at once: a man led far from his regiment isn't put back in its ranks", function()
			local regiments, orders = {}, {}
			for k = 1, 3 do
				for side = 1, 2 do
					local role = if k == 2 then "Cavalry" else "Line"
					local id = (k - 1) * 2 + side
					table.insert(regiments, {
						id = id,
						side = side,
						role = role,
						strength = N[role],
						x = (k - 2) * 70,
						z = if side == 1 then 0 else 90,
						facing = if side == 1 then 0 else math.pi,
					})
					if side == 1 then
						table.insert(orders, { id = id, order = { kind = "Charge", targetId = id + 1 } })
					end
				end
			end
			local log = Drawn.battle({
				regiments = regiments,
				orders = orders,
				seconds = 28,
				least = 3,
				camera = { x = 0, y = 20, z = 45 },
			})
			t.expect(#log.steps).toBe(0)
		end)

		t.it("a wiped-out regiment stands up whole at its camp, not where it fell", function()
			local wiped, back, wrong, standing = false, nil :: number?, 0, 0
			Drawn.battle({
				regiments = {
					{ id = 1, side = 1, strength = 40, x = 0, z = -110, facing = 0, holdFire = true },
					{ id = 2, side = 2, strength = 40, x = 0, z = 60, facing = math.pi, holdFire = true },
				},
				orders = {},
				camps = HillField.CAMPS,
				seconds = 26,
				least = 3,
				camera = { x = 40, y = 12, z = 40 },
				each = function(s: any, now: number)
					if not wiped and now > 1 then
						wiped = true
						for slot = 1, #s.regiments[2].alive do
							RegimentSim.kill(s.regiments[2], slot)
						end
					end
				end,
				drawn = function(views: { any }, _: any, now: number)
					if now < 5 then
						return
					end
					standing = 0
					for slot, rig in views[2].rigs do
						if views[2].mask[slot] and not views[2].fallen[slot] then
							standing += 1
							back = back or now
							wrong += if math.abs(rig.root.Position.Z) < 300 then 1 else 0
						end
					end
				end,
			})
			t.expect(back ~= nil).toBe(true)
			t.expect(standing).toBe(42)
			t.expect(wrong).toBe(0)
		end)

		t.it("a crowd pushed apart is moved no faster than GIVE_WAY, and does come apart", function()
			local men: { any } = {}
			for k = 1, 30 do
				local pos = { x = (k % 6) * 0.4, z = math.floor(k / 6) * 0.4, yaw = 0 }
				local f: any = Brawl.newFighter(1, k, 1, pos, 0, false, 0)
				table.insert(men, f)
			end
			local dt, now, most = 1 / 60, 0, 0
			for _ = 1, 240 do
				local was = {}
				for i, f in men do
					was[i] = { x = f.pos.x, z = f.pos.z }
				end
				now += dt
				Brawl.step(men, dt, now, {}, Bouts.REACH)
				for i, f in men do
					most = math.max(most, math.sqrt((f.pos.x - was[i].x) ^ 2 + (f.pos.z - was[i].z) ^ 2))
				end
			end
			t.expect(most).toBeLessThan(Brawl.GIVE_WAY * dt + 1e-6)
			for i, f in men do
				for j = i + 1, #men do
					local o = men[j]
					local d = math.sqrt((f.pos.x - o.pos.x) ^ 2 + (f.pos.z - o.pos.z) ^ 2)
					t.expect(d).toBeGreaterThan(Brawl.SPACE * 0.8)
				end
			end
		end)
	end)
end
