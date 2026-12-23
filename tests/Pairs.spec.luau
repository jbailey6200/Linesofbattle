--!strict
-- The AI general's pairs in Take and Hold (Jeremy Dec 22: "minimum 2 ai regiments move and act
-- together", "well it could be AI + human"), and the player's place beside his partner.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local HoldPlanner = require("../src/shared/Sim/HoldPlanner")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local AI = TakeAndHold.ai

local function foot(id: number, side: number, x: number, z: number): any
	return { id = id, side = side, strength = 40, x = x, z = z, facing = if side == 1 then 0 else math.pi }
end

local function horse(id: number, side: number, x: number, z: number): any
	local r = foot(id, side, x, z)
	r.role, r.strength = "Cavalry", 30
	return r
end

local NODES: { any } = {
	{ id = 1, name = "Middle", primary = true, x = 0, z = 0 },
	{ id = 2, name = "Left", x = -400, z = 0 },
	{ id = 3, name = "Right", x = 400, z = 0 },
}

local function battle(regiments: { any }, players: { [number]: boolean }?): (any, any)
	local s = Battle.new({
		seed = 1,
		balance = B,
		regiments = regiments,
		camps = { { { x = 0, z = -900, facing = 0 } }, { { x = 0, z = 900, facing = math.pi } } },
		hold = Objectives.new(NODES, TakeAndHold),
	} :: any)
	local p = AIPlanner.new(1, 1)
	p.skip = function(id: number): boolean
		return (players or {})[id] == true
	end
	s.ai = AIPlanner.hook({ p })
	return s, p
end

local function run(s: any, seconds: number, each: (() -> ())?)
	for _ = 1, math.round(seconds / B.tickSeconds) do
		Battle.step(s)
		if each then
			each()
		end
	end
end

local function pairOf(p: any, id: number): any
	for _, b in p.brigades do
		if b.kind == "foot" and table.find(b.partners, id) then
			return b
		end
	end
	return nil
end

return function(t: TestKit.Kit)
	t.describe("AI general: pairs (Take and Hold)", function()
		t.it("puts a player in the gap between two regiments, or off an end, never on one", function()
			local line = { x = 0, z = 0, facing = 0 } -- facing +z: lateral is x
			-- Shoulder to shoulder: no room between, so off the end nearer him.
			local tight = { { x = -55, z = 0, width = 100 }, { x = 55, z = 0, width = 100 } }
			local s = HoldPlanner.gapSlot(line, tight, 100, 10, 30, -300, nil)
			t.expect(math.abs(s.x)).toBeNear(55 + 100 + 10, 1)
			t.expect(s.z).toBeNear(0, 1)
			t.expect(s.facing).toBeNear(0)
			-- 120 apart each side of the middle with a 140 gap: the gap.
			local wide = { { x = -120, z = 0, width = 100 }, { x = 120, z = 0, width = 100 } }
			local g = HoldPlanner.gapSlot(line, wide, 100, 10, 20, -100, nil)
			t.expect(g.x).toBeNear(0, 1)
			-- (in Studio his place came out 7 studs from an ally standing firing where it was)
			for _, a in tight do
				t.expect(math.abs(s.x - a.x)).toBeGreaterThan(99)
			end
		end)

		t.it("keeps a player's place on the side it was, not hopping as he walks about", function()
			local line = { x = 0, z = 0, facing = 0 }
			local two = { { x = -55, z = 0, width = 100 }, { x = 55, z = 0, width = 100 } }
			local first = HoldPlanner.gapSlot(line, two, 100, 10, -40, -200, nil)
			t.expect(first.x < 0).toBe(true)
			-- He wanders over to the right a little: his place stays on the left.
			local again = HoldPlanner.gapSlot(line, two, 100, 10, 40, -200, first)
			t.expect(again.x).toBeNear(first.x, 0.01)
		end)

		t.it("waits for a player at the start until he moves off, and a while when he falls behind", function()
			t.expect(HoldPlanner.startWaits(5, AI, false)).toBe(true)
			t.expect(HoldPlanner.startWaits(5, AI, true)).toBe(false)
			t.expect(HoldPlanner.startWaits(AI.startWait + 1, AI, false)).toBe(false)
			t.expect(HoldPlanner.catchUp(AI.catchFar + 50, 0, AI)).toBe(true)
			t.expect(HoldPlanner.catchUp(AI.catchFar + 50, AI.catchSeconds, AI)).toBe(false)
			t.expect(HoldPlanner.catchUp(AI.catchFar - 10, 0, AI)).toBe(false)
		end)

		t.it("knows when its side is behind, and when it is not ahead", function()
			local s = battle({ foot(1, 1, 0, -420), foot(2, 2, 0, 1500) })
			s.hold.points = { 10, 20 }
			t.expect(HoldPlanner.behind(s, 1)).toBe(true)
			t.expect(HoldPlanner.behind(s, 2)).toBe(false)
			t.expect(HoldPlanner.notAhead(s, 2)).toBe(false)
			s.hold.points = { 20, 20 }
			t.expect(HoldPlanner.behind(s, 1)).toBe(false)
			t.expect(HoldPlanner.notAhead(s, 1)).toBe(true) -- level: a fight going nowhere is broken off
			-- Behind on points but bringing in more: catching up, not behind.
			s.hold.points = { 10, 20 }
			local n = Objectives.node(s.hold, 2) :: any
			n.banner, n.up, n.held = 1, 1, true
			t.expect(HoldPlanner.behind(s, 1)).toBe(false)
		end)

		t.it("pairs an all-computer side: two foot together, the third with the horse", function()
			local s, p = battle({
				foot(1, 1, -120, -420),
				foot(3, 1, 0, -420),
				foot(5, 1, 120, -420),
				horse(7, 1, 250, -460),
				foot(2, 2, 0, 1500),
			})
			run(s, 1)
			local footPairs, horseOf = {}, nil
			for _, b in p.brigades do
				if b.kind == "foot" then
					table.insert(footPairs, b)
				elseif b.partnerOf then
					horseOf = b.partnerOf
				end
			end
			t.expect(#footPairs).toBe(2)
			t.expect(#footPairs[1].members).toBe(2)
			t.expect(#footPairs[2].members).toBe(1)
			t.expect(horseOf).toBe(footPairs[2].id)
			t.expect(table.find(footPairs[2].partners, 7) ~= nil).toBe(true)
			t.expect(p.partners[7]).toBe(footPairs[2].members[1])
			-- Each is on a line of the pair list, and says what it is doing.
			for _, b in footPairs do
				t.expect(b.step >= 1 and b.step <= 7).toBe(true)
				t.expect(#b.why > 0).toBe(true)
			end
			for _, b in footPairs do
				for _, id in b.partners do
					t.expect(b.roles[id] ~= nil).toBe(true)
				end
			end
		end)

		t.it("never leaves one regiment of foot alone: with no horse the third joins the pair", function()
			local s, p = battle({
				foot(1, 1, -120, -420),
				foot(3, 1, 0, -420),
				foot(5, 1, 120, -420),
				foot(2, 2, 0, 1500),
			})
			run(s, 1)
			t.expect(#p.brigades).toBe(1)
			t.expect(#p.brigades[1].members).toBe(3)
		end)

		t.it("gives a player the nearest regiment as his partner, and the other foot the horse", function()
			local s, p = battle({
				foot(1, 1, -120, -420), -- the player's
				foot(3, 1, 0, -420),
				foot(5, 1, 120, -420),
				horse(7, 1, 250, -460),
				foot(2, 2, 0, 1500),
			}, { [1] = true })
			run(s, 1)
			local mine = pairOf(p, 1)
			t.expect(mine ~= nil).toBe(true)
			t.expect(table.find(mine.partners, 3) ~= nil).toBe(true)
			t.expect(table.find(mine.partners, 5)).toBe(nil)
			local other = pairOf(p, 5)
			t.expect(table.find(other.partners, 7) ~= nil).toBe(true)
		end)

		t.it("his partner waits for him at the start, and steps off when he does", function()
			local s, p = battle({
				foot(1, 1, -120, -420), -- the player's
				foot(3, 1, 0, -420),
				foot(5, 1, 120, -420),
				horse(7, 1, 250, -460),
				foot(2, 2, 0, 1500),
			}, { [1] = true })
			run(s, 10)
			local partner = Battle.regiment(s, 3) :: any
			t.expect(RegimentSim.distance(partner.x, partner.z, 0, -420)).toBeLessThan(8)
			t.expect(pairOf(p, 1).waitingFor).toBe(1)
			-- The other pair didn't wait.
			local five = Battle.regiment(s, 5) :: any
			t.expect(RegimentSim.distance(five.x, five.z, 120, -420)).toBeGreaterThan(20)
			-- He goes to his place: so does the partner.
			local place = pairOf(p, 1).slots[1]
			t.expect(place ~= nil).toBe(true)
			Battle.order(s, 1, { kind = "Move", x = place.x, z = place.z, facing = place.facing })
			run(s, 10)
			-- ... and then on, 200 studs: it goes with him.
			Battle.order(s, 1, { kind = "Move", x = place.x, z = place.z + 200, facing = place.facing })
			run(s, 10)
			t.expect(RegimentSim.distance(partner.x, partner.z, 0, -420)).toBeGreaterThan(20)
			-- His place stays clear of the partner's.
			local b = pairOf(p, 1)
			local mine, its = b.slots[1], b.slots[3]
			t.expect(RegimentSim.distance(mine.x, mine.z, its.x, its.z)).toBeGreaterThan(80)
		end)

		t.it("keeps his place while he lags 300 behind, waits a while, then his partner comes to him", function()
			local s, p = battle({
				foot(1, 1, 0, -900), -- the player's, far behind
				foot(3, 1, 0, -560),
				foot(5, 1, 400, -420),
				horse(7, 1, 500, -460),
				foot(2, 2, 0, 1500),
			}, { [1] = true })
			Battle.order(s, 1, { kind = "Move", x = 0, z = -880, facing = 0 }) -- he has moved off
			run(s, 5)
			local b = pairOf(p, 1)
			t.expect(b.slots[1] ~= nil).toBe(true) -- he can still see where they want him
			t.expect(b.waitingFor).toBe(1)
			local partner = Battle.regiment(s, 3) :: any
			local was = RegimentSim.distance(partner.x, partner.z, 0, -880)
			run(s, AI.catchSeconds + 25)
			t.expect(b.follow).toBe(true)
			local now = RegimentSim.distance(partner.x, partner.z, 0, -880)
			t.expect(now).toBeLessThan(was - 60) -- (100 at the old walk; it walks back facing the enemy, 2.4 studs/s at the Dec 23 walk)
		end)
	end)
end
