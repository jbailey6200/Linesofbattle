--!strict
-- The river (Jeremy, Dec 25: a bot crossed where nobody can and stood underwater). Charges, routs, fights hand
-- to hand and a line's spots all keep out of deep water; fords and bridges are crossed as before.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Brawl = require("../src/shared/Sim/Brawl")
local Charge = require("../src/shared/Sim/Charge")
local Grid = require("../src/shared/Sim/Grid")
local Locomotion = require("../src/shared/Sim/Locomotion")
local StatTiers = require("../src/shared/Config/StatTiers")
local Strings = require("../src/shared/Strings")
local TestKit = require("./lib/TestKit")
local Water = require("../src/shared/Sim/Water")

local FrozenLake = require("../src/shared/Maps/FrozenLake")
local Millfield = require("../src/shared/Maps/Millfield")
local Pinewood = require("../src/shared/Maps/Pinewood")
local Ridge = require("../src/shared/Maps/Ridge")
local Rivercross = require("../src/shared/Maps/Rivercross") :: any
local GRID = Rivercross.grid()
local PI = math.pi

-- { id, x, z, facing, role?, formation? }; odd ids are side 1.
local function battle(regiments: { any }, spawns: any?): any
	local specs = {}
	for _, r in regiments do
		local role = r.role or "Line"
		table.insert(specs, {
			id = r.id,
			side = if r.id % 2 == 1 then 1 else 2,
			role = role,
			strength = if role == "Line" then 40 else 20,
			x = r.x,
			z = r.z,
			facing = r.facing,
			formation = r.formation,
		})
	end
	return Battle.new({
		seed = 5,
		balance = Balance,
		statTiers = StatTiers,
		tickets = 400,
		regiments = specs,
		grid = GRID,
		spawns = spawns,
	} :: any)
end

-- Runs it and counts regiments' middles and living men in deep water, over every tick.
local function wet(s: any, seconds: number, each: (() -> ())?): number
	local n = 0
	while s.time < seconds do
		Battle.step(s)
		for _, r in s.regiments do
			if r.strength > 0 then
				n += if Water.at(GRID, r.x, r.z) then 1 else 0
				for slot, m in r.men or {} do
					n += if r.alive[slot] and Water.at(GRID, m.x, m.z) then 1 else 0
				end
			end
		end
		if each then
			each()
		end
	end
	return n
end

return function(t: TestKit.Kit)
	t.describe("Water", function()
		t.it("knows the river from its fords and bridges", function()
			t.expect(Water.at(GRID, 0, 0)).toBe(true)
			for _, c in { { -190, 0 }, { 190, 0 }, { -440, 0 }, { 440, 0 }, { 0, 60 } } do
				t.expect(Water.at(GRID, c[1], c[2])).toBe(false)
			end
			t.expect(Water.between(GRID, 0, -60, 0, 60)).toBe(true)
			t.expect(Water.between(GRID, 190, -60, 190, 60)).toBe(false)
			t.expect(Water.at(nil, 0, 0)).toBe(false)
		end)

		t.it("is only at Rivercross: no other map has any", function()
			for _, map in { Millfield, Ridge, Pinewood, FrozenLake } :: { any } do
				t.expect(table.find(map.grid().terrain, "river")).toBe(nil)
			end
		end)

		t.it("gives the nearest bank, from anywhere in it", function()
			for x = -600, 600, 37 do
				for z = -28, 28, 7 do
					local bx, bz = Water.bank(GRID, x, z)
					t.expect(Water.at(GRID, bx, bz)).toBe(false)
				end
			end
		end)

		t.it("a step along it slides on the bank, and never ends in it", function()
			local x, z = Water.step(GRID, 0, -31, 3, -28)
			t.expect(x).toBe(3)
			t.expect(z).toBe(-31)
			local px, pz = Water.step(GRID, 190, -10, 190, 0)
			t.expect(px).toBe(190)
			t.expect(pz).toBe(0)
		end)
	end)

	t.describe("Nobody goes into the river", function()
		t.it("a charge across it is refused, and says why", function()
			local s = battle({
				{ id = 1, x = 0, z = -45, facing = 0, role = "Cavalry" },
				{ id = 2, x = 0, z = 45, facing = PI },
			})
			Battle.step(s)
			local ok, why = Charge.check(s, Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any)
			t.expect(ok).toBe(false)
			t.expect(why).toBe("water")
			t.expect((Strings.Belt :: any).ChargeRefused.water ~= nil).toBe(true)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			t.expect(wet(s, 15)).toBe(0)
		end)

		t.it("a charge through the ford goes in", function()
			local s = battle({
				{ id = 1, x = 190, z = -45, facing = 0, role = "Cavalry" },
				{ id = 2, x = 190, z = 45, facing = PI },
			})
			Battle.step(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local fought = false
			local n = wet(s, 15, function()
				fought = fought or (Battle.regiment(s, 1) :: any).brawl ~= nil
			end)
			t.expect(fought).toBe(true)
			t.expect(n).toBe(0)
		end)

		t.it("a fight beside the bridge stays on the bank", function()
			local s = battle({
				{ id = 1, x = -150, z = -48, facing = PI / 2 },
				{ id = 2, x = -100, z = -42, facing = -PI / 2 },
			})
			Battle.step(s)
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local fought = false
			local n = wet(s, 40, function()
				fought = fought or (Battle.regiment(s, 1) :: any).brawl ~= nil
			end)
			t.expect(fought).toBe(true)
			t.expect(n).toBe(0)
		end)

		t.it("a man fighting keeps out of it, drawn or counted", function()
			local a = Brawl.newFighter(1, 1, 1, Locomotion.new(0, -32, 0, false), 11, false, 0, false)
			local b = Brawl.newFighter(2, 1, 2, Locomotion.new(0, 32, PI, false), 11, false, 0, false)
			for k = 1, 100 do
				Brawl.step({ a, b }, 0.1, k * 0.1, {}, nil, GRID)
				t.expect(Water.at(GRID, a.pos.x, a.pos.z) or Water.at(GRID, b.pos.x, b.pos.z)).toBe(false)
			end
		end)

		t.it("a rout runs for the bridge and gets home", function()
			local s = battle(
				{ { id = 1, x = -60, z = 90, facing = 0 }, { id = 2, x = 500, z = 500, facing = 0 } },
				{ [1] = { x = -60, z = -200 }, [2] = { x = 500, z = 500 } }
			)
			Battle.step(s)
			local home = false
			local n = wet(s, 60, function()
				local r = Battle.regiment(s, 1) :: any
				r.morale, r.moraleState = 0, "Broken"
				home = home or r.z < -150
			end)
			t.expect(n).toBe(0)
			t.expect(home).toBe(true)
		end)

		t.it("a line drawn up along the bank stands on the bank", function()
			local s = battle({ { id = 1, x = 0, z = -35, facing = PI / 2 }, { id = 2, x = 500, z = 500, facing = 0 } })
			t.expect(wet(s, 10)).toBe(0)
		end)
	end)
end
