--!strict
-- Standard mode's respawn (Jeremy Dec 22): only a regiment wiped out to the last man comes back.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local HillField = require("../src/shared/Maps/HillField")
local MatchRules = require("../src/shared/Sim/MatchRules")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local TestKit = require("./lib/TestKit")

local B = Balance :: any -- the game's own: morale off, so they stay till they are gone

local function battle(): any
	return Battle.new({
		seed = 1,
		balance = B,
		tickets = 200,
		camps = HillField.CAMPS :: any,
		regiments = {
			{ id = 1, side = 1, strength = 40, x = 0, z = -110, facing = 0, holdFire = true },
			{ id = 2, side = 2, strength = 40, x = 0, z = 60, facing = math.pi, tier = 3 },
			{ id = 3, side = 2, strength = 40, x = 200, z = 110, facing = math.pi },
		},
	})
end

local function wipe(r: any, leave: number)
	for slot = 1, #r.alive - leave do
		RegimentSim.kill(r, slot)
	end
end

local function run(s: any, seconds: number)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(s)
	end
end

return function(t: TestKit.Kit)
	t.describe("Respawn (Dec 22)", function()
		t.it("brings a wiped-out regiment back whole at a camp after 20 s", function()
			local s = battle()
			local r = Battle.regiment(s, 2) :: any
			local stats = r.stats
			for _, o in s.regiments do
				o.holdFire = true
			end
			wipe(r, 0)
			run(s, Respawn.SECONDS - 1)
			t.expect(RegimentSim.isAlive(r)).toBe(false)
			run(s, 1.5)
			t.expect(r.strength).toBe(40)
			t.expect(RegimentSim.isAlive(r)).toBe(true)
			t.expect(math.abs(r.z)).toBeGreaterThan(300)
			t.expect(r.goneAt).toBe(nil)
			t.expect(r.stats).toBe(stats)
			t.expect(Battle.regiment(s, 2)).toBe(r)
		end)

		t.it("never brings back, nor refills, a regiment with a man left", function()
			local s = battle()
			local r = Battle.regiment(s, 2) :: any
			for _, o in s.regiments do
				o.holdFire = true
			end
			wipe(r, 3) -- one soldier and the two colour-bearers
			run(s, Respawn.SECONDS * 2)
			t.expect(r.strength).toBe(1)
			t.expect(r.goneAt).toBe(nil)
		end)

		t.it("a colour party left alone counts as wiped out", function()
			local s = battle()
			local r = Battle.regiment(s, 2) :: any
			for _, o in s.regiments do
				o.holdFire = true
			end
			wipe(r, 2)
			run(s, Respawn.SECONDS + 1)
			t.expect(r.strength).toBe(40)
		end)

		t.it("takes the camp farthest from the enemy, and one that isn't full", function()
			local s = battle()
			local r, enemy = Battle.regiment(s, 2) :: any, Battle.regiment(s, 1) :: any
			enemy.x, enemy.z = 200, 300
			local camp = Respawn.camp(s, r) :: any
			t.expect(camp.x).toBeLessThan(-200)
			local own = Battle.regiment(s, 3) :: any
			own.x, own.z = camp.x, camp.z
			t.expect((Respawn.camp(s, r) :: any).x).toBe(0)
		end)

		t.it("counts losses across respawns and ends on the loss limit, not on a wipe", function()
			local s = battle()
			local watch = MatchRules.newWatch()
			wipe(Battle.regiment(s, 1), 0)
			run(s, 12)
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			s.tickets[1] = 0
			t.expect((MatchRules.outcome(s, watch) :: any).winner).toBe(2)
		end)

		t.it("takes exactly the soldiers lost off the loss limit", function()
			local s = battle()
			local r = Battle.regiment(s, 1) :: any
			r.holdFire = true
			local c = Battle.regiment(s, 2) :: any
			c.holdFire = true
			for _, m in { r, c } do
				m.men = nil
			end
			r.z, c.z = 0, 50 -- within reach of a charge
			Battle.order(s, 2, { kind = "Charge", targetId = 1 })
			run(s, 90)
			t.expect(s.lost[1] + s.lost[2]).toBeGreaterThan(10)
			t.expect(200 - s.tickets[1]).toBe(s.lost[1])
			t.expect(200 - s.tickets[2]).toBe(s.lost[2])
		end)

		t.it("without camps a wiped-out regiment stays gone", function()
			local s = battle()
			s.camps = nil
			local r = Battle.regiment(s, 2) :: any
			wipe(r, 0)
			run(s, Respawn.SECONDS + 5)
			t.expect(RegimentSim.isAlive(r)).toBe(false)
		end)

		t.it("keeps the camps out of musket range of the field between the lines", function()
			for _, side in HillField.CAMPS do
				for _, c in side do
					t.expect(math.abs(c.z)).toBeGreaterThan(110 + B.weapons.musket.effectiveRange)
					t.expect(math.max(math.abs(c.x), math.abs(c.z))).toBeLessThan(HillField.HALF - 40)
				end
			end
		end)
	end)
end
