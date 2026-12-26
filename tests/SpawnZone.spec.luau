--!strict
-- Spawn protection: the circle round every camp that enemies can't walk into or shoot through (Jeremy, Dec 25).
local Artillery = require("../src/shared/Sim/Artillery")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local CampRings = require("../src/client/Render/CampRings")
local Campaigns = require("../src/shared/Config/Campaigns")
local Charge = require("../src/shared/Sim/Charge")
local GunNames = require("../src/shared/Config/GunNames")
local Ordnance = require("../src/shared/Sim/Ordnance")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Scenario = require("../src/shared/Campaign/Scenario")
local SpawnZone = require("../src/shared/Sim/SpawnZone")
local Strings = require("../src/shared/Strings")
local Targeting = require("../src/shared/Sim/Targeting")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local MAPS: { [string]: any } = {
	Millfield = require("../src/shared/Maps/Millfield"),
	Rivercross = require("../src/shared/Maps/Rivercross"),
	Ridge = require("../src/shared/Maps/Ridge"),
	Pinewood = require("../src/shared/Maps/Pinewood"),
	FrozenLake = require("../src/shared/Maps/FrozenLake"),
}
local RADIUS = SpawnZone.RADIUS
local CAMPS = { { { x = 0, z = -300, facing = 0 } }, { { x = 0, z = 900, facing = math.pi } } }
local CAMP = CAMPS[1][1]

-- Side 1's camp at (0, -300). one: regiment 1 of side 1, two: regiment 2 of side 2 (specs over the usual ones).
local function battle(one: any, two: any): (any, any, any)
	local function spec(id: number, more: any): any
		local out: any = { id = id, side = id, strength = 40, x = CAMP.x, z = CAMP.z, facing = 0 }
		for k, v in more do
			out[k] = v
		end
		return out
	end
	local s = Battle.new({
		seed = 1,
		balance = B,
		tickets = 200,
		camps = CAMPS :: any,
		spawnZone = RADIUS,
		regiments = { spec(1, one), spec(2, two) },
	})
	return s, Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
end

local function run(s: any, seconds: number, each: (() -> ())?)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(s)
		if each then
			each()
		end
	end
end

-- How near any of r's men has come to the camp.
local function nearest(r: any): number
	local best = math.huge
	for slot, m in r.men do
		if r.alive[slot] then
			best = math.min(best, RegimentSim.distance(m.x, m.z, CAMP.x, CAMP.z))
		end
	end
	return best
end

local function count(gun: string?): any
	return { role = "Artillery", strength = 20, arms = { gun = gun }, formation = "Unlimbered" }
end

return function(t: TestKit.Kit)
	t.describe("SpawnZone", function()
		t.it("nobody shoots into the circle, nor out of it", function()
			local s, one, two = battle({}, { z = CAMP.z + RADIUS + 20, facing = math.pi })
			local fired = 0
			run(s, 60, function()
				for _, e in s.events do
					fired += if e.kind == "Volley" then 1 else 0
				end
			end)
			t.expect(one.sheltered).toBe(true)
			t.expect(fired).toBe(0)
			t.expect(one.strength + two.strength).toBe(80)
			-- The same two with no circle.
			s, one, two = battle({}, { z = CAMP.z + RADIUS + 20, facing = math.pi })
			s.spawnZone, one.sheltered = nil, nil
			run(s, 60)
			t.expect(one.strength + two.strength).toBeLessThan(80)
		end)

		t.it("nor guns, howitzers and mortars, and a bomb already in the air spares those who got home", function()
			for _, gun in { "gun_british", "gun_howitzer", "gun_royal" } do
				if GunNames.of(gun) == nil then
					continue
				end
				local more = count(gun)
				more.z, more.facing = CAMP.z + 250, math.pi
				local s, one = battle({}, more)
				run(s, 60)
				t.expect(one.strength).toBe(40)
			end
			local s, one, two = battle({}, { z = CAMP.z + 250, holdFire = true })
			s.bombs = { { from = two.id, x = two.x, z = two.z, at = 0.1, toX = one.x, toZ = one.z, gun = "gun_royal" } }
			run(s, 1)
			t.expect(one.strength).toBe(40)
			t.expect(#Artillery.marks(s, two)).toBe(0)
		end)

		t.it("no aimed fire crosses a circle", function()
			local s, one, two = battle(
				{ x = -RADIUS - 15, facing = math.pi / 2 },
				{ x = RADIUS + 15, facing = -math.pi / 2 }
			)
			t.expect(Targeting.sight(s, one, two)).toBe("blocked")
			s.spawnZone = nil
			table.clear(s.losCache)
			t.expect(Targeting.sight(s, one, two)).toBe("clear")
		end)

		t.it("no enemy walks in: an order into it ends at the edge, one past it goes round", function()
			for _, formation in { "Line", "Column" } do
				local s, _, two = battle(
					{ x = 0, z = CAMP.z },
					{ z = CAMP.z + 250, facing = math.pi, formation = formation }
				)
				Battle.order(s, 2, { kind = "Move", x = CAMP.x, z = CAMP.z, facing = math.pi })
				local least = math.huge
				run(s, 60, function()
					least = math.min(least, nearest(two))
				end)
				t.expect(least).toBeGreaterThan(RADIUS - 0.5)
				t.expect(least).toBeLessThan(RADIUS + 40)
				t.expect(two.move).toBe(nil)
			end
			local map = MAPS.Millfield
			local far = map.CAMPS[1][1]
			local s = Battle.new({
				seed = 1,
				balance = B,
				tickets = 200,
				camps = map.CAMPS,
				spawnZone = RADIUS,
				grid = map.grid(),
				regiments = {
					{ id = 2, side = 2, strength = 40, x = far.x - 150, z = far.z + 10, facing = 0 } :: any,
				},
			})
			local two = Battle.regiment(s, 2) :: any
			Battle.order(s, 2, { kind = "Move", x = far.x + 150, z = far.z + 10, facing = 0 })
			local least = math.huge
			run(s, 150, function()
				least = math.min(least, RegimentSim.distance(two.x, two.z, far.x, far.z))
			end)
			t.expect(least).toBeGreaterThan(RADIUS - 1)
			t.expect(RegimentSim.distance(two.x, two.z, far.x + 150, far.z + 10)).toBeLessThan(5)
		end)

		t.it(
			"nobody charges in, and a charge stops when its target gets home; charging out ends the shelter",
			function()
				local s, one, two = battle({ z = CAMP.z + RADIUS - 20 }, { z = CAMP.z + RADIUS + 20, facing = math.pi })
				local ok, why = Charge.check(s, two, one)
				t.expect(ok).toBe(false)
				t.expect(why).toBe("protected")
				t.expect(((Strings.Belt :: any).ChargeRefused).protected ~= nil).toBe(true)
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				run(s, 0.3)
				t.expect(one.charge ~= nil).toBe(true)
				t.expect(one.sheltered).toBe(nil)

				s, one, two = battle({ z = CAMP.z + RADIUS + 10, holdFire = true }, {
					z = CAMP.z + RADIUS + 110,
					facing = math.pi,
					role = "Cavalry",
					strength = 20,
					holdFire = true,
				})
				Battle.order(s, 2, { kind = "Charge", targetId = 1 })
				run(s, 0.3)
				t.expect(two.charge ~= nil).toBe(true)
				one.z, one.men = CAMP.z + RADIUS - 30, nil
				run(s, 0.3)
				t.expect(two.charge).toBe(nil)
				local least = math.huge
				run(s, 10, function()
					least = math.min(least, nearest(two))
				end)
				t.expect(least).toBeGreaterThan(RADIUS - 0.5)
				t.expect(one.strength).toBe(40)
			end
		)

		t.it("a hand to hand fight at the edge stays outside", function()
			local s, one, two = battle({ z = CAMP.z + RADIUS + 6 }, { z = CAMP.z + RADIUS + 60, facing = math.pi })
			Battle.order(s, 2, { kind = "Charge", targetId = 1 })
			local least = math.huge
			run(s, 12, function()
				least = math.min(least, nearest(two))
			end)
			t.expect(one.strength + two.strength).toBeLessThan(80)
			t.expect(least).toBeGreaterThan(RADIUS - 0.5)
			-- Falling back into the circle ends it: safe from then on.
			local tries = 0
			while not one.sheltered and one.strength > 0 and tries < 40 do
				Battle.order(s, 1, { kind = "Move", x = CAMP.x, z = CAMP.z, facing = 0 })
				run(s, 1)
				tries += 1
			end
			if one.strength > 0 then
				local left = one.strength
				run(s, 20)
				t.expect(one.strength).toBe(left)
				t.expect(one.brawl).toBe(nil)
			end
		end)

		t.it("keeps clear of every point's own circle, on every map and in every campaign battle", function()
			local function clear(name: string, camps: { any }, nodes: { any })
				for _, c in camps do
					for _, n in nodes do
						local d = RegimentSim.distance(c.x, c.z, n.x, n.z) - (n.radius or 60)
						if d < RADIUS then
							error(`{name}: a camp's circle covers a point, {d} studs`)
						end
					end
				end
			end
			for name, map in MAPS do
				clear(name, map.CAMPS[1], map.NODES)
				clear(name, map.CAMPS[2], map.NODES)
			end
			for _, campaign in (Campaigns :: any).LIST do
				for _, def in campaign.battles do
					if not def.planned then
						local s = Scenario.start(def, { seed = 1, balance = B, statTiers = nil } :: any)
						t.expect(s.spawnZone).toBe(RADIUS)
						clear(def.id, (s.camps :: any)[1], (s.hold :: any).nodes)
					end
				end
			end
		end)

		t.it("a mortar too heavy to move sets up outside it", function()
			for _, map in MAPS do
				for _, camp in map.CAMPS[1] do
					for _, gun in { "gun_teninch", "gun_thirteen", "gun_twelve", "gun_royal" } do
						if GunNames.isMortar(gun) then
							local x, z = Ordnance.site(gun, camp.x, camp.z, B, map.grid(), RADIUS + SpawnZone.EDGE)
							t.expect(SpawnZone.at(map.CAMPS[1], RADIUS, x, z)).toBe(nil)
						end
					end
				end
			end
		end)

		t.it("tells the clients its circles, and they lay dashes round each on the ground", function()
			local s = battle({}, { z = 500 })
			local zones: any = SpawnZone.read(SpawnZone.say(s))
			t.expect(zones.radius).toBe(RADIUS)
			t.expect(zones.camps[1][1].z).toBe(-300)
			t.expect(zones.camps[2][1].z).toBe(900)
			s.spawnZone = nil
			t.expect(SpawnZone.read(SpawnZone.say(s))).toBe(nil)
			t.expect(SpawnZone.read("x")).toBe(nil)
			local all = CampRings.dashes(0, 0, RADIUS, 600)
			t.expect(#all).toBeGreaterThan(30)
			for _, d in all do
				t.expect(math.abs(math.sqrt(d.x ^ 2 + d.z ^ 2) - RADIUS)).toBeLessThan(0.01)
			end
			t.expect(#CampRings.dashes(0, -530, RADIUS, 600)).toBeLessThan(#all)
		end)
	end)
end
