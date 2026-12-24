--!strict
-- Dec 24, the audit's battle bugs: skirmishers firing blanks at an enemy off to the side, a charge
-- following a regiment that was replaced, and a bot left holding fire, in square or on horseback.
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Respawn = require("../src/shared/Sim/Respawn")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

local function battle(regiments: { any }, extra: { [string]: any }?): any
	local config: any = { seed = 1, balance = B, regiments = regiments }
	for k, v in extra or {} do
		config[k] = v
	end
	return Battle.new(config)
end

-- Steps `seconds`; regiment 1's volleys, and how many of them had nobody firing.
local function run(s: any, seconds: number): (number, number)
	local volleys, blanks = 0, 0
	for _ = 1, math.floor(seconds / B.tickSeconds) do
		for _, e in Battle.step(s) do
			if e.kind == "Volley" and (e :: any).from == 1 then
				volleys += 1
				if (e :: any).shooters == 0 then
					blanks += 1
				end
			end
		end
	end
	return volleys, blanks
end

local function bots(): any
	return SimpleBots.hook(SimpleBots.new(function(): boolean
		return false
	end))
end

return function(t: TestKit.Kit)
	t.describe("Audit fixes in the battle (Dec 24)", function()
		for _, deg in { 50, 60, 75, 89, 100 } do
			t.it(`light infantry turns to an enemy {deg} degrees off and fires no blanks`, function()
				local a = math.rad(deg)
				local s = battle({
					{ id = 1, side = 1, role = "Light", strength = 20, x = 0, z = 0, facing = 0 },
					{
						id = 2,
						side = 2,
						strength = 40,
						x = math.sin(a) * 170,
						z = math.cos(a) * 170,
						facing = a + math.pi,
					},
				})
				s.regiments[2].holdFire = true
				local volleys, blanks = run(s, 120)
				t.expect(blanks).toBe(0)
				t.expect(volleys > 3).toBe(true)
			end)
		end

		t.it("a charge ends when its target is replaced by a fresh regiment", function()
			local camps = { { { x = 0, z = -400, facing = 0 } }, { { x = 0, z = 600, facing = math.pi } } }
			local s = battle({
				{ id = 1, side = 1, role = "Cavalry", strength = 20, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 90, facing = math.pi },
			}, { camps = camps })
			s.regiments[2].holdFire = true
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			for _ = 1, 100 do
				Battle.step(s)
				local c = s.regiments[1].charge
				if c and c.locked then
					break
				end
			end
			t.expect(s.regiments[1].charge ~= nil and s.regiments[1].charge.locked == true).toBe(true)
			t.expect(Respawn.fresh(s, s.regiments[2])).toBe(true)
			t.expect(s.regiments[1].charge).toBe(nil)
			run(s, 20)
			t.expect(s.regiments[1].lockedSince).toBe(nil)
			t.expect(s.regiments[1].z < 150).toBe(true)
		end)

		t.it("a bot taking over a regiment in square with its fire held opens out and shoots", function()
			local s = battle({
				{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 120, facing = math.pi },
			}, { ai = bots() })
			s.regiments[1].formation = "Square"
			s.regiments[1].holdFire = true
			local volleys = run(s, 60)
			t.expect(s.regiments[1].formation).toBe("Line")
			t.expect(s.regiments[1].holdFire).toBe(false)
			t.expect(volleys > 0).toBe(true)
		end)

		t.it("a bot taking over horse charges what comes in reach", function()
			local s = battle({
				{ id = 1, side = 1, role = "Cavalry", strength = 20, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 160, facing = 0 },
			}, { ai = bots() })
			local charged = false
			for _ = 1, 400 do
				Battle.step(s)
				charged = charged or s.regiments[1].charge ~= nil
			end
			t.expect(charged).toBe(true)
		end)
	end)
end
