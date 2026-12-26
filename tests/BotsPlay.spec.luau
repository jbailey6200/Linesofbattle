--!strict
-- The bots of Dec 25: over rivers, round their own guns, close on a remnant, with the player, in square for horse;
-- and spawn protection that runs out in a deathmatch.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
local SpawnZone = require("../src/shared/Sim/SpawnZone")
local StatTiers = require("../src/shared/Config/StatTiers")
local TestKit = require("./lib/TestKit")

local Rivercross = require("../src/shared/Maps/Rivercross") :: any
local PI = math.pi

-- regiments: { { id, x, z, facing, role?, strength? } }; odd ids are side 1. human: ids no bot commands.
local function battle(regiments: { any }, human: { [number]: boolean }?, more: any?): (any, any)
	local bots = SimpleBots.new(function(id: number): boolean
		return human ~= nil and human[id] == true
	end)
	local specs = {}
	for _, r in regiments do
		local role = r.role or "Line"
		table.insert(specs, {
			id = r.id,
			side = if r.id % 2 == 1 then 1 else 2,
			role = role,
			strength = r.strength or (if role == "Line" then 40 else 20),
			x = r.x,
			z = r.z,
			facing = r.facing,
			arms = SimpleBots.arms(r.id, role),
		})
	end
	local config: any = {
		seed = 3,
		balance = Balance,
		statTiers = StatTiers,
		tickets = 400,
		regiments = specs,
		ai = function(state)
			SimpleBots.step(bots, state)
		end,
	}
	for k, v in more or {} do
		config[k] = v
	end
	return Battle.new(config), bots
end

local function run(s: any, seconds: number, each: (() -> boolean?)?): boolean
	local till = s.time + seconds
	while s.time < till do
		Battle.step(s)
		if each and each() then
			return true
		end
	end
	return false
end

return function(t: TestKit.Kit)
	t.describe("Bots", function()
		t.it("cross the river at Rivercross to fight a deathmatch", function()
			local s = battle({
				{ id = 1, x = 0, z = -110, facing = 0 },
				{ id = 2, x = 0, z = 110, facing = PI },
			}, nil, { obstacles = Rivercross.obstacles(), grid = Rivercross.grid() })
			run(s, 240)
			local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			t.expect(a.strength + b.strength < 70).toBe(true)
		end)

		t.it("go round their own guns instead of standing behind them", function()
			local s = battle({
				{ id = 1, x = 0, z = 0, facing = 0 },
				{ id = 3, x = 0, z = 60, facing = 0, role = "Artillery" },
				{ id = 2, x = 0, z = 900, facing = PI },
			}, { [1] = true, [2] = true, [3] = true })
			local guns = Battle.regiment(s, 3) :: any
			guns.formation = "Unlimbered"
			Battle.order(s, 1, { kind = "Move", x = 0, z = 250, facing = 0 })
			local past = run(s, 90, function()
				return (Battle.regiment(s, 1) :: any).z > 150
			end)
			t.expect(past).toBe(true)
		end)

		t.it("close right up when one of the two is a remnant", function()
			local s = battle({
				{ id = 1, x = 0, z = 0, facing = 0 },
				{ id = 2, x = 0, z = 140, facing = PI, strength = 10 },
			}, { [2] = true })
			local near = math.huge
			run(s, 40, function()
				local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
				if b.strength > 0 then
					near = math.min(near, RegimentSim.distance(a.x, a.z, b.x, b.z))
				end
				return b.strength == 0
			end)
			local left = (Battle.regiment(s, 2) :: any).strength
			t.expect(near < 85 or left == 0).toBe(true)
		end)
	end)

	t.describe("A bot goes with the player", function()
		t.it("marches beside him, and stays when he stands", function()
			local s, bots = battle({
				{ id = 1, x = 0, z = 0, facing = 0 },
				{ id = 3, x = 150, z = -40, facing = 0 },
				{ id = 5, x = 400, z = -40, facing = 0 },
				{ id = 2, x = 0, z = 1500, facing = PI },
			}, { [1] = true, [2] = true })
			Battle.order(s, 1, { kind = "Move", x = -200, z = 200, facing = 0 })
			run(s, 75)
			local me, mate = Battle.regiment(s, 1) :: any, Battle.regiment(s, 3) :: any
			t.expect(bots.mates[1]).toBe(3)
			t.expect(RegimentSim.distance(me.x, me.z, mate.x, mate.z) < 130).toBe(true)
			t.expect(math.abs(RegimentSim.angleDiff(me.facing, mate.facing)) < 0.3).toBe(true)
		end)

		t.it("shoots at the regiment he picked, not the nearest", function()
			local s, bots = battle({
				{ id = 1, x = 0, z = 0, facing = 0 },
				{ id = 3, x = 62, z = 0, facing = 0 },
				{ id = 2, x = -20, z = 125, facing = PI },
				{ id = 4, x = 80, z = 118, facing = PI },
			}, { [1] = true, [2] = true, [4] = true })
			local me, mate = Battle.regiment(s, 1) :: any, Battle.regiment(s, 3) :: any
			me.assignedTargetId = 2
			run(s, 3)
			t.expect(bots.mates[1]).toBe(3)
			t.expect(mate.assignedTargetId).toBe(2)
		end)
	end)

	t.describe("Square for horse", function()
		t.it("a line bot forms it when horse rides at it, and opens again when they are gone", function()
			local s = battle({
				{ id = 1, x = 0, z = 0, facing = 0 },
				{ id = 2, x = 0, z = 260, facing = PI, role = "Cavalry" },
			}, { [2] = true })
			local foot, horse = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			Battle.order(s, 2, { kind = "Move", x = 0, z = 0, facing = PI })
			local formed = run(s, 12, function()
				return (foot.formingTo or foot.formation) == "Square"
			end)
			t.expect(formed).toBe(true)
			Battle.order(s, 2, { kind = "Move", x = 0, z = 900, facing = 0 })
			local open = run(s, 60, function()
				return horse.z > 400 and foot.formingTo == nil and foot.formation == "Line"
			end)
			t.expect(open).toBe(true)
		end)
	end)

	t.describe("Spawn protection in a deathmatch", function()
		local function camp(shelter: number?): (any, any)
			local s = battle({
				{ id = 1, x = 0, z = -300, facing = 0 },
				{ id = 2, x = 0, z = 1200, facing = PI },
			}, { [1] = true, [2] = true }, {
				camps = { { { x = 0, z = -300, facing = 0 } }, { { x = 0, z = 1200, facing = PI } } },
				spawnZone = SpawnZone.RADIUS,
				shelterSeconds = shelter,
			})
			return s, Battle.regiment(s, 1) :: any
		end
		t.it("runs out for a whole regiment that sits in its camp, and is back once it has left", function()
			local s, r = camp(SpawnZone.LINGER)
			run(s, SpawnZone.LINGER - 2)
			t.expect(r.sheltered == true).toBe(true)
			run(s, 4)
			t.expect(r.lapsed == true and not r.sheltered).toBe(true)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -100, facing = 0 })
			run(s, 60)
			t.expect(not r.lapsed).toBe(true)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -300, facing = 0 })
			run(s, 60)
			t.expect(r.sheltered == true).toBe(true)
		end)
		t.it("never runs out anywhere else", function()
			local s, r = camp(nil)
			run(s, SpawnZone.LINGER * 2)
			t.expect(r.sheltered == true and not r.lapsed).toBe(true)
		end)
	end)
end
