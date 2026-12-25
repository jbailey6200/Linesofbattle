--!strict
-- Paired melee scenes (Jeremy Dec 25): each fight a little scene, 1, 2 or 3 on one; the server says who dies.
local Bouts = require("../src/client/Render/Anim/Bouts")
local Brawl = require("../src/shared/Sim/Brawl")
local SceneList = require("../src/client/Render/Anim/SceneList")
local TestKit = require("./lib/TestKit")

local DT = 1 / 60

local function man(id: number, slot: number, side: number, x: number, z: number, yaw: number, extra: any?): any
	local f: any = Brawl.newFighter(id, slot, side, { x = x, z = z, yaw = yaw }, 14, false, 0)
	for k, v in extra or {} do
		f[k] = v
	end
	return f
end

type World = { state: Bouts.State, men: { any }, now: number }

local function run(w: World, seconds: number, each: ((World) -> ())?)
	for _ = 1, math.floor(seconds / DT + 0.5) do
		w.now += DT
		Bouts.step(w.state, w.men, DT, w.now)
		Brawl.step(w.men, DT, w.now, {}, Bouts.REACH)
		if each then
			each(w)
		end
	end
end

local function kill(w: World, f: any): (boolean, number)
	local taken, seconds = Bouts.slay(w.state, f.key, w.now)
	local i = table.find(w.men, f)
	if i then
		table.remove(w.men, i)
	end
	return taken, seconds
end

local function apart(a: any, b: any): number
	return math.sqrt((a.pos.x - b.pos.x) ^ 2 + (a.pos.z - b.pos.z) ^ 2)
end

local function sceneOf(w: World, f: any): string?
	local b = w.state.of[f.key]
	return b and b.scene
end

return function(t: TestKit.Kit)
	t.describe("Paired melee scenes (Dec 25)", function()
		t.it("two men who meet stand face to face and play the two halves of one scene", function()
			local a, d = man(1, 1, 1, 0, 0, 0), man(2, 1, 2, 1, 20, math.pi)
			local w: World = { state = Bouts.new(), men = { a, d }, now = 0 }
			run(w, 4)
			t.expect(w.state.of[a.key]).toBe(w.state.of[d.key])
			local seen: { [string]: boolean } = {}
			local together = 0
			run(w, 20, function()
				local ca, ua = Bouts.clip(w.state, a.key, w.now)
				local cd, ud = Bouts.clip(w.state, d.key, w.now)
				local scene = sceneOf(w, a)
				if scene then
					seen[scene] = true
					together += 1
					t.expect(string.sub(ca :: string, 1, -3)).toBe(scene)
					t.expect(string.sub(cd :: string, 1, -3)).toBe(scene)
					t.expect(ca ~= cd and ua == ud).toBe(true)
					t.expect(math.abs(apart(a, d) - SceneList.D) < 0.02).toBe(true)
					-- Each faces the other.
					for _, p in { { a, d }, { d, a } } do
						local dx, dz = p[2].pos.x - p[1].pos.x, p[2].pos.z - p[1].pos.z
						local ahead = (dx * math.sin(p[1].pos.yaw) + dz * math.cos(p[1].pos.yaw)) / SceneList.D
						t.expect(ahead > 0.97).toBe(true)
					end
				end
			end)
			t.expect(together > 20 * 60 * 0.7).toBe(true)
			t.expect(seen.exchange and seen.bind).toBe(true)
		end)

		t.it("whoever the server kills, front man or lone man, dies in the other's scene within 0.7 s", function()
			for _, first in { 1, 2 } do
				local a, d = man(1, 1, 1, 0, 0, 0), man(2, 1, 2, 1, 20, math.pi)
				local w: World = { state = Bouts.new(), men = { a, d }, now = 0 }
				run(w, 5)
				local dead, killer = if first == 1 then a else d, if first == 1 then d else a
				local x, z = dead.pos.x, dead.pos.z
				local taken, seconds = kill(w, dead)
				t.expect(taken and seconds > 0 and seconds <= Bouts.BLOW_WITHIN + 1e-6).toBe(true)
				local m, u = Bouts.dying(w.state, dead.key, w.now)
				t.expect(m ~= nil and u < 0.5).toBe(true)
				local dying = m :: Bouts.Dying
				t.expect(math.abs(dying.pos.x - x) + math.abs(dying.pos.z - z) < 0.05).toBe(true)
				t.expect(string.sub(dying.clip, 1, 5) .. string.sub(dying.clip, -2)).toBe("kill__d")
				local ck, uk = Bouts.clip(w.state, killer.key, w.now)
				t.expect(string.sub(ck :: string, 1, -3)).toBe(string.sub(dying.clip, 1, -3))
				t.expect(math.abs(uk - u) < 1e-6).toBe(true)
				-- He is free again soon after, and the dead man plays on to the end alone.
				run(w, 2)
				t.expect(killer.held).toBe(nil)
				run(w, 3)
				local _, u2 = Bouts.dying(w.state, dead.key, w.now)
				t.expect(u2).toBe(1)
			end
		end)

		t.it("the killer may die before the man he killed is down: that man falls all the same", function()
			local a, d = man(1, 1, 1, 0, 0, 0), man(2, 1, 2, 1, 20, math.pi)
			local w: World = { state = Bouts.new(), men = { a, d }, now = 0 }
			run(w, 5)
			t.expect((kill(w, d))).toBe(true)
			run(w, 0.3)
			t.expect((kill(w, a))).toBe(false) -- nobody left to kill him: he falls at once
			run(w, 5)
			t.expect(#w.state.bouts).toBe(0)
			local m, u = Bouts.dying(w.state, d.key, w.now)
			t.expect(m ~= nil and u == 1).toBe(true)
		end)

		t.it("a second and a third man join on the flanks, and the lone man's death takes all three", function()
			for foes = 2, 3 do
				local d = man(2, 1, 2, 0, 20, math.pi)
				local men = { d }
				for k = 1, foes do
					table.insert(men, man(1, k, 1, (k - 2) * 4, -k * 2, 0))
				end
				local w: World = { state = Bouts.new(), men = men, now = 0 }
				run(w, 14)
				local b = w.state.of[d.key]
				t.expect(b.men.d).toBe(d)
				local n = 0
				for _ in b.men do
					n += 1
				end
				t.expect(n).toBe(foes + 1)
				run(w, 6, function()
					local scene = sceneOf(w, d)
					if scene then
						t.expect(SceneList.SCENES[scene].foes).toBe(foes)
					end
				end)
				local taken = kill(w, d)
				t.expect(taken).toBe(true)
				t.expect(string.sub((w.state.dying[d.key] :: Bouts.Dying).clip, 1, -3))
					.toBe(if foes == 2 then "kill_two" else "kill_three")
				run(w, 5)
				for _, m in w.men do
					t.expect(m.held).toBe(nil)
				end
			end
		end)

		t.it("one of two falls to the lone man, and the other takes the fight on", function()
			local d = man(2, 1, 2, 0, 20, math.pi)
			local a, b = man(1, 1, 1, -3, 0, 0), man(1, 2, 1, 3, 0, 0)
			local w: World = { state = Bouts.new(), men = { d, a, b }, now = 0 }
			run(w, 14)
			t.expect((kill(w, b))).toBe(true)
			t.expect((Bouts.clip(w.state, d.key, w.now)) ~= nil).toBe(true)
			run(w, 8)
			t.expect(w.state.of[a.key] ~= nil and w.state.of[a.key] == w.state.of[d.key]).toBe(true)
		end)

		t.it("leaves horsemen, bearers and gunners alone", function()
			local a = man(1, 1, 1, 0, 0, 0, { alone = true })
			local h = man(1, 2, 1, 8, 0, 0)
			h.mounted, h.pos = true, { x = 8, z = 0, yaw = 0, vx = 0, vz = 0, phase = 0, turning = 0 }
			local d1, d2 = man(2, 1, 2, 0, 9, math.pi), man(2, 2, 2, 8, 9, math.pi)
			local w: World = { state = Bouts.new(), men = { a, h, d1, d2 }, now = 0 }
			for _ = 1, 120 do
				w.now += DT
				a.target, h.target, d1.target, d2.target = d1.key, d2.key, a.key, h.key
				Bouts.step(w.state, w.men, DT, w.now)
			end
			t.expect(#w.state.bouts).toBe(0)
		end)

		t.it("a whole brawl: most men in scenes, most deaths shown, nobody jumps, few on each other's toes", function()
			local men = {}
			for id = 1, 2 do
				for k = 1, 40 do
					local x = ((k - 1) % 20 - 9.5) * 2.4
					local z = (if k > 20 then -3 else 0) - 16
					table.insert(men, man(id, k, id, x, if id == 1 then z else -z, if id == 1 then 0 else math.pi))
				end
			end
			local w: World = { state = Bouts.new(), men = men, now = 0 }
			local inScene, total, shown, dead, crowded, spots = 0, 0, 0, 0, 0, 0
			local last: { [any]: { x: number, z: number, yaw: number } } = {}
			local nextDeath, seed = 4, 7
			local cost = 0
			run(w, 30, function()
				for _, f in w.men do
					local p = last[f]
					if p then
						-- A man's own pace (his run, or a shove): never a jump.
						t.expect(math.sqrt((f.pos.x - p.x) ^ 2 + (f.pos.z - p.z) ^ 2) < 3).toBe(true)
					end
					last[f] = { x = f.pos.x, z = f.pos.z, yaw = f.pos.yaw }
					if w.now > 5 then
						total += 1
						if w.state.of[f.key] then
							inScene += 1
						end
					end
				end
				if w.now > 5 and #w.men > 0 and math.floor(w.now * 60) % 30 == 0 then
					for i, f in w.men do
						for j = i + 1, #w.men do
							if apart(f, w.men[j]) < 1.6 then
								crowded += 1
							end
						end
						spots += 1
					end
				end
				if w.now > nextDeath and #w.men > 12 then
					nextDeath += 0.4
					seed = (seed * 48271) % 2147483647
					local taken = kill(w, w.men[seed % #w.men + 1])
					dead += 1
					if taken then
						shown += 1
					end
				end
			end)
			local at = os.clock()
			for _ = 1, 200 do
				w.now += DT
				Bouts.step(w.state, w.men, DT, w.now)
			end
			cost = (os.clock() - at) / 200 * 1000
			print(
				string.format(
					"    in bouts %.0f%%, deaths shown %d of %d, crowded %.1f%%, %.3f ms a frame for %d men",
					inScene / total * 100,
					shown,
					dead,
					crowded / spots * 100,
					cost,
					#w.men
				)
			)
			t.expect(inScene / total > 0.6).toBe(true)
			t.expect(shown / dead > 0.6).toBe(true)
			t.expect(crowded / spots < 0.1).toBe(true)
		end)

		t.it(
			"each man fights with what he carries: every mix of swords and bayonets has its scenes and its deaths",
			function()
				local parts = {} -- every clip there is
				for _, k in { 1, 2, 3, 4, 5, 6, 7, 8 } do
					for name in (require(`../src/client/Render/Anim/SceneKeys{k}`) :: any).clips do
						parts[name] = true
					end
				end
				for foes = 1, 3 do
					for mix = 0, 2 ^ (foes + 1) - 1 do
						for _, lone in { true, false } do
							local d = man(2, 1, 2, 0, 20, math.pi, { blade = mix % 2 == 1 })
							local men = { d }
							for k = 1, foes do
								local blade = math.floor(mix / 2 ^ k) % 2 == 1
								table.insert(men, man(1, k, 1, (k - 2) * 4, -k * 2, 0, { blade = blade }))
							end
							local w: World = { state = Bouts.new(), men = men, now = 0 }
							local seen = 0
							run(w, 13, function()
								for _, f in men do
									local clip = Bouts.clip(w.state, f.key, w.now)
									if clip and clip ~= "charge" then
										t.expect(parts[clip]).toBe(true)
										t.expect(string.sub(clip, 1, 5) == "hand_").toBe(f.blade == true)
										seen += 1
									end
								end
							end)
							t.expect(seen > 60).toBe(true)
							local dead = if lone then d else men[2]
							local b = w.state.of[dead.key]
							if b and not dead.walking then
								t.expect((kill(w, dead))).toBe(true)
								local dying = w.state.dying[dead.key] :: Bouts.Dying
								t.expect(parts[dying.clip]).toBe(true)
								t.expect(string.sub(dying.clip, 1, 5) == "hand_").toBe(dead.blade == true)
							end
						end
					end
				end
			end
		)

		t.it("bouts that begin on the same spot part before either plays a scene", function()
			local men = {}
			for k = 1, 3 do
				table.insert(men, man(1, k, 1, 0, 0, 0))
				table.insert(men, man(2, k, 2, 0, 8, math.pi))
			end
			local w: World = { state = Bouts.new(), men = men, now = 0 }
			for k = 1, 3 do
				men[k * 2 - 1].target, men[k * 2].target = men[k * 2].key, men[k * 2 - 1].key
			end
			local played = 0
			for _ = 1, 8 * 60 do
				w.now += DT
				Bouts.step(w.state, men, DT, w.now)
				for i, f in men do
					local b = w.state.of[f.key]
					if b.scene then
						played += 1
						for j = i + 1, #men do
							if w.state.of[men[j].key] ~= b and w.state.of[men[j].key].scene then
								t.expect(apart(f, men[j]) > Bouts.CLEAR - 0.1).toBe(true)
							end
						end
					end
				end
			end
			t.expect(#w.state.bouts).toBe(3)
			t.expect(played > 6 * 3 * 60).toBe(true)
		end)

		t.it("without the clients' reach the brawl is the Sim's own, untouched", function()
			local a, d = man(1, 1, 1, 0, 0, 0), man(2, 1, 2, 0, 12, math.pi)
			local blows, now = 0, 0
			for _ = 1, 100 do
				now += 0.1
				blows += #Brawl.step({ a, d }, 0.1, now, {})
			end
			t.expect(blows > 5 and apart(a, d) <= Brawl.REACH + 0.01).toBe(true)
		end)
	end)
end
