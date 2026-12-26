--!strict
-- The campaign's scenes and spoken lines (Dec 25): Config/CampaignScenes and Campaign/Moments.
local CampaignScenes = require("../src/shared/Config/CampaignScenes")
local Campaigns = require("../src/shared/Config/Campaigns")
local FirstVolley = require("../src/shared/Campaign/FirstVolley")
local Interpolation = require("../src/shared/Net/Interpolation")
local Moments = require("../src/shared/Campaign/Moments")
local Pinewood = require("../src/shared/Maps/Pinewood")
local Rivercross = require("../src/shared/Maps/Rivercross")
local Waves = require("../src/shared/Campaign/Waves")
local LookRules = require("../src/shared/Looks/LookRules")
local People = require("../src/shared/Config/People")
local Column = require("../src/shared/Campaign/Column")
local OfficerKeys = require("../src/client/Render/Anim/OfficerKeys") :: any
local SceneCasts = require("../src/shared/Config/SceneCasts") :: any
local Shots = require("../src/shared/Campaign/Shots")
local TestKit = require("./lib/TestKit")

local MAPS: { [string]: any } = { Rivercross = Rivercross, Pinewood = Pinewood }

local function each(f: (key: string, s: any, def: any) -> ())
	for key, s in CampaignScenes.LIST do
		local campaign, battle = string.match(key, "^(.-)/(.+)$")
		f(key, s, Campaigns.battle(campaign :: string, battle :: string))
	end
end

local function now(over: { [string]: any }): any
	local n: any = { wave = 1, regiment = 1, men = 40, full = 40, left = 300 }
	for k, v in over do
		n[k] = v
	end
	return n
end

return function(t: TestKit.Kit)
	t.describe("Speakers", function()
		t.it("each has a look the soldiers can wear, and his own name", function()
			local names: { [string]: boolean } = {}
			for _, p in People.LIST do
				local clean, why = LookRules.clean(p.look, "Line")
				t.expect(why).toBe(nil)
				t.expect(clean ~= nil and clean.hat == p.look.hat and #clean.extras == #p.look.extras).toBe(true)
				t.expect(names[p.name]).toBe(nil)
				names[p.name] = true
				t.expect(People.named(p.name)).toBe(p)
			end
		end)

		t.it("every line is said by one of them, so everybody has his picture", function()
			for _, scenes in CampaignScenes.LIST do
				for _, line in scenes.lines do
					t.expect(People.named(line.who) ~= nil).toBe(true)
				end
			end
		end)
	end)

	t.describe("CampaignScenes", function()
		t.it("every line is used, and has time to be said before the next one or the end", function()
			each(function(_, s, def)
				t.expect(def ~= nil).toBe(true)
				local used: { [string]: boolean } = {}
				local lists = { s.opening, s.won, s.costly }
				for _, shots in s.lost do
					table.insert(lists, shots)
				end
				for _, shots in lists do
					local at, speaks = 0, 0
					for _, shot in shots do
						if shot.line then
							local line = s.lines[shot.line]
							t.expect(line ~= nil).toBe(true)
							t.expect(at >= speaks).toBe(true)
							speaks = at + (shot.wait or 0) + line.seconds
							used[shot.line] = true
						end
						at += shot.seconds
					end
					t.expect(at >= speaks).toBe(true)
				end
				for _, id in s.battle do
					t.expect(s.lines[id] ~= nil).toBe(true)
					used[id] = true
				end
				if s.letter and s.letter.line then
					t.expect(s.lines[s.letter.line].seconds < s.letter.seconds).toBe(true)
					used[s.letter.line] = true
				end
				for id in s.lines do
					t.expect(used[id] == true).toBe(true)
				end
			end)
		end)
		t.it("no two lines share a clip", function()
			each(function(_, s)
				local seen: { [string]: boolean } = {}
				for _, line in s.lines do
					if line.clip then
						t.expect(string.match(line.clip, "^rbxassetid://%d+$") ~= nil).toBe(true)
						t.expect(seen[line.clip] == nil).toBe(true)
						seen[line.clip] = true
					end
				end
			end)
		end)
		t.it("each moment can happen: a real attack, a real place", function()
			each(function(_, s, def)
				local names: { [string]: boolean } = {}
				for _, n in MAPS[def.map].NODES do
					names[n.name] = true
				end
				local waves = #Waves.list(def, {})
				for moment in s.battle do
					local wave = string.match(moment, "^wave(%d+)$")
					if wave then
						t.expect(tonumber(wave) :: number <= waves).toBe(true)
					end
					local stage = string.match(moment, "stage(%d+)$")
					if stage then
						t.expect(tonumber(stage) :: number <= #(def.stages or {})).toBe(true)
					end
					local place = string.match(moment, "^fell (.+)$")
					if place then
						t.expect(names[place] == true).toBe(true)
					end
				end
			end)
		end)
		t.it("the opening's camera stays clear of the ground, houses and trees, and sees what it looks at", function()
			each(function(_, s, def)
				local map = MAPS[def.map]
				for _, shot in s.opening do
					if shot.order then
						continue -- (its card covers the picture)
					end
					for i = 0, 20 do
						local u = i / 20
						local function between(a: any, b: any): (number, number, number)
							local y1 = map.height(a[1], a[3]) + a[2]
							local y2 = map.height(b[1], b[3]) + b[2]
							return a[1] + (b[1] - a[1]) * u, y1 + (y2 - y1) * u, a[3] + (b[3] - a[3]) * u
						end
						local x, y, z = between(shot.from, shot.to)
						local ax, ay, az = between(shot.at, shot.toAt)
						t.expect(y - map.height(x, z) > 4).toBe(true)
						for k = 0, 9 do
							local v = k / 10
							local px, py, pz = x + (ax - x) * v, y + (ay - y) * v, z + (az - z) * v
							-- (Close by, a hill, a house or a tree fills the picture; far off it is scenery.)
							local near = math.sqrt((px - x) ^ 2 + (pz - z) ^ 2) < 80
							t.expect(not near or py > map.height(px, pz)).toBe(true)
							if near and py - map.height(px, pz) < 28 then
								for _, b in map.BUILDINGS do
									local r = math.max(b.w, b.d) / 2 + 3
									t.expect(math.abs(px - b.x) > r or math.abs(pz - b.z) > r).toBe(true)
								end
								for _, tree in map.TREES do
									t.expect(math.sqrt((px - tree.x) ^ 2 + (pz - tree.z) ^ 2) > 7).toBe(true)
								end
							end
						end
					end
				end
			end)
		end)
		t.it("an ending for every way it ends but leaving", function()
			local key = "valley_road/bridge"
			for _, reason in { "fallen", "crossings", "reserve" } do
				t.expect(#CampaignScenes.ending(key, false, reason) > 0).toBe(true)
			end
			t.expect(#CampaignScenes.ending(key, true, "held") > 0).toBe(true)
			t.expect(#CampaignScenes.ending(key, true, "broken") > 0).toBe(true)
			t.expect(CampaignScenes.ending(key, true, "held", true) ~= CampaignScenes.ending(key, true, "held"))
				.toBe(true)
			t.expect(#CampaignScenes.ending(key, false, "left")).toBe(0)
			t.expect(#CampaignScenes.ending("valley_road/none", true, "held")).toBe(0)
		end)
	end)

	t.describe("Shots", function()
		local shots: { any } = {
			{
				seconds = 2,
				from = { 0, 5, 0 },
				to = { 10, 5, 0 },
				at = { 0, 0, 9 },
				toAt = { 0, 0, 9 },
				lens = 40,
				toLens = 60,
			},
			{
				seconds = 3,
				from = { 0, 5, 0 },
				to = { 0, 5, 0 },
				at = { 0, 0, 9 },
				toAt = { 0, 0, 9 },
				of = "regiment",
			},
		}
		local function flat(): number
			return 1
		end
		local function where(): (number, number)
			return 100, 200
		end
		t.it("which shot is on, and none after the last", function()
			t.expect(Shots.seconds(shots)).toBe(5)
			t.expect((Shots.at(shots, 1.9))).toBe(1)
			local i, into = Shots.at(shots, 2.5)
			t.expect(i).toBe(2)
			t.expect(math.abs(into - 0.5) < 1e-9).toBe(true)
			t.expect((Shots.at(shots, 5))).toBe(nil)
		end)
		t.it("the view goes from one end to the other, on the ground there, from the place it is `of`", function()
			local a, b = Shots.view(shots[1], 0, flat, where), Shots.view(shots[1], 2, flat, where)
			t.expect(a.eye[1]).toBe(0)
			t.expect(a.eye[2]).toBe(6)
			t.expect(a.lens).toBe(40)
			t.expect(b.eye[1]).toBe(10)
			t.expect(b.lens).toBe(60)
			local c = Shots.view(shots[2], 1, flat, where)
			t.expect(c.eye[1]).toBe(100)
			t.expect(c.eye[3]).toBe(200)
			t.expect(c.lens).toBe(Shots.LENS)
		end)
	end)

	t.describe("Shots.fit", function()
		local shot = {
			seconds = 1,
			of = "regiment",
			along = true,
			from = { 0.5, 5, 13 },
			to = { 0.4, 5, 12 },
			at = { 0, 5, 0 },
			toAt = { 0, 5, 0 },
		}
		local function at(x: number, z: number): any
			return function(): (number, number, number?, number?)
				return x, z, 0, 20
			end
		end
		local function map(trees: any): any
			return {
				height = function(): number
					return 0
				end,
				TREES = trees,
				BUILDINGS = {},
			}
		end
		t.it("stays as written in the open, and goes to the other side of a tree", function()
			t.expect(Shots.fit(shot, map({}), at(0, 0)).from[1]).toBe(0.5)
			local turned = Shots.fit(shot, map({ { x = 12, z = 14, s = 1 } }), at(0, 0))
			t.expect(turned.from[1]).toBe(-0.5)
			t.expect(shot.from[1]).toBe(0.5)
		end)
		t.it("a shot of the map stays where it is written", function()
			local fixed = table.clone(shot) :: any
			fixed.of = nil
			t.expect(Shots.fit(fixed, map({ { x = 0, z = 13, s = 1 } }), at(0, 0))).toBe(fixed)
		end)
		t.it("the endings have a clear view at nearly every place men may stand on the two maps", function()
			for key, m in { ["valley_road/bridge"] = Rivercross, ["valley_road/rearguard"] = Pinewood } do
				for _, n in m.NODES :: { any } do
					for _, s in CampaignScenes.LIST[key].won do
						local fitted = Shots.fit(s, m, at(n.x, n.z + 14))
						local v = Shots.view(fitted, 0, m.height, at(n.x, n.z + 14))
						for _, tree in m.TREES :: { any } do
							t.expect((v.eye[1] - tree.x) ^ 2 + (v.eye[3] - tree.z) ^ 2 > 16).toBe(true)
						end
					end
				end
			end
		end)
	end)

	t.describe("Shots along a front", function()
		t.it("x runs to its left and z ahead of it, whichever way it looks; x in halves of its front", function()
			local shot = {
				seconds = 1,
				of = "regiment",
				along = true,
				from = { 1, 5, 10 },
				to = { 1, 5, 10 },
				at = { 0, 0, 0 },
				toAt = { 0, 0, 0 },
			}
			local function flat(): number
				return 0
			end
			local function eye(facing: number): { number }
				return Shots.view(shot, 0, flat, function(): (number, number, number?, number?)
					return 100, 200, facing, 15
				end).eye
			end
			local north, west = eye(0), eye(math.pi / 2)
			t.expect(math.abs(north[1] - 115) < 1e-6 and math.abs(north[3] - 210) < 1e-6).toBe(true)
			t.expect(math.abs(west[1] - 110) < 1e-6 and math.abs(west[3] - 185) < 1e-6).toBe(true)
		end)
	end)

	t.describe("FirstVolley", function()
		t.it("hushed as the enemy comes near, and the music a second after the first muskets", function()
			local m = FirstVolley.new()
			t.expect(FirstVolley.step(m, 0, nil, 0)).toBe(nil)
			t.expect(FirstVolley.step(m, 1, 400, 2)).toBe(nil)
			t.expect(FirstVolley.step(m, 2, 200, 2)).toBe("hush")
			t.expect(FirstVolley.step(m, 5, 180, 2)).toBe(nil)
			t.expect(FirstVolley.step(m, 6, 160, 3)).toBe(nil)
			t.expect(FirstVolley.step(m, 6.5, 160, 4)).toBe(nil)
			t.expect(FirstVolley.step(m, 7.1, 160, 4)).toBe("crash")
			t.expect(FirstVolley.step(m, 9, 100, 9)).toBe(nil)
		end)
		t.it("nobody fires: the music doesn't wait for ever", function()
			local m = FirstVolley.new()
			FirstVolley.step(m, 0, 100, 0)
			t.expect(FirstVolley.step(m, 31, 300, 0)).toBe(nil)
			t.expect(FirstVolley.step(m, 33, 300, 0)).toBe("crash")
		end)
	end)

	t.describe("The cast (Config/SceneCasts)", function()
		t.it("everybody's look can be worn", function()
			for _, who in SceneCasts.LOOKS do
				local clean, why = LookRules.clean(who.look, "Line")
				t.expect(why).toBe(nil)
				t.expect(clean ~= nil and clean.hat == who.look.hat and clean.coat == who.look.coat).toBe(true)
			end
		end)
		t.it("everybody has a look and a clip that exists, and a battle that does", function()
			local function known(who: string): boolean
				return SceneCasts.LOOKS[who] ~= nil or People.LIST[who] ~= nil
			end
			local clips = { shoulder = true, fix = true }
			for _, name in { "drum", "sit", "sit_hurt", "limp", "bundle", "arm_hurt", "lead" } do
				t.expect(OfficerKeys.clips[name] ~= nil).toBe(true)
				clips[name] = true
			end
			for key, cast in SceneCasts.BATTLES do
				t.expect(CampaignScenes.get(key) ~= nil).toBe(true)
				for _, u in cast.column.units do
					if u.kind == "wagon" then
						t.expect(known(u.driver)).toBe(true)
						for _, who in u.ride or {} do
							t.expect(known(who)).toBe(true)
						end
					else
						t.expect(known(u.who)).toBe(true)
						t.expect(u.clip == "" or clips[u.clip] == true).toBe(true)
					end
				end
				for name, scene in cast.scenes do
					local long = Shots.seconds(
						if name == "lost"
							then CampaignScenes.ending(key, false, "fallen")
							else (CampaignScenes.get(key) :: any)[name]
					)
					for _, m in scene.marches or {} do
						t.expect(m.from < m.till and m.till < long).toBe(true)
					end
					for _, c in scene.cast or {} do
						t.expect(known(c.who)).toBe(true)
						t.expect(c.clip == nil or c.clip == "" or clips[c.clip] == true).toBe(true)
					end
				end
			end
		end)
		t.it("the column stays on its road, one stretch behind the other, and is gone by the end", function()
			local spec = SceneCasts.BATTLES["valley_road/bridge"].column
			local path = Column.path(spec.path)
			local seen = 0
			for k = 1, #spec.units do
				for at = 0, 700, 7 do
					local d = Column.along(spec, path, k, at)
					if d then
						seen += 1
						t.expect(d >= 0 and d <= path.long).toBe(true)
					end
				end
				t.expect(Column.along(spec, path, k, 1200)).toBe(nil)
			end
			t.expect(seen > 0).toBe(true)
			local x, z, yaw = Column.at(Column.path({ { 0, 0 }, { 0, 100 } }), 50, 3)
			t.expect(math.abs(x + 3) < 1e-6 and math.abs(z - 50) < 1e-6 and yaw == 0).toBe(true)
		end)
	end)

	t.describe("Moments", function()
		t.it("attacks, places lost and retaken, two minutes left", function()
			local m = Moments.new()
			t.expect(#Moments.step(m, now({}))).toBe(0)
			t.expect(Moments.step(m, now({ wave = 2 }))[1]).toBe("wave2")
			t.expect(#Moments.step(m, now({ wave = 2 }))).toBe(0)
			t.expect(Moments.step(m, now({ wave = 2, fallen = "Broad ford" }))[1]).toBe("fell Broad ford")
			t.expect(Moments.step(m, now({ wave = 2 }))[1]).toBe("retaken")
			t.expect(Moments.step(m, now({ wave = 2, left = 119 }))[1]).toBe("twoMinutes")
			t.expect(#Moments.step(m, now({ wave = 2, left = 118 }))).toBe(0)
		end)
		t.it("friends nearly overrun, and he comes in time: only if he was far off, and each once", function()
			local m = Moments.new()
			local function with(men: number, foe: number, me: number): { string }
				return Moments.step(m, now({ friend = { men = men, full = 40, foe = foe, me = me } }))
			end
			with(40, 300, 380)
			t.expect(#with(15, 200, 380)).toBe(0)
			t.expect(with(15, 60, 380)[1]).toBe("pressed")
			t.expect(#with(12, 60, 200)).toBe(0)
			t.expect(with(11, 60, 90)[1]).toBe("relieved")
			t.expect(#with(10, 60, 380)).toBe(0)
			m = Moments.new()
			with(40, 60, 90)
			t.expect(#with(15, 60, 90)).toBe(0)
		end)
		t.it("the last stand is a later stage's", function()
			local m = Moments.new()
			Moments.step(m, now({ goal = "a", left = 130 }))
			t.expect(#Moments.step(m, now({ goal = "a", left = 70 }))).toBe(1) -- (two minutes)
			Moments.step(m, now({ goal = "b", left = 300 }))
			Moments.step(m, now({ goal = "b", left = 81 }))
			t.expect(Moments.step(m, now({ goal = "b", left = 79 }))[1]).toBe("lastStand")
		end)
		t.it("a new stage: said once, a place given up isn't retaken, two minutes are the new stage's", function()
			local m = Moments.new()
			Moments.step(m, now({ goal = "a", fallen = "Sawmill", left = 1 }))
			local said = Moments.step(m, now({ goal = "b" }))
			t.expect(#said).toBe(1)
			t.expect(said[1]).toBe("stage2")
			t.expect(Moments.step(m, now({ goal = "b", left = 119 }))[1]).toBe("twoMinutes stage2")
		end)
		t.it("worn and filled once each; coming back whole, or another regiment, is neither", function()
			local m = Moments.new()
			Moments.step(m, now({}))
			t.expect(Moments.step(m, now({ men = 19 }))[1]).toBe("worn")
			t.expect(Moments.step(m, now({}))[1]).toBe("filled")
			t.expect(#Moments.step(m, now({ men = 19 }))).toBe(0)
			m = Moments.new()
			Moments.step(m, now({}))
			t.expect(#Moments.step(m, now({ men = 0 }))).toBe(0)
			t.expect(#Moments.step(m, now({}))).toBe(0)
			t.expect(#Moments.step(m, now({ men = 10, regiment = 3 }))).toBe(0)
		end)
	end)

	t.describe("A battle that stood still", function()
		t.it("the client's clock takes the pause at once, but not a late packet", function()
			t.expect(Interpolation.clockOffset(10, 35, 1)).toBe(34)
			t.expect(Interpolation.clockOffset(10, 12, 1) < 10.5).toBe(true)
		end)
	end)
end
