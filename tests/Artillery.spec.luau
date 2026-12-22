--!strict
local Battle = require("../src/shared/Sim/Battle")
local Combat = require("../src/shared/Sim/Combat")
local Fire = require("../src/shared/Sim/Fire")
local Fixtures = require("./lib/Fixtures")
local Grid = require("../src/shared/Sim/Grid")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- x -300..300, z -300..300. shape(z) gives the ground height.
local function grid(shape: (number) -> number): Grid.Grid
	local g = Grid.new(60, 60, 10, -300, -300)
	Grid.setHeights(g, function(_x: number, z: number): number
		return shape(z)
	end)
	return g
end

local function ridgeAt(zTop: number, top: number): (number) -> number
	return function(z: number): number
		return math.max(0, top * (1 - math.abs(z - zTop) / 40))
	end
end

-- A battery at z = -200 facing +z and an infantry line (holding fire) with its front at targetZ.
local function bombard(g: Grid.Grid?, targetZ: number, seconds: number, gunType: string?): (number, number, number)
	local state = Battle.new({
		seed = 9,
		balance = B,
		grid = g,
		regiments = {
			{
				id = 1,
				side = 1,
				role = "Artillery",
				strength = 20,
				guns = 5,
				gunType = gunType,
				x = 0,
				z = -200,
				facing = 0,
			},
			{ id = 2, side = 2, strength = 80, x = 0, z = targetZ, facing = math.pi },
		},
	})
	Battle.order(state, 2, { kind = "FireMode", holdFire = true })
	local shots, kills = 0, 0
	for _ = 1, math.round(seconds / B.tickSeconds) do
		for _, e in Battle.step(state) do
			if e.kind == "RoundShot" or e.kind == "Shell" then
				shots += 1
			elseif e.kind == "Death" then
				kills += 1
			end
		end
	end
	return shots, kills, if shots > 0 then kills / shots else 0
end

return function(t: TestKit.Kit)
	t.describe("Artillery", function()
		t.it("a standing battery turns toward an enemy outside its arc, and then fires on it (Dec 22)", function()
			local s = Battle.new({
				seed = 2,
				balance = B,
				regiments = {
					{ id = 1, side = 1, role = "Artillery", strength = 20, guns = 5, x = 0, z = 0, facing = -1.2 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 250, facing = math.pi, holdFire = true },
				},
			})
			for _ = 1, math.floor(40 / B.tickSeconds) do
				Battle.step(s)
			end
			local guns = Battle.regiment(s, 1) :: any
			t.expect(math.abs(RegimentSim.angleDiff(guns.facing, 0)) < math.rad(25)).toBe(true)
			t.expect((Battle.regiment(s, 2) :: any).strength).toBeLessThan(80)
		end)

		t.it("fires round shot into a reverse slope at ×0.3 kills, and not into dead ground", function()
			local _, _, open = bombard(nil, 100, 600)
			-- Crest at z = 60; the line 20+ studs behind it, on the far side.
			local shots, _, reverse = bombard(grid(ridgeAt(60, 14)), 82, 600)
			t.expect(shots).toBeGreaterThan(0)
			t.expect(reverse / open).toBeNear(0.3, 0.12)
			-- Dead ground: a bank about 6 studs in front of the target hides it (crest under 10 studs away).
			local fold = grid(function(z: number): number
				-- A bank topping out at z = 80, then a sunken road (z 90..100) the target stands in.
				return if z == 80 then 9 elseif z >= 90 and z <= 100 then -6 else 0
			end)
			local deadShots = bombard(fold, 84.75, 120)
			t.expect(deadShots).toBe(0)
		end)

		t.it("howitzers reach dead ground (×0.7) and reverse slopes", function()
			local fold = grid(function(z: number): number
				-- A bank topping out at z = 80, then a sunken road (z 90..100) the target stands in.
				return if z == 80 then 9 elseif z >= 90 and z <= 100 then -6 else 0
			end)
			local shots, kills = bombard(fold, 84.75, 300, "howitzer")
			t.expect(shots).toBeGreaterThan(0)
			t.expect(kills).toBeGreaterThan(0)
			local s2 = bombard(grid(ridgeAt(60, 14)), 82, 120, "howitzer")
			t.expect(s2).toBeGreaterThan(0)
		end)

		t.it("a shell kills at most 8, never inside 80 studs, and never a bearer while soldiers live", function()
			local rng = Rng.new(5)
			local target = Fixtures.regiment(2, 2, 0, 0, 0)
			local bearerDeaths, most = 0, 0
			for _ = 1, 10000 do
				local victims = Combat.shell(0, 300, target, rng, B, { errorMult = 0.2 }) :: { number }
				most = math.max(most, #victims)
				for _, slot in victims do
					local had = target.strength > 0
					RegimentSim.kill(target, slot)
					if RegimentSim.isBearer(target, slot) and had then
						bearerDeaths += 1
					end
				end
				if target.strength == 0 then
					target = Fixtures.regiment(2, 2, 0, 0, 0)
				end
			end
			t.expect(most <= 8).toBe(true)
			t.expect(bearerDeaths).toBe(0)
			t.expect(Combat.shell(0, 60, Fixtures.regiment(2, 2, 0, 0, 0), rng, B)).toBe(nil)
			-- Round shot has a 30-stud minimum.
			t.expect(Combat.roundShot(0, 20, Fixtures.regiment(2, 2, 0, 0, 0), rng, B)).toBe(nil)
		end)

		t.it("a gun 6+ studs above its target reaches 20% further", function()
			local function shotsAt(raise: number): number
				local g = grid(function(z: number): number
					return if z < -150 then raise else 0
				end)
				return (bombard(g, 245, 60)) -- target center about 446 studs away
			end
			t.expect(shotsAt(0)).toBe(0)
			t.expect(shotsAt(8)).toBeGreaterThan(0)
		end)
	end)

	t.describe("Height and partial defilade", function()
		t.it("fire downhill hits +10%, uphill -10%", function()
			local g = grid(function(z: number): number
				return if z < 50 then 8 else 0
			end)
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = g,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
				},
			})
			local a, b = Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any
			t.expect(Fire.heightMult(state, a, b)).toBe(1.1)
			t.expect(Fire.heightMult(state, b, a)).toBe(0.9)
		end)

		t.it("counts the front-rank men whose own sight line is partial", function()
			-- A low bank in front of the left half of the target only.
			local g = Grid.new(60, 60, 10, -300, -300)
			-- R7: the line is now ~200 studs wide; its far-left men's sight lines cross the bank at a
			-- slant, and a one-corner ridge was thin enough for the sight-line samples to step over
			-- it. A bank three corners deep (z 70..90) is solid for every man.
			for i = 0, 30 do
				for j = 37, 39 do
					Grid.setCorner(g, i, j, 3.5) -- z = 70..90, x -300..0
				end
			end
			local state = Battle.new({
				seed = 1,
				balance = B,
				grid = g,
				regiments = {
					{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
				},
			})
			local share =
				Targeting.partialShare(state, Battle.regiment(state, 1) :: any, Battle.regiment(state, 2) :: any)
			t.expect(share).toBeNear(0.5, 0.15)
		end)
	end)
end
