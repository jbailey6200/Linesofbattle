--!strict
-- Cavalry's paired scenes (Jeremy Dec 25: "cav charge animations with lance and sword and then the fight from
-- horseback against both"): passes, halts, horse against horse; the server says who dies.
local Bouts = require("../src/client/Render/Anim/Bouts")
local Brawl = require("../src/shared/Sim/Brawl")
local RideScenes = require("../src/client/Render/Anim/RideScenes")
local SceneList = require("../src/client/Render/Anim/SceneList")
local TestKit = require("./lib/TestKit")

local DT = 1 / 60
local SEAT = 0.417

local parts: { [string]: any } = {} -- every clip there is
for k = 1, 9 do
	local ok, keys = pcall(require, `../src/client/Render/Anim/SceneKeys{k}`)
	if ok then
		for name, clip in (keys :: any).clips do
			parts[name] = clip
		end
	end
end

local function foot(id: number, slot: number, side: number, x: number, z: number, yaw: number, blade: boolean?): any
	local f: any = Brawl.newFighter(id, slot, side, { x = x, z = z, yaw = yaw }, 14, false, 0)
	f.blade = blade
	return f
end

local function rider(
	id: number,
	slot: number,
	side: number,
	x: number,
	z: number,
	yaw: number,
	v: number,
	lance: boolean?
): any
	local pos = { x = x, z = z, yaw = yaw, vx = math.sin(yaw) * v, vz = math.cos(yaw) * v, phase = 0, turning = 0 }
	local f: any = Brawl.newFighter(id, slot, side, pos, math.max(v, Brawl.CANTER), false, 0, true)
	f.lance = lance
	if v >= Brawl.GALLOP then
		f.impact, f.impactUntil = 1, 3
	end
	return f
end

type World = { bouts: Bouts.State, state: RideScenes.State, men: { any }, now: number }

local function world(men: { any }): World
	return { bouts = Bouts.new(), state = RideScenes.new(), men = men, now = 0 }
end

local function tick(w: World)
	w.now += DT
	Bouts.step(w.bouts, w.men, DT, w.now)
	RideScenes.step(w.state, w.men, DT, w.now)
	Brawl.step(w.men, DT, w.now, {}, Bouts.REACH)
end

local function run(w: World, seconds: number, each: (() -> boolean?)?)
	for _ = 1, math.floor(seconds / DT + 0.5) do
		tick(w)
		if each and each() then
			return
		end
	end
end

local function kill(w: World, f: any): (boolean, number)
	local taken, seconds = RideScenes.slay(w.state, f.key, w.men, w.now)
	local i = table.find(w.men, f)
	if i then
		table.remove(w.men, i)
	end
	return taken, seconds
end

-- Where `m` is from the saddle of `r`: ahead and to the right.
local function from(r: any, m: any): (number, number)
	local s, c = math.sin(r.pos.yaw), math.cos(r.pos.yaw)
	local dx, dz = m.pos.x - (r.pos.x - s * SEAT), m.pos.z - (r.pos.z - c * SEAT)
	return dx * s + dz * c, dz * s - dx * c
end

local function angle(a: number, b: number): number
	return math.abs(math.atan2(math.sin(a - b), math.cos(a - b)))
end

-- Runs until the scene `name` is at its first contact.
local function untilContact(w: World, r: any, name: string): boolean
	local met = false
	run(w, 12, function()
		local p = w.state.of[r.key]
		if p and p.scene == name and w.now - p.since >= SceneList.RIDES[name].contacts[1] then
			met = true
		end
		return met
	end)
	return met
end

return function(t: TestKit.Kit)
	t.describe("Cavalry's paired scenes (Dec 25)", function()
		t.it("a charge: the man is on the rider's right, at his point, as the blow lands", function()
			for _, lance in { false, true } do
				for _, x in { -3, 0, 4 } do
					for _, v in { 27, 32, 37 } do
						local r, d = rider(1, 1, 1, 0, 0, 0, v, lance), foot(2, 1, 2, x, 24, math.pi)
						r.target = d.key
						local w = world({ r, d })
						t.expect(untilContact(w, r, "pass_miss")).toBe(true)
						local ahead, right = from(r, d)
						local reach = if lance then SceneList.PASS_REACH_LANCE else SceneList.PASS_REACH
						t.expect(math.abs(ahead - reach) < 0.9).toBe(true)
						t.expect(math.abs(right - SceneList.PASS_LANE) < 0.8).toBe(true)
						t.expect(angle(d.pos.yaw, r.pos.yaw + math.pi) < math.rad(15)).toBe(true)
						-- He rides on, his clip playing out, and the man is up and free.
						run(w, 0.8)
						t.expect(r.held).toBe(nil)
						t.expect((RideScenes.clip(w.state, r.key, w.now))).toBe("ride_pass_miss_r")
						t.expect((from(r, d)) < -8).toBe(true)
						run(w, 0.7)
						t.expect(d.held).toBe(nil)
					end
				end
			end
		end)

		t.it("a man killed as the charge comes on is ridden down by the horseman about to reach him", function()
			for _, blade in { false, true } do
				local r, d = rider(1, 1, 1, 0, 0, 0, 32), foot(2, 1, 2, 2, 27, math.pi, blade)
				r.target = d.key
				local w = world({ r, d })
				tick(w)
				local taken, seconds = kill(w, d)
				t.expect(taken and seconds > 0.2 and seconds <= RideScenes.WITHIN).toBe(true)
				local dying = w.state.dying[d.key]
				t.expect(dying.clip).toBe(if blade then "hand_pass_kill_d" else "pass_kill_d")
				local at = w.now + seconds
				run(w, 3, function()
					return w.now >= dying.blow
				end)
				t.expect(math.abs(w.now - at) < 0.1).toBe(true)
				local ahead, right = from(r, d)
				t.expect(math.abs(ahead - SceneList.PASS_REACH) < 0.9).toBe(true)
				t.expect(math.abs(right - SceneList.PASS_LANE) < 0.8).toBe(true)
				run(w, 3)
				t.expect(#w.state.pairs).toBe(0)
				local _, u = RideScenes.dying(w.state, d.key, w.now)
				t.expect(u).toBe(1)
			end
		end)

		t.it("nobody near: he isn't shown in a scene, and falls at once", function()
			local r, d = rider(1, 1, 1, 0, 0, 0, 32), foot(2, 1, 2, 0, 80, math.pi)
			local w = world({ r, d })
			t.expect((kill(w, d))).toBe(false)
			local r2 = rider(1, 1, 1, 0, 0, math.pi, 32) -- riding away
			w = world({ r2, foot(2, 1, 2, 0, 20, math.pi) })
			t.expect((kill(w, w.men[2]))).toBe(false)
		end)

		t.it("a halt: he stands by the horse's right shoulder, facing the rider, whichever way he came", function()
			for deg = 0, 330, 30 do
				local a = math.rad(deg)
				local r = rider(1, 1, 1, 0, 0, 0, 0)
				local d = foot(2, 1, 2, math.sin(a) * 6, math.cos(a) * 6, a + math.pi)
				r.target = d.key
				local w = world({ r, d })
				t.expect(untilContact(w, r, "halt_press")).toBe(true)
				local ahead, right = from(r, d)
				t.expect(math.abs(math.sqrt(ahead ^ 2 + right ^ 2) - SceneList.HALT_AWAY) < 0.4).toBe(true)
				t.expect(angle(math.atan2(right, ahead), math.rad(SceneList.HALT_OFF)) < math.rad(5)).toBe(true)
				t.expect(RideScenes.clip(w.state, r.key, w.now)).toBe("ride_halt_press_r")
				t.expect(RideScenes.clip(w.state, d.key, w.now)).toBe("halt_press_d")
			end
		end)

		t.it("at the halt either may fall, on foot or from the saddle, and the other is soon free", function()
			for _, first in { 1, 2 } do
				local r, d = rider(1, 1, 1, 0, 0, 0, 0, true), foot(2, 1, 2, -5, 4, math.pi, true)
				r.target = d.key
				local w = world({ r, d })
				t.expect(untilContact(w, r, "halt_press")).toBe(true)
				local dead, left = if first == 1 then r else d, if first == 1 then d else r
				local taken, seconds = kill(w, dead)
				t.expect(taken and seconds > 0 and seconds < RideScenes.WITHIN).toBe(true)
				local dying = w.state.dying[dead.key]
				t.expect(dying.clip).toBe(if first == 1 then "ride_halt_fall_r" else "hand_halt_kill_d")
				t.expect(dying.rider).toBe(first == 1)
				run(w, 2.5)
				t.expect(left.held).toBe(nil)
				t.expect(#w.state.pairs).toBe(0)
			end
		end)

		t.it("two horsemen halt right side to right side, and either may be the one who falls", function()
			for _, first in { 1, 2 } do
				local a, b = rider(1, 1, 1, 0, 0, 0.3, 0), rider(2, 1, 2, 1, 6, math.pi, 0, true)
				a.target, b.target = b.key, a.key
				local w = world({ a, b })
				t.expect(untilContact(w, a, "rr_press")).toBe(true)
				local ahead, right = from(a, b)
				-- (from() measures to the other horse's middle: he sits SEAT behind it)
				t.expect(math.abs(ahead + SEAT) < 0.35 and math.abs(right - SceneList.SIDE_BY_SIDE) < 0.35).toBe(true)
				t.expect(angle(a.pos.yaw, b.pos.yaw + math.pi) < math.rad(11)).toBe(true)
				local dead, left = if first == 1 then a else b, if first == 1 then b else a
				local x, z = left.pos.x, left.pos.z
				t.expect((kill(w, dead))).toBe(true)
				t.expect(w.state.dying[dead.key].clip).toBe("ride_rr_kill_q")
				t.expect(RideScenes.clip(w.state, left.key, w.now)).toBe("ride_rr_kill_r")
				run(w, 0.5)
				t.expect(math.abs(left.pos.x - x) + math.abs(left.pos.z - z) < 0.6).toBe(true)
			end
		end)

		t.it("two charges meet: they pass right hand to right hand, and a dead man is swept off there", function()
			for _, dies in { false, true } do
				local a, b = rider(1, 1, 1, 0, 0, 0, 32), rider(2, 1, 2, 2, 34, math.pi, 32, true)
				a.target, b.target = b.key, a.key
				local w = world({ a, b })
				tick(w)
				t.expect(w.state.of[a.key].kind).toBe("rrpass")
				if dies then
					t.expect((kill(w, a))).toBe(true)
					local dying = w.state.dying[a.key]
					t.expect(dying.rider and dying.down - dying.blow < 0.2).toBe(true)
					run(w, 3, function()
						return w.now >= dying.blow
					end)
				else
					t.expect(untilContact(w, a, "rr_pass")).toBe(true)
				end
				local ahead, right = from(a, b)
				t.expect(math.abs(ahead + SEAT - 3.2) < 1.2).toBe(true)
				t.expect(math.abs(right - SceneList.SIDE_BY_SIDE + 0.3) < 0.8).toBe(true)
				run(w, 1.5)
				t.expect(#w.state.pairs).toBe(0)
			end
		end)

		t.it("every scene has its clips, for sabre and lance, bayonet and sword", function()
			for name, s in SceneList.RIDES do
				local on = if s.kind == "rr" or s.kind == "rrpass"
					then { `ride_{name}_q`, `lance_{name}_q` }
					else { `{name}_d`, `hand_{name}_d` }
				for _, clip in { `ride_{name}_r`, `lance_{name}_r`, on[1], on[2] } do
					t.expect(parts[clip] ~= nil).toBe(true)
					t.expect(math.abs(parts[clip].seconds - s.seconds) < 0.011).toBe(true)
				end
			end
		end)

		t.it("a whole charge on a line: most deaths shown, nobody jumps, and nobody is left held", function()
			local men = {}
			for k = 1, 20 do
				table.insert(
					men,
					rider(1, k, 1, ((k - 1) % 10 - 4.5) * 5.4, if k > 10 then -8 else 0, 0, 32, k % 2 == 0)
				)
			end
			for k = 1, 40 do
				local x = ((k - 1) % 20 - 9.5) * 2.4
				table.insert(men, foot(2, k, 2, x, if k > 20 then 27 else 24, math.pi, k % 3 == 0))
			end
			local w = world(men)
			local last: { [any]: { x: number, z: number } } = {}
			local kinds: { [string]: number } = {}
			local shown, dead, seed, nextDeath, inScene, total = 0, 0, 7, 0.3, 0, 0
			local cost = 0
			for _ = 1, 40 * 60 do
				w.now += DT
				Bouts.step(w.bouts, w.men, DT, w.now)
				local at = os.clock()
				RideScenes.step(w.state, w.men, DT, w.now)
				cost += os.clock() - at
				Brawl.step(w.men, DT, w.now, {}, Bouts.REACH)
				for _, f in w.men do
					local p = last[f]
					if p then
						t.expect(math.sqrt((f.pos.x - p.x) ^ 2 + (f.pos.z - p.z) ^ 2) < 3).toBe(true)
					end
					last[f] = { x = f.pos.x, z = f.pos.z }
					if f.mounted then
						total += 1
						inScene += if RideScenes.clip(w.state, f.key, w.now) then 1 else 0
					end
				end
				for _, p in w.state.pairs do
					if p.scene then
						kinds[p.scene] = (kinds[p.scene] or 0) + 1
					end
				end
				if w.now > nextDeath and #w.men > 16 then
					nextDeath += 0.5
					-- As the server does: whoever a horseman has come up to falls, now and then a rider.
					seed = (seed * 48271) % 2147483647
					local pickOf = {}
					for _, f in w.men do
						if f.mounted and f.target then
							table.insert(pickOf, if seed % 5 == 0 then f.key else f.target)
						end
					end
					local key = pickOf[seed % math.max(#pickOf, 1) + 1]
					for _, f in w.men do
						if f.key == key then
							dead += 1
							shown += if kill(w, f) then 1 else 0
							break
						end
					end
				end
			end
			local list = {}
			for k, n in kinds do
				table.insert(list, `{k} {math.round(n / 60)}s`)
			end
			table.sort(list)
			print(
				string.format(
					"    riders in scenes %.0f%%, deaths shown %d of %d, %.3f ms a frame; %s",
					inScene / total * 100,
					shown,
					dead,
					cost / (40 * 60) * 1000,
					table.concat(list, ", ")
				)
			)
			t.expect(shown / dead > 0.4).toBe(true)
			for _, f in w.men do
				if f.held then
					t.expect(w.state.of[f.key] ~= nil or w.bouts.of[f.key] ~= nil).toBe(true)
				end
			end
		end)
	end)
end
