--!strict
-- Light infantry (Jeremy Dec 23: "maybe if we make the light infantry, which are susceptible to cavalry
-- and infantry charges but have a further range and spread out.. it'll give cav a Job?"): Loose order,
-- the rifle fired man by man, weak to charges horse and foot, passable to friends, and the Take and
-- Hold roster's foot paired with the horse.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Battle = require("../src/shared/Sim/Battle")
local BrawlSim = require("../src/shared/Sim/BrawlSim")
local Collisions = require("../src/shared/Sim/Collisions")
local Combat = require("../src/shared/Sim/Combat")
local Fixtures = require("./lib/Fixtures")
local Formations = require("../src/shared/Sim/Formations")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local OrderRules = require("../src/shared/Net/OrderRules")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")
local Visibility = require("../src/shared/Sim/Visibility")

local B = Fixtures.balance :: any

local function battle(specs: { any }, seed: number?): any
	return Battle.new({ seed = seed or 1, balance = B, regiments = specs })
end

local function count(positions: { [number]: any }, slots: number): number
	local n = 0
	for i = 1, slots do
		if positions[i] then
			n += 1
		end
	end
	return n
end

local function losses(r: any): number
	return r.startingStrength - r.strength
end

return function(t: TestKit.Kit)
	t.describe("Light infantry: Loose order", function()
		t.it("lays 40 men in two staggered ranks about 10 studs apart, scattered a little", function()
			local mask = Formations.fullMask(40)
			local files = Formations.defaultFiles("Loose", 40)
			t.expect(files).toBe(20)
			local p = Formations.layout("Loose", files, mask)
			t.expect(count(p, 42)).toBe(42)
			local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
			local nearest = math.huge
			for i = 1, 40 do
				minX, maxX = math.min(minX, p[i].x), math.max(maxX, p[i].x)
				minZ, maxZ = math.min(minZ, p[i].z), math.max(maxZ, p[i].z)
				for j = i + 1, 40 do
					nearest = math.min(nearest, math.sqrt((p[i].x - p[j].x) ^ 2 + (p[i].z - p[j].z) ^ 2))
				end
			end
			-- 20 files 10 apart (±2 of scatter): about 190 studs of front, a line of 40 is 95.
			t.expect(maxX - minX).toBeGreaterThan(180)
			t.expect(maxX - minX).toBeLessThan(205)
			t.expect(minZ).toBeNear(0, 0.01) -- nobody ahead of the front
			t.expect(maxZ).toBeGreaterThan(Formations.LOOSE_RANK - 2.01)
			-- Two ranks; as in a line, the colours take two places in the front, so two men stand behind.
			local behind = 0
			for i = 1, 40 do
				if p[i].z > Formations.LOOSE_RANK + 2.01 then
					behind += 1
				end
			end
			t.expect(behind <= 2).toBe(true)
			t.expect(nearest).toBeGreaterThan(4) -- spread out: nobody within a man's width or two
			-- Scattered: not every man of the front rank stands on the same line.
			local zs: { [number]: boolean } = {}
			for i = 1, 20 do
				zs[math.round(p[i].z * 10)] = true
			end
			local distinct = 0
			for _ in zs do
				distinct += 1
			end
			t.expect(distinct).toBeGreaterThan(5)
		end)

		t.it("is the same every time, and the two sides stand as each other's mirror", function()
			local a = Formations.layout("Loose", 20, Formations.fullMask(40))
			local b = Formations.layout("Loose", 20, Formations.fullMask(40))
			t.expect(a).toEqual(b)
			local south = Fixtures.regiment(1, 1, 0, -100, 0, { role = "Light", strength = 40 })
			local north = Fixtures.regiment(2, 2, 0, 100, math.pi, { role = "Light", strength = 40 })
			t.expect(south.formation).toBe("Loose")
			local ps, pn = RegimentSim.worldPositions(south), RegimentSim.worldPositions(north)
			for i = 1, 42 do
				t.expect(pn[i].x).toBeNear(-ps[i].x, 1e-6)
				t.expect(pn[i].z).toBeNear(-ps[i].z, 1e-6)
			end
		end)

		t.it("closes ranks like a line: narrower, never gappy", function()
			local mask = Formations.fullMask(40)
			for i = 1, 20 do
				mask[i * 2] = false
			end
			local p = Formations.layout("Loose", 20, mask, 2)
			t.expect(count(p, 42)).toBe(22)
			t.expect(Formations.width(p, 42)).toBeLessThan(120)
		end)

		t.it("is light infantry's own order: Loose and Column, no square and no close line", function()
			local s = battle({ { id = 1, side = 1, role = "Light", strength = 40, x = 0, z = 0, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.formation).toBe("Loose")
			t.expect(r.weapon).toBe("rifle")
			local ctx = { state = s, regimentId = 1, originX = 0, originZ = 0, halfSize = 1600 }
			local function allowed(name: string): boolean
				local arg = table.find(SnapshotCodec.FORMATIONS, name) :: number
				local order = OrderRules.toSim({ kind = "Formation", x = 0, z = 0, arg = arg }, ctx)
				return order ~= nil
			end
			t.expect(allowed("Loose")).toBe(true)
			t.expect(allowed("Column")).toBe(true)
			t.expect(allowed("Square")).toBe(false)
			t.expect(allowed("Line")).toBe(false)
		end)

		t.it("a dragged-out width stays Loose, and a column opens back into Loose", function()
			local s = battle({ { id = 1, side = 1, role = "Light", strength = 40, x = 0, z = 0, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			Battle.order(s, 1, { kind = "Move", x = 0, z = 40, facing = 0, files = 14 } :: any)
			t.expect(r.formation).toBe("Loose")
			t.expect(Formations.openFor("Light")).toBe("Loose")
			t.expect(Formations.openFor("Line")).toBe("Line")
		end)
	end)

	t.describe("Light infantry: the rifle", function()
		t.it("outranges the musket and loads slower", function()
			local rifle, musket = B.weapons.rifle, B.weapons.musket
			t.expect(rifle.maxRange).toBeGreaterThan(musket.maxRange + 40)
			t.expect(rifle.effectiveRange).toBeGreaterThan(musket.effectiveRange + 40)
			t.expect(rifle.reload).toBeGreaterThan(musket.reload)
		end)

		t.it("fires aimed shots a few men at a time, from beyond musket range", function()
			local s = battle({
				{ id = 1, side = 1, role = "Light", strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 200, facing = math.pi, holdFire = true },
			})
			local shots, groups, maxGroup = 0, 0, 0
			for _ = 1, 300 do
				for _, e in Battle.step(s) do
					if e.kind == "Volley" and e.from == 1 then
						groups += 1
						shots += e.shooters
						maxGroup = math.max(maxGroup, e.shooters)
					end
				end
			end
			-- 30 s at 190+ studs (beyond the musket's 150): a group about every 6 s (a 60 s rifle
			-- reload since Dec 24), 4 men at most.
			t.expect(groups).toBeGreaterThan(3)
			t.expect(maxGroup <= B.volley.skirmishGroup).toBe(true)
			t.expect(shots).toBeGreaterThan(14)
			t.expect(losses(Battle.regiment(s, 2))).toBeGreaterThan(0)
		end)

		t.it("Loose takes about half the musket hits a line does, or fewer", function()
			local function hits(formation: string): number
				local total = 0
				for seed = 1, 60 do
					local shooter = Fixtures.regiment(1, 1, 0, 0, 0, { strength = 40 })
					local target = Fixtures.regiment(2, 2, 0, 100, math.pi, { role = "Light", strength = 40 })
					target.formation = formation :: any
					target.files = Formations.defaultFiles(formation :: any, 40)
					total += Combat.volley(shooter, target, Rng.new(seed), B).hits
				end
				return total
			end
			local line, loose = hits("Line"), hits("Loose")
			t.expect(line).toBeGreaterThan(60)
			t.expect(loose).toBeLessThan(line * 0.6)
		end)
	end)

	t.describe("Light infantry: charged", function()
		local function chance(attacker: string, formation: string): number
			local s = battle({
				{ id = 1, side = 1, role = attacker, strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, role = "Light", strength = 40, x = 0, z = 60, facing = math.pi },
			})
			local a, foot = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			foot.formation = formation
			a.charge = { runup = 60 }
			return BrawlSim.impactChance(s, a, foot, true)
		end

		t.it("horse and foot alike strike men in Loose far harder than a line", function()
			t.expect(chance("Cavalry", "Loose")).toBeGreaterThan(chance("Cavalry", "Line") * 1.4)
			t.expect(chance("Line", "Loose")).toBeGreaterThan(chance("Line", "Line") * 1.4)
		end)

		t.it("skirmishers strike back weakly", function()
			local s = battle({
				{ id = 1, side = 1, role = "Light", strength = 40, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 60, facing = math.pi },
			})
			local light = Battle.regiment(s, 1) :: any
			light.charge = { runup = 60 }
			local loose = BrawlSim.impactChance(s, light, Battle.regiment(s, 2) :: any, true)
			light.formation = "Column"
			local column = BrawlSim.impactChance(s, light, Battle.regiment(s, 2) :: any, true)
			t.expect(loose).toBeNear(column * B.melee.loose, 1e-6)
		end)

		t.it("a horse charge wrecks Loose foot: many more fall than from a line", function()
			local function charged(role: string): number
				local total = 0
				for seed = 1, 6 do
					local s = battle({
						{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
						{
							id = 2,
							side = 2,
							role = role,
							strength = 40,
							x = 0,
							z = 100,
							facing = math.pi,
							holdFire = true,
						},
					}, seed)
					Battle.order(s, 1, { kind = "Charge", targetId = 2 })
					for _ = 1, 100 do
						Battle.step(s)
					end
					total += losses(Battle.regiment(s, 2))
				end
				return total
			end
			local line, loose = charged("Line"), charged("Light")
			t.expect(loose).toBeGreaterThan(line * 1.3)
		end)

		t.it("can't outrun horse", function()
			t.expect(B.movement.speeds.Light < B.movement.speeds.Cavalry).toBe(true)
		end)
	end)

	t.describe("Light infantry: among friends", function()
		t.it("friends pass through Loose, while two lines push apart", function()
			local function after(role: string): number
				local s = battle({
					{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 1, role = role, strength = 40, x = 10, z = 2, facing = 0 },
				})
				Collisions.resolve(s, 0.1)
				local a = Battle.regiment(s, 1) :: any
				return math.abs(a.x) + math.abs(a.z)
			end
			t.expect(after("Light")).toBe(0)
			t.expect(after("Line")).toBeGreaterThan(1)
		end)

		t.it("Loose never blocks a friend's fire", function()
			local function sight(role: string): string
				local s = battle({
					{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 1, role = role, strength = 40, x = 0, z = 50, facing = 0 },
					{ id = 3, side = 2, strength = 40, x = 0, z = 140, facing = math.pi },
				})
				local a = Battle.regiment(s, 1) :: any
				return (Visibility.sightFrom(s, a, a.x, a.z, "front", Battle.regiment(s, 3) :: any))
			end
			t.expect(sight("Line")).toBe("blocked")
			t.expect(sight("Light")).toBe("clear")
		end)
	end)

	t.describe("Light infantry: Take and Hold roster", function()
		t.it("a side is 2 line, 1 light, 1 horse; the light foot is the one nearest the horse", function()
			local r = TakeAndHold.roster
			t.expect(r.foot).toBe(3)
			t.expect(r.horse).toBe(1)
			t.expect(r.light).toBe(1)
			for side = 1, 2 do
				local up = TakeAndHold.lineUp((Millfield.STARTS :: any)[side], r.foot, r.horse, r.light)
				t.expect(#up).toBe(4)
				t.expect(up[1].role).toBe("Line") -- the first player's regiment (id 1 / 2)
				t.expect(up[2].role).toBe("Line")
				t.expect(up[3].role).toBe("Light")
				t.expect(up[4].role).toBe("Cavalry")
				local horse = up[4]
				local function d(k: number): number
					return math.abs(up[k].x - horse.x) + math.abs(up[k].z - horse.z)
				end
				t.expect(d(3) < d(1) and d(3) < d(2)).toBe(true)
			end
			-- The two sides mirror each other across the middle (Millfield flips z).
			local s1 = TakeAndHold.lineUp((Millfield.STARTS :: any)[1], 3, 1, 1)
			local s2 = TakeAndHold.lineUp((Millfield.STARTS :: any)[2], 3, 1, 1)
			for k = 1, 4 do
				t.expect(s2[k].x).toBeNear(s1[k].x, 1e-6)
				t.expect(s2[k].z).toBeNear(-s1[k].z, 1e-6)
			end
			-- No light infantry: the old line-up, spot k for regiment k.
			local old = TakeAndHold.lineUp((Millfield.STARTS :: any)[1], 3, 1, 0)
			for k = 1, 4 do
				t.expect(old[k].x).toBe((Millfield.STARTS :: any)[1][k].x)
			end
		end)

		t.it("the computer general pairs the light foot with the horse", function()
			local specs = {}
			local r = TakeAndHold.roster
			for side = 1, 2 do
				local up = TakeAndHold.lineUp((Millfield.STARTS :: any)[side], r.foot, r.horse, r.light)
				for k, at in up do
					table.insert(specs, {
						id = (k - 1) * 2 + side,
						side = side,
						role = at.role,
						strength = if at.role == "Cavalry" then 30 else 40,
						x = at.x,
						z = at.z,
						facing = at.facing,
					})
				end
			end
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = specs,
				grid = Millfield.grid(),
				camps = Millfield.CAMPS :: any,
				hold = Objectives.new(Millfield.NODES :: any, TakeAndHold),
			} :: any)
			local p = AIPlanner.new(1, 1)
			s.ai = AIPlanner.hook({ p })
			for _ = 1, 20 do
				Battle.step(s)
			end
			local lightPair: number? = nil
			for _, b in (p :: any).brigades do
				if b.kind == "foot" and table.find(b.members or {}, 5) then
					lightPair = b.id
				end
			end
			local rode: number? = nil
			for _, b in (p :: any).brigades do
				if b.kind == "horse" then
					rode = b.partnerOf
				end
			end
			t.expect(lightPair ~= nil).toBe(true)
			t.expect(rode).toBe(lightPair)
		end)
	end)
	t.describe("Cavalry by a player's orders alone (no AI)", function()
		local function scene(): any
			return battle({
				{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
				{ id = 2, side = 2, strength = 40, x = 0, z = 100, facing = math.pi, holdFire = true },
			})
		end
		local function steps(s: any, seconds: number)
			for _ = 1, math.round(seconds / B.tickSeconds) do
				Battle.step(s)
			end
		end

		t.it("walks, and runs when told to", function()
			local s = scene()
			local horse = Battle.regiment(s, 1) :: any
			Battle.order(s, 1, { kind = "Move", x = -300, z = 0, facing = -math.pi / 2 } :: any)
			steps(s, 6)
			local walked = horse.pace
			Battle.order(s, 1, { kind = "Pace", run = true } :: any)
			steps(s, 3)
			t.expect(walked).toBeNear(B.movement.speeds.Cavalry * B.stamina.walk, 1)
			t.expect(horse.pace).toBeGreaterThan(B.movement.speeds.Cavalry * 0.9)
		end)

		t.it("charges, fights it out, and rides out only when ordered", function()
			local s = scene()
			local horse = Battle.regiment(s, 1) :: any
			Battle.order(s, 1, { kind = "Charge", targetId = 2 } :: any)
			steps(s, 8)
			t.expect(horse.brawl ~= nil).toBe(true)
			steps(s, 4)
			t.expect(horse.brawl ~= nil or (Battle.regiment(s, 2) :: any).strength == 0).toBe(true) -- still in it
			if horse.brawl ~= nil then
				Battle.order(s, 1, { kind = "Move", x = horse.x, z = horse.z - 150, facing = math.pi } :: any)
				steps(s, 3)
				t.expect(horse.brawl).toBe(nil)
			end
		end)
	end)
end
