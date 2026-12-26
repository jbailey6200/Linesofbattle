--!strict
-- The campaign's characters among their men (Dec 26: Ward): Render/NamedMan, Anim/NamedClips.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Campaigns = require("../src/shared/Config/Campaigns")
local Drawn = require("./lib/Drawn")
local HandKeys = require("../src/client/Render/Anim/HandKeys")
local NamedClips = require("../src/client/Render/Anim/NamedClips")
local OfficerKeys = require("../src/client/Render/Anim/OfficerKeys")
local People = require("../src/shared/Config/People")
local Scenario = require("../src/shared/Campaign/Scenario")
local StatTiers = require("../src/shared/Config/StatTiers")
local TestKit = require("./lib/TestKit")

local function seen(over: { [string]: any }): any
	local s: any = {
		pose = "stand",
		loaded = 1,
		firedAt = -math.huge,
		formation = "Line",
		moving = false,
		marching = false,
		won = false,
		near = false,
	}
	for k, v in over do
		s[k] = v
	end
	return s
end

-- The same battle with nobody at the colours.
local function without(def: any): any
	local bare = table.clone(def)
	bare.regiments = {}
	for i, r in def.regiments do
		bare.regiments[i] = table.clone(r)
		bare.regiments[i].man = nil
	end
	return bare
end

return function(t: TestKit.Kit)
	t.describe("NamedClips", function()
		t.it("every clip he plays is there, as long as it says", function()
			for clip, seconds in NamedClips.SECONDS do
				local made = (OfficerKeys.clips :: any)[clip] or (HandKeys.clips :: any)[clip]
				t.expect(math.abs(made.seconds - seconds) < 0.03).toBe(true)
			end
		end)
		t.it("he orders what his regiment does", function()
			local m = NamedClips.new()
			local function clip(over: { [string]: any }, now: number): string
				local name = NamedClips.step(m, seen(over), now)
				return name
			end
			t.expect(clip({}, 0)).toBe("hand_off_carry")
			t.expect(clip({ pose = "march", marching = true, moving = true }, 1)).toBe("hand_off_wave")
			t.expect(clip({ pose = "march", marching = true, moving = true }, 5)).toBe("hand_off_carry")
			t.expect(clip({ pose = "makeReady" }, 6)).toBe("hand_off_raise")
			t.expect(clip({ pose = "fire", firedAt = 7 }, 7)).toBe("hand_off_fire")
			t.expect(clip({ pose = "reload", loaded = 0.4, firedAt = 7 }, 12)).toBe("hand_off_carry")
			t.expect(clip({ pose = "reload", loaded = 0.95, firedAt = 7 }, 24)).toBe("hand_off_raise")
			t.expect(clip({ pose = "makeReady", firedAt = 7 }, 28)).toBe("hand_off_carry") -- (his arm tires)
			t.expect(clip({ pose = "makeReady", formation = "Square", firedAt = 7 }, 29)).toBe("hand_off_call")
			t.expect(clip({ pose = "charge", marching = true, moving = true, firedAt = 7 }, 33)).toBe("hand_off_point")
			t.expect(clip({ pose = "charge", marching = true, moving = true, firedAt = 7 }, 36)).toBe("hand_charge")
			t.expect(clip({ pose = "melee", near = true, firedAt = 7 }, 37)).toBe("hand_guard")
			t.expect(clip({ pose = "melee", near = true, firedAt = 7 }, 38)).toBe("hand_cut")
			t.expect(clip({ won = true, firedAt = 7 }, 60)).toBe("hand_off_cheer")
		end)
		t.it("before the colours, in the middle of a square", function()
			local _, z = NamedClips.place("Line", 0, 0)
			t.expect(z < 0).toBe(true)
			local _, inside = NamedClips.place("Square", 0, 8)
			t.expect(inside > 8).toBe(true)
		end)
	end)

	t.describe("A regiment with a character", function()
		t.it("each one named is a person of the campaign", function()
			local n = 0
			for _, campaign in Campaigns.LIST do
				for _, b in campaign.battles do
					for _, r in b.regiments or {} do
						if r.man then
							n += 1
							t.expect(People.LIST[r.man] ~= nil).toBe(true)
							t.expect(Campaigns.man(`{campaign.id}/{b.id}`, r.id)).toBe(r.man)
						end
					end
				end
			end
			t.expect(n).toBe(2)
		end)
		t.it("wins no more for him: the Sim fights the same battle, man for man", function()
			local def = Campaigns.battle("valley_road", "bridge") :: any
			local ends = {}
			for _, d in { def, without(def) } do
				local state = Scenario.start(d, { seed = 7, balance = Balance, statTiers = StatTiers })
				for _ = 1, 1500 do -- (2:30: both crossings under attack)
					Battle.step(state)
				end
				local men = {}
				for _, r in state.regiments do
					table.insert(men, `{r.id}:{r.strength}:{#r.alive}:{math.floor(r.x * 100)}`)
				end
				table.insert(ends, table.concat(men, " "))
			end
			t.expect(ends[1]).toBe(ends[2])
			t.expect(string.find(ends[1], "3:40:42:") == nil).toBe(true) -- (they have been fighting)
		end)
		t.it("he stands before his colours, goes with them, and outlives them all", function()
			local farthest, stood, left = 0, 0, false
			local gone: number? = nil
			Drawn.battle({
				seed = 3,
				seconds = 75,
				least = 1000,
				attributes = { CampaignBattle = "valley_road/bridge" },
				regiments = {
					{ id = 3, side = 1, role = "Line", strength = 12, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, role = "Line", strength = 40, x = 0, z = 130, facing = math.pi },
				},
				orders = {
					{ id = 3, order = { kind = "Move", x = 0, z = 20, facing = 0 } },
					{ id = 2, order = { kind = "Charge", targetId = 3 } },
				},
				drawn = function(views, _, now, world)
					local v = if views[1].id == 3 then views[1] else views[2]
					local n = world.renderer.named(3)
					assert(n, "Ward is there")
					t.expect(world.renderer.named(2)).toBe(nil)
					local st = n.walk
					if st and v.brawl == nil and n.gone == nil then
						local d = math.sqrt((st.x - v.lastX) ^ 2 + (st.z - v.lastZ) ^ 2)
						farthest = math.max(farthest, d)
						if now > 0.5 and now < 1 then
							stood = st.z - v.lastZ
						end
					elseif n.gone then
						left = left or not n.shown
						gone = n.gone
					end
				end,
			})
			t.expect(stood > 2 and stood < 5).toBe(true)
			t.expect(farthest < 14).toBe(true)
			t.expect(gone ~= nil).toBe(true) -- they were all killed
			t.expect(left).toBe(true) -- ... and he went back, on his feet
		end)
	end)
end
