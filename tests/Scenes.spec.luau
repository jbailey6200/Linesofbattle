--!strict
-- The campaign's scenes and spoken lines (Dec 25): Config/CampaignScenes and Campaign/Moments.
local CampaignScenes = require("../src/shared/Config/CampaignScenes")
local Campaigns = require("../src/shared/Config/Campaigns")
local Interpolation = require("../src/shared/Net/Interpolation")
local Moments = require("../src/shared/Campaign/Moments")
local Pinewood = require("../src/shared/Maps/Pinewood")
local Rivercross = require("../src/shared/Maps/Rivercross")
local Waves = require("../src/shared/Campaign/Waves")
local LookRules = require("../src/shared/Looks/LookRules")
local People = require("../src/shared/Config/People")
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
		t.it("every shot has a line, time to say it, and every line is used", function()
			each(function(_, s, def)
				t.expect(def ~= nil).toBe(true)
				local used: { [string]: boolean } = {}
				local lists = { s.opening, s.won }
				for _, shots in s.lost do
					table.insert(lists, shots)
				end
				for _, shots in lists do
					for _, shot in shots do
						local line = s.lines[shot.line]
						t.expect(line ~= nil).toBe(true)
						t.expect(shot.seconds >= (shot.wait or 0) + line.seconds).toBe(true)
						used[shot.line] = true
					end
				end
				for _, id in s.battle do
					t.expect(s.lines[id] ~= nil).toBe(true)
					used[id] = true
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
					for i = 0, 20 do
						local u = i / 20
						local function between(a: any, b: any): (number, number, number)
							local y1 = map.height(a[1], a[3]) + a[2]
							local y2 = map.height(b[1], b[3]) + b[2]
							return a[1] + (b[1] - a[1]) * u, y1 + (y2 - y1) * u, a[3] + (b[3] - a[3]) * u
						end
						local x, y, z = between(shot.from, shot.to)
						local ax, ay, az = between(shot.at, shot.toAt)
						t.expect(y - map.height(x, z) > 5).toBe(true)
						for k = 0, 9 do
							local v = k / 10
							local px, py, pz = x + (ax - x) * v, y + (ay - y) * v, z + (az - z) * v
							t.expect(py > map.height(px, pz)).toBe(true)
							-- (Close by, a house or a tree fills the picture; far off it is scenery.)
							if math.sqrt((px - x) ^ 2 + (pz - z) ^ 2) < 60 and py - map.height(px, pz) < 28 then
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
			t.expect(#CampaignScenes.ending(key, false, "left")).toBe(0)
			t.expect(#CampaignScenes.ending("valley_road/none", true, "held")).toBe(0)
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
