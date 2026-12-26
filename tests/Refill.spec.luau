--!strict
-- Fresh men for a regiment at its camp (Jeremy, Dec 25), and what its player is told.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BattleMode = require("../src/shared/Sim/BattleMode")
local CampaignBattle = require("../src/shared/Campaign/CampaignBattle")
local Campaigns = require("../src/shared/Config/Campaigns")
local FreshMen = require("../src/client/UI/FreshMen")
local HillField = require("../src/shared/Maps/HillField")
local Millfield = require("../src/shared/Maps/Millfield")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local SpawnZone = require("../src/shared/Sim/SpawnZone")
local Strings = require("../src/shared/Strings")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local CAMP = (HillField.CAMPS :: any)[1][1]
local EVERY = Respawn.REFILL.every
local ZONE = SpawnZone.RADIUS

-- Regiment 1 at its camp, an enemy far away. extra: more of regiment 1's spec; bots: 1 is a bot.
local function battle(extra: { [string]: any }?, bots: boolean?): (any, any)
	local one: any = { id = 1, side = 1, strength = 40, x = CAMP.x, z = CAMP.z, facing = 0 }
	for k, v in extra or {} do
		one[k] = v
	end
	local s = Battle.new({
		seed = 1,
		balance = B,
		tickets = 200,
		camps = HillField.CAMPS :: any,
		refill = true,
		spawnZone = ZONE,
		ai = if bots
			then SimpleBots.hook(SimpleBots.new(function(id: number): boolean
				return id ~= 1
			end))
			else nil,
		regiments = {
			one,
			{ id = 2, side = 2, strength = 40, x = 0, z = -CAMP.z, facing = math.pi, holdFire = true } :: any,
		},
	})
	return s, Battle.regiment(s, 1) :: any
end

local function leave(r: any, men: number)
	for slot = 1, r.startingStrength - men do
		RegimentSim.kill(r, slot)
	end
end

local function run(s: any, seconds: number)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(s)
	end
end

return function(t: TestKit.Kit)
	-- Jeremy, Dec 25: "It should be a number of men spawned back per x seconds. Much cleaner."
	t.describe("Fresh men at camp", function()
		t.it("a few join every few seconds until it is whole, where it stands, and no losses are given back", function()
			local s, r = battle()
			leave(r, 30)
			s.tickets[1], s.lost[1] = 190, 10
			run(s, EVERY - 0.5)
			t.expect(r.strength).toBe(30)
			run(s, 1)
			t.expect(r.strength).toBe(32)
			run(s, EVERY)
			t.expect(r.strength).toBe(34)
			run(s, EVERY * 3)
			t.expect(r.strength).toBe(40)
			t.expect(RegimentSim.distance(r.x, r.z, CAMP.x, CAMP.z)).toBeLessThan(1)
			t.expect(s.tickets[1]).toBe(190)
			t.expect(s.lost[1]).toBe(10)
			run(s, EVERY)
			t.expect(r.strength).toBe(40)
			t.expect(r.refillAt).toBe(nil)
		end)

		t.it("they come up from behind to their places", function()
			local s, r = battle()
			run(s, 0.1)
			leave(r, 38)
			run(s, EVERY + 0.2)
			t.expect(r.strength).toBe(40)
			local back = math.huge
			for _, m in r.men do
				back = math.min(back, m.z)
			end
			t.expect(back).toBeLessThan(CAMP.z - 6)
			run(s, 8)
			for slot, p in RegimentSim.worldPositions(r) do
				t.expect(RegimentSim.distance(p.x, p.z, r.men[slot].x, r.men[slot].z)).toBeLessThan(1.5)
			end
		end)

		t.it("anywhere inside the camp's circle, marching too, but not outside it", function()
			local s, r = battle({ z = CAMP.z + ZONE - 10 })
			leave(r, 20)
			Battle.order(s, 1, { kind = "Move", x = CAMP.x, z = CAMP.z, facing = 0 })
			run(s, EVERY * 2 + 0.5)
			t.expect(r.strength).toBe(24)
			s, r = battle({ z = CAMP.z + ZONE + 20 })
			leave(r, 20)
			run(s, EVERY * 4)
			t.expect(r.strength).toBe(20)
		end)

		t.it("has nothing to do with enemies near, and nobody is shot there", function()
			local s, r = battle()
			leave(r, 20)
			local enemy = Battle.regiment(s, 2) :: any
			enemy.x, enemy.z, enemy.men, enemy.holdFire = CAMP.x, CAMP.z + ZONE + 15, nil, false
			run(s, EVERY * 10 + 1)
			t.expect(r.strength).toBe(40)
			t.expect(s.lost[1]).toBe(0)
		end)

		t.it("every unit type, with its own arms, formation of the guns and hold fire", function()
			for role, arms in
				{
					Light = { musket = "wpn_rifle", blade = "side_bayonet" },
					Cavalry = { blade = "side_sabre", pistol = "pist_american" },
					Artillery = { gun = "gun_royal" },
				} :: { [string]: any }
			do
				local s, r = battle({
					role = role,
					strength = 20,
					arms = arms,
					formation = if role == "Artillery" then "Limbered" else nil,
				})
				leave(r, 16)
				r.holdFire = true
				local formation = r.formation
				run(s, EVERY * 4 + 1)
				t.expect(r.strength).toBe(20)
				t.expect(r.arms).toBe(arms)
				t.expect(r.formation).toBe(formation)
				t.expect(r.holdFire).toBe(true)
				t.expect(RegimentSim.distance(r.x, r.z, CAMP.x, CAMP.z)).toBeLessThan(5)
			end
		end)

		t.it("is on in both of the camp's modes; in a campaign battle the scenario sends them itself", function()
			for _, hold in { true, false } do
				local config: any = { balance = B, regiments = {} }
				BattleMode.apply(config, Millfield, TakeAndHold, hold)
				t.expect(config.refill).toBe(true)
				t.expect(config.spawnZone).toBe(ZONE)
				local def = (Campaigns :: any).LIST[1].battles[1]
				config.seed = 1
				CampaignBattle.finish(config, (CampaignBattle.override(def)))
				t.expect(config.refill).toBe(nil)
				t.expect(config.spawnZone).toBe(ZONE)
			end
		end)

		t.it("a bot with few men left goes back for it, unless an enemy is on it", function()
			local s, r = battle({ z = CAMP.z + 200 }, true)
			leave(r, 8)
			local most = 0
			for _ = 1, 100 do
				run(s, 1)
				most = math.max(most, r.strength)
			end
			t.expect(most).toBeGreaterThan(35)
			s, r = battle({ z = CAMP.z + 200 }, true)
			leave(r, 8)
			local enemy = Battle.regiment(s, 2) :: any
			enemy.x, enemy.z, enemy.men = r.x, r.z + 90, nil
			run(s, 5)
			t.expect(r.z).toBeGreaterThan(CAMP.z + 185)
		end)
	end)

	t.describe("FreshMen: what the player is told", function()
		local function now(men: number, joining: boolean?, fixed: boolean?): any
			return { id = 1, men = men, full = 40, joining = joining == true, fixed = fixed == true }
		end
		t.it("says each thing once", function()
			local s = FreshMen.new()
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(19))).toBe("GoBack")
			t.expect(FreshMen.step(s, now(12))).toBe(nil)
			t.expect(FreshMen.step(s, now(12, true))).toBe("Joining")
			t.expect(FreshMen.step(s, now(14, true))).toBe(nil)
			t.expect(FreshMen.step(s, now(40))).toBe("Whole")
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(18))).toBe("GoBack")
			-- Hardly hurt: nothing is said.
			s = FreshMen.new()
			t.expect(FreshMen.step(s, now(38, true))).toBe(nil)
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
		end)
		t.it("says nothing of a wipe-out, nor to a mortar that can't go back", function()
			local s = FreshMen.new()
			t.expect(FreshMen.step(s, now(0))).toBe(nil)
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(10, false, true))).toBe(nil)
		end)
		t.it("has words for each", function()
			for _, key in { "GoBack", "Joining", "JoiningSafe", "Whole" } do
				t.expect(type((Strings.FreshMen :: any)[key])).toBe("string")
			end
		end)
	end)
end
