--!strict
-- Filling up a worn regiment at its camp in multiplayer matches (Jeremy, Dec 25), and what its player is told.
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
local Strings = require("../src/shared/Strings")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local CAMP = (HillField.CAMPS :: any)[1][1]
local WAIT = Respawn.REFILL.seconds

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
		refill = Respawn.REFILL,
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
	t.describe("Filling up at camp", function()
		t.it("makes a regiment under half whole after the wait, where it stands, and gives no losses back", function()
			local s, r = battle()
			leave(r, 19)
			s.tickets[1], s.lost[1] = 179, 21
			run(s, WAIT - 1)
			t.expect(r.strength).toBe(19)
			run(s, 3)
			t.expect(r.strength).toBe(40)
			t.expect(RegimentSim.distance(r.x, r.z, CAMP.x, CAMP.z)).toBeLessThan(1)
			t.expect(s.tickets[1]).toBe(179)
			t.expect(s.lost[1]).toBe(21)
			t.expect(r.refillAt).toBe(nil)
		end)

		t.it("does nothing at half its men, away from its camp, or at the enemy's", function()
			for _, case in
				{
					{ men = 20, z = CAMP.z },
					{ men = 10, z = CAMP.z + Respawn.REFILL.near + 60 },
				}
			do
				local s, r = battle({ z = case.z })
				leave(r, case.men)
				run(s, WAIT * 3)
				t.expect(r.strength).toBe(case.men)
			end
			local s, r = battle({ z = -CAMP.z })
			local enemy = Battle.regiment(s, 2) :: any
			enemy.x, enemy.z, r.holdFire = 0, CAMP.z, true
			leave(r, 10)
			run(s, WAIT * 2)
			t.expect(r.strength).toBe(10)
		end)

		t.it("waits again after a march", function()
			local s, r = battle()
			leave(r, 10)
			run(s, WAIT - 3)
			t.expect(r.refillAt ~= nil).toBe(true)
			Battle.order(s, 1, { kind = "Move", x = CAMP.x + 20, z = CAMP.z, facing = 0 })
			run(s, 2)
			t.expect(r.refillAt).toBe(nil)
			run(s, WAIT - 3)
			t.expect(r.strength).toBe(10)
			run(s, WAIT)
			t.expect(r.strength).toBe(40)
		end)

		-- Jeremy: "It should have nothing to do with enemies close. Obviously they'll just get shot."
		t.it("doesn't mind an enemy near, nor being shot at: the men lost meanwhile are the price", function()
			local s, r = battle()
			leave(r, 19)
			r.holdFire = true
			local enemy = Battle.regiment(s, 2) :: any
			enemy.x, enemy.z, enemy.men, enemy.holdFire = CAMP.x, CAMP.z + 90, nil, false
			run(s, WAIT - 2)
			t.expect(r.strength).toBeLessThan(19)
			t.expect(r.strength).toBeGreaterThan(0)
			t.expect(s.lost[1]).toBeGreaterThan(0)
			run(s, 4)
			t.expect(r.strength).toBeGreaterThan(25)
		end)

		t.it("fills up every unit type, with its own arms, formation of the guns and hold fire", function()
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
				leave(r, 6)
				r.holdFire = true
				local formation, stats = r.formation, r.stats
				run(s, WAIT + 2)
				t.expect(r.strength).toBe(20)
				t.expect(r.role).toBe(role)
				t.expect(r.arms).toBe(arms)
				t.expect(r.formation).toBe(formation)
				t.expect(r.stats).toBe(stats)
				t.expect(r.holdFire).toBe(true)
				-- (The small mortar is not set up forward again, as one coming back to life is.)
				t.expect(RegimentSim.distance(r.x, r.z, CAMP.x, CAMP.z)).toBeLessThan(5)
			end
		end)

		t.it("is on in both of the camp's modes and off in a campaign battle", function()
			for _, hold in { true, false } do
				local config: any = { balance = B, regiments = {} }
				BattleMode.apply(config, Millfield, TakeAndHold, hold)
				t.expect(config.refill).toBe(Respawn.REFILL)
				local def = (Campaigns :: any).LIST[1].battles[1]
				config.seed = 1
				CampaignBattle.finish(config, (CampaignBattle.override(def)))
				t.expect(config.refill).toBe(nil)
			end
		end)

		t.it("a bot with few men left goes back for it, unless an enemy is on it", function()
			local s, r = battle({ z = CAMP.z + 200 }, true)
			leave(r, 8)
			run(s, 60)
			t.expect(r.strength).toBe(40)
			s, r = battle({ z = CAMP.z + 200 }, true)
			leave(r, 8)
			local enemy = Battle.regiment(s, 2) :: any
			enemy.x, enemy.z, enemy.men = r.x, r.z + 90, nil
			run(s, 5)
			t.expect(r.z).toBeGreaterThan(CAMP.z + 185)
		end)
	end)

	t.describe("FreshMen: what the player is told", function()
		local function now(men: number, left: number?, fixed: boolean?): any
			return { id = 1, men = men, full = 40, under = 0.5, left = left, fixed = fixed == true }
		end
		t.it("says each thing once", function()
			local s = FreshMen.new()
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(19))).toBe("GoBack")
			t.expect(FreshMen.step(s, now(12))).toBe(nil)
			t.expect(FreshMen.step(s, now(12, 15))).toBe("Wait")
			t.expect(FreshMen.step(s, now(12, 9))).toBe(nil)
			t.expect(FreshMen.step(s, now(12))).toBe("Broken")
			t.expect(FreshMen.step(s, now(12, 15))).toBe("Wait")
			t.expect(FreshMen.step(s, now(40))).toBe("Whole")
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(18))).toBe("GoBack")
		end)
		t.it("says nothing of a wipe-out, nor to a mortar that can't go back", function()
			local s = FreshMen.new()
			t.expect(FreshMen.step(s, now(0))).toBe(nil)
			t.expect(FreshMen.step(s, now(40))).toBe(nil)
			t.expect(FreshMen.step(s, now(10, nil, true))).toBe(nil)
		end)
		t.it("has words for each", function()
			for _, key in { "GoBack", "Wait", "Broken", "Whole" } do
				t.expect(type((Strings.FreshMen :: any)[key])).toBe("string")
			end
		end)
	end)
end
