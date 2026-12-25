--!strict
-- Dec 24, the fun audit: the camp's bots run to far goals, charge an opening now and then, and each side
-- has one light infantry bot that keeps its distance; the deathmatch loss limit.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Balance :: any

-- Regiments with an odd id are bots, the even ones stand where they are.
local function battle(regiments: { any }, extra: { [string]: any }?): any
	local config: any = {
		seed = 1,
		balance = B,
		regiments = regiments,
		ai = SimpleBots.hook(SimpleBots.new(function(id: number): boolean
			return id % 2 == 0
		end)),
	}
	for k, v in extra or {} do
		config[k] = v
	end
	return Battle.new(config)
end

local function line(id: number, side: number, x: number, z: number, facing: number, role: string?): any
	local men = if role == nil or role == "Line" then 40 else 20
	return { id = id, side = side, role = role, strength = men, x = x, z = z, facing = facing }
end

local function run(s: any, seconds: number, each: ((e: any) -> ())?)
	for _ = 1, math.floor(seconds / B.tickSeconds + 0.5) do
		for _, e in Battle.step(s) do
			if each then
				each(e)
			end
		end
	end
end

local function holdAt(x: number, z: number): any
	return Objectives.new({ { id = 1, name = "Here", primary = true, x = x, z = z } }, TakeAndHold)
end

return function(t: TestKit.Kit)
	t.describe("Bots run to far goals", function()
		t.it("run while the goal is far and they have the wind, then walk", function()
			local s = battle({ line(1, 1, 0, -500, 0) }, { hold = holdAt(0, 0) })
			local r = s.regiments[1]
			run(s, 4)
			t.expect(r.running).toBe(true)
			local least, walkedNear = 100, false
			for _ = 1, 900 do
				Battle.step(s)
				if r.move ~= nil then
					least = math.min(least, r.stamina)
					if math.abs(r.z) < B.bots.runBeyond - 15 then
						walkedNear = walkedNear or not r.running
						t.expect(r.running and s.tick % 10 == 9).toBe(false)
					end
				end
			end
			t.expect(walkedNear).toBe(true)
			t.expect(least).toBeGreaterThan(B.bots.runUntil - 2) -- never blown
			t.expect(RegimentSim.distance(r.x, r.z, 0, 0)).toBeLessThan(TakeAndHold.radius)
		end)

		t.it("walk to a near one", function()
			local s = battle({ line(1, 1, 0, -100, 0) }, { hold = holdAt(0, 0) })
			for _ = 1, 100 do
				Battle.step(s)
				t.expect(s.regiments[1].running).toBe(false)
			end
		end)
	end)

	t.describe("Bots charge an opening, seldom", function()
		local function opening(change: (e: any, r: any, bots: any) -> ()): boolean
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 45, math.pi) }, { ai = false })
			s.ai = nil
			local bots = SimpleBots.new(function(): boolean
				return false
			end)
			s.time = 500
			local r, e = s.regiments[1], s.regiments[2]
			change(e, r, bots)
			return SimpleBots.opening(bots, s, r, e, Targeting.reach(r, e))
		end

		t.it("one that is loading, worn down, or caught from the flank; not a fresh loaded one in front", function()
			t.expect(opening(function() end)).toBe(false)
			t.expect(opening(function(e: any)
				e.reload = 12
			end)).toBe(true)
			t.expect(opening(function(e: any)
				for slot = 1, 26 do
					RegimentSim.kill(e, slot)
				end
			end)).toBe(true)
			t.expect(opening(function(e: any)
				e.facing = math.pi / 2
			end)).toBe(true)
		end)

		t.it("not horse, a square, one too far off, nor with too few men of its own", function()
			t.expect(opening(function(e: any)
				e.reload, e.role = 12, "Cavalry"
			end)).toBe(false)
			t.expect(opening(function(e: any)
				e.reload, e.formation = 12, "Square"
			end)).toBe(false)
			t.expect(opening(function(e: any)
				e.reload, e.z = 12, B.bots.charge.within + 15
			end)).toBe(false)
			t.expect(opening(function(e: any, r: any)
				e.reload = 12
				for slot = 1, 20 do
					RegimentSim.kill(r, slot)
				end
			end)).toBe(false)
		end)

		t.it("nor soon after its own last charge, or another's of its side", function()
			t.expect(opening(function(e: any, _: any, bots: any)
				e.reload, bots.charged[1] = 12, 500 - B.bots.charge.every + 5
			end)).toBe(false)
			t.expect(B.bots.charge.every >= 60).toBe(true)
			local s = battle({ line(1, 1, 0, 0, 0), line(2, 2, 0, 45, math.pi), line(3, 1, 300, 0, 0) })
			local bots = SimpleBots.new(function(): boolean
				return false
			end)
			s.time = 500
			s.regiments[2].reload = 12
			local r, e = s.regiments[1], s.regiments[2]
			t.expect(SimpleBots.opening(bots, s, r, e, 45)).toBe(true)
			bots.charged[3] = 495
			t.expect(SimpleBots.opening(bots, s, r, e, 45)).toBe(false)
		end)
	end)

	t.describe("One light infantry bot a side", function()
		t.it("the last regiment no player has; players keep their own picks", function()
			t.expect(SimpleBots.campRoles(nil, 5))
				.toEqual({ [9] = "Light", [10] = "Light", [7] = "Artillery", [8] = "Artillery" })
			local picks = { [1] = "Cavalry", [2] = "Light", [4] = "Line", [6] = "Line", [8] = "Line", [10] = "Cavalry" }
			local out = SimpleBots.campRoles(picks, 5)
			t.expect(out).toEqual({
				[1] = "Cavalry",
				[2] = "Light",
				[4] = "Line",
				[6] = "Line",
				[8] = "Line",
				[10] = "Cavalry",
				[9] = "Light",
				[7] = "Artillery", -- (three of its side's line are still bots; the other side has none left)
			})
			t.expect(picks[9]).toBe(nil) -- its own table
		end)

		t.it("a side of players keeps none, and its bots are never two", function()
			local s = battle({
				line(1, 1, 0, 0, 0, "Cavalry"),
				line(3, 1, 100, 0, 0, "Light"),
				line(5, 1, 200, 0, 0, "Light"),
				line(2, 2, 0, 500, 0, "Light"),
				line(4, 2, 100, 500, 0),
			})
			local function human(id: number): boolean
				return id == 2
			end
			local by: { [number]: any } = {}
			for _, r in s.regiments do
				by[r.id] = r
			end
			t.expect(SimpleBots.respawnRole(s, by[2], human)).toBe(nil) -- a player's own
			t.expect(SimpleBots.respawnRole(s, by[1], human)).toBe("Line") -- the horse he left
			t.expect(SimpleBots.respawnRole(s, by[3], human)).toBe("Line") -- two are light: one goes
			t.expect(SimpleBots.respawnRole(s, by[4], human)).toBe("Light") -- a player's light doesn't count
		end)

		t.it("comes back as what respawnAs says, with that unit's own weapon", function()
			local s = battle({ line(1, 1, 0, 0, 0, "Cavalry"), line(2, 2, 0, 500, math.pi) }, {
				camps = { { { x = 0, z = -300, facing = 0 } }, { { x = 0, z = 600, facing = math.pi } } },
				respawnAs = function(_: any, r: any): any
					return if r.id == 1 then { role = "Light", strength = 20 } else nil
				end,
			})
			local r = s.regiments[1]
			for slot = 1, 20 do
				RegimentSim.kill(r, slot)
			end
			run(s, 21)
			t.expect(r.role).toBe("Light")
			t.expect(r.weapon).toBe("rifle")
			t.expect(r.formation).toBe("Loose")
			t.expect(r.strength).toBe(20)
		end)

		t.it("shoots from beyond musket range and steps back from a line that comes on", function()
			local s = battle({ line(1, 1, 0, 0, 0, "Light"), line(2, 2, 0, 300, math.pi) }, { hold = holdAt(0, 300) })
			local r, e = s.regiments[1], s.regiments[2]
			local shots, nearest = 0, math.huge
			run(s, 60, function(ev: any)
				if ev.kind == "Volley" and ev.from == 1 then
					shots += 1
					nearest = math.min(nearest, Targeting.reach(r, e))
				end
			end)
			t.expect(shots > 3).toBe(true)
			t.expect(nearest).toBeGreaterThan(B.weapons.musket.effectiveRange)
			Battle.order(s, 2, { kind = "Move", x = r.x, z = r.z, facing = math.pi })
			local least = math.huge
			for _ = 1, 400 do
				Battle.step(s)
				least = math.min(least, Targeting.reach(r, e))
			end
			t.expect(least).toBeGreaterThan(60)
			t.expect(r.z).toBeLessThan(e.z - (B.bots.light.tooNear - 10))
		end)

		t.it("plants its stakes to shoot from when the enemy has horse, and stands behind them", function()
			local s = battle({
				line(1, 1, 0, 0, 0, "Light"),
				line(2, 2, 170, 150, math.pi),
				line(4, 2, 0, 300, math.pi, "Cavalry"),
			})
			local r = s.regiments[1]
			run(s, 30)
			t.expect(r.stakes ~= nil).toBe(true)
			local x, z = r.x, r.z
			Battle.order(s, 4, { kind = "Move", x = 0, z = z + 80, facing = math.pi })
			run(s, 32)
			t.expect(RegimentSim.distance(r.x, r.z, x, z) < 10).toBe(true) -- it didn't run
			local stopped = false
			Battle.order(s, 4, { kind = "Charge", targetId = 1 })
			run(s, 15, function(e: any)
				stopped = stopped or (e.kind == "Charge" and e.what == "bounce")
			end)
			t.expect(stopped).toBe(true)
		end)
		t.it("leaves its stakes for foot that comes near, with horse held off nearer still", function()
			local s = battle({
				line(1, 1, 0, 0, 0, "Light"),
				line(2, 2, 170, 150, math.pi),
				line(4, 2, 0, 300, math.pi, "Cavalry"),
			})
			run(s, 30)
			local r, foot, horse = s.regiments[1], s.regiments[2], s.regiments[3]
			t.expect(r.stakes ~= nil).toBe(true)
			horse.x, horse.z = r.x, r.z + 40
			foot.x, foot.z = r.x, r.z + 60
			run(s, 20)
			t.expect(RegimentSim.distance(r.x, r.z, foot.x, foot.z) > 80).toBe(true)
		end)
		t.it("plants none when the enemy has no horse", function()
			local s = battle({ line(1, 1, 0, 0, 0, "Light"), line(2, 2, 0, 200, math.pi) })
			run(s, 40)
			t.expect(s.regiments[1].stakes).toBe(nil)
			t.expect(s.regiments[1].staking).toBe(nil)
		end)
		t.it("runs from horse, toward its own line", function()
			local s = battle({
				line(1, 1, 0, 0, 0, "Light"),
				line(3, 1, -200, -150, 0),
				line(2, 2, 0, 150, math.pi, "Cavalry"),
			})
			local r = s.regiments[1]
			local before = RegimentSim.distance(r.x, r.z, -200, -150)
			run(s, 12)
			t.expect(r.running or r.stamina < 90).toBe(true)
			t.expect(RegimentSim.distance(r.x, r.z, s.regiments[2].x, s.regiments[2].z)).toBeLessThan(before - 40)
		end)
	end)

	t.describe("The camp's limits", function()
		t.it("deathmatch: 400 men a side, whatever unit types players bring; 15:00", function()
			t.expect(MatchRules.campLosses(5, 40)).toBe(400)
			t.expect(MatchRules.BATTLE_SECONDS).toBe(15 * 60)
		end)

		t.it("under 4 men can't contest a point; 4 can; a banner up stays up beside them", function()
			local function rate(men: number): (boolean, number, number)
				local hold = holdAt(0, 0)
				hold.nodes[1].banner, hold.nodes[1].up, hold.nodes[1].held = 2, 1, true
				local s = battle({ line(2, 1, 0, 0, 0), line(4, 2, 10, 20, math.pi) }, { hold = hold })
				for _, r in s.regiments do
					r.holdFire = true
				end
				for slot = 1, 40 - men do
					RegimentSim.kill(s.regiments[2], slot)
				end
				Objectives.step(s, 0.1)
				local contested, falling = hold.nodes[1].contested, hold.nodes[1].rate
				-- The remnant alone: nothing changes.
				hold.nodes[1].up = 1
				s.regiments[1].x = 500
				Objectives.step(s, 0.1)
				return contested, falling, hold.nodes[1].up
			end
			local contested, falling, alone = rate(3)
			t.expect(contested).toBe(false)
			t.expect(falling).toBeLessThan(0)
			t.expect(alone).toBe(1)
			t.expect((rate(4))).toBe(true)
		end)
	end)
end
