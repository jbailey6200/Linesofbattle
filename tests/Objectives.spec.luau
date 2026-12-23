--!strict
-- Take and Hold (Jeremy Dec 22): banners, points, the win, and coming back at a held node.
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Respawn = require("../src/shared/Sim/Respawn")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local DT = B.tickSeconds

local NODES: { any } = {
	{ id = 1, name = "Square", primary = true, x = 0, z = 0 },
	{
		id = 2,
		name = "Church",
		x = -600,
		z = 0,
		musters = {
			{ { x = -600, z = -40, facing = 0 } },
			{ { x = -600, z = 40, facing = math.pi } },
		},
	},
	{ id = 3, name = "Mill", x = 600, z = 0 },
}
local CAMPS: any = {
	{ { x = 0, z = -1500, facing = 0 } },
	{ { x = 0, z = 1500, facing = math.pi } },
}

-- Regiment 1 (side 1) and 2 (side 2) stand far from everything, holding fire, unless placed.
local function battle(extra: { any }?): any
	local specs: { any } = {
		{ id = 1, side = 1, strength = 40, x = 0, z = -1000, facing = 0 },
		{ id = 2, side = 2, strength = 40, x = 0, z = 1000, facing = math.pi },
	}
	for _, e in extra or {} do
		table.insert(specs, e)
	end
	local s = Battle.new({
		seed = 1,
		balance = B,
		regiments = specs,
		camps = CAMPS,
		hold = Objectives.new(NODES, TakeAndHold),
	})
	for _, r in s.regiments do
		r.holdFire = true
	end
	return s
end

local function put(s: any, id: number, x: number, z: number)
	local r = Battle.regiment(s, id) :: any
	r.x, r.z, r.move, r.men = x, z, nil, nil
end

local function run(s: any, seconds: number)
	for _ = 1, math.round(seconds / DT) do
		Battle.step(s)
	end
end

local function node(s: any, id: number): any
	return Objectives.node(s.hold, id)
end

-- Gives a node to a side, its banner at the top.
local function give(s: any, id: number, side: number)
	local n = node(s, id)
	n.banner, n.up, n.held = side, 1, true
end

local function wipe(r: any)
	for slot = 1, #r.alive do
		RegimentSim.kill(r, slot)
	end
end

return function(t: TestKit.Kit)
	t.describe("Take and Hold: banners", function()
		t.it("one regiment raises its banner in 10 s, and it stays up with nobody there", function()
			local s = battle()
			put(s, 1, 0, 0)
			run(s, 9.5)
			t.expect(Objectives.holder(node(s, 1))).toBe(0)
			run(s, 0.6)
			t.expect(Objectives.holder(node(s, 1))).toBe(1)
			put(s, 1, 0, -1000)
			run(s, 60)
			t.expect(Objectives.holder(node(s, 1))).toBe(1)
			t.expect(node(s, 1).up).toBe(1)
			t.expect(s.hold.points[1]).toBeGreaterThan(20)
		end)

		t.it("an enemy banner takes 10 s down, scoring until then, and 10 s more for the new one", function()
			local s = battle()
			give(s, 1, 1)
			put(s, 2, 0, 0)
			run(s, 9.5)
			t.expect(Objectives.holder(node(s, 1))).toBe(1)
			t.expect((Objectives.worth(s.hold))).toBe(2)
			run(s, 1)
			t.expect(Objectives.holder(node(s, 1))).toBe(0)
			run(s, 9)
			t.expect(Objectives.holder(node(s, 1))).toBe(0)
			run(s, 0.7)
			t.expect(Objectives.holder(node(s, 1))).toBe(2)
		end)

		t.it("with both sides in the node nothing moves and it scores for neither", function()
			local s = battle()
			give(s, 1, 1)
			node(s, 1).up = 0.6
			put(s, 1, 0, -30)
			put(s, 2, 0, 30)
			for _ = 1, 20 do -- (held apart: this is not about the fight)
				put(s, 1, 0, -30)
				put(s, 2, 0, 30)
				Battle.step(s)
			end
			t.expect(node(s, 1).contested).toBe(true)
			t.expect(node(s, 1).up).toBeNear(0.6)
			t.expect(Objectives.holder(node(s, 1))).toBe(1)
			local a, b = Objectives.worth(s.hold)
			t.expect(a).toBe(0)
			t.expect(b).toBe(0)
		end)

		t.it("a banner left half way goes slowly back to how it was", function()
			local s = battle()
			give(s, 1, 1)
			node(s, 1).up = 0.5
			node(s, 2).banner, node(s, 2).up = 2, 0.5 -- never got to the top
			run(s, 3)
			t.expect(node(s, 1).up).toBeNear(0.6, 1e-6)
			t.expect(node(s, 2).up).toBeNear(0.4, 1e-6)
			run(s, 13)
			t.expect(node(s, 1).up).toBe(1)
			t.expect(node(s, 2).banner).toBe(0)
		end)

		t.it("two regiments go twice as fast, more than three no faster", function()
			local function seconds(count: number): number
				local extra = {}
				for k = 2, count do
					table.insert(extra, { id = k + 1, side = 1, strength = 40, x = 0, z = 0, facing = 0 })
				end
				local s = battle(extra)
				put(s, 1, 0, 0)
				while Objectives.holder(node(s, 1)) == 0 and s.time < 30 do
					for _, r in s.regiments do
						if r.side == 1 then
							r.x, r.z = 0, 0 -- (friends push each other apart)
						end
					end
					Battle.step(s)
				end
				return s.time
			end
			t.expect(seconds(2)).toBeNear(5, 0.15)
			t.expect(seconds(4)).toBeNear(10 / 3, 0.15)
		end)

		t.it("horse goes at half speed; guns and a remnant can't move a banner, but contest it", function()
			local s = battle({
				{ id = 3, side = 1, role = "Cavalry", strength = 30, x = -600, z = 0, facing = 0 },
				{ id = 4, side = 1, role = "Artillery", strength = 25, guns = 5, x = 600, z = 0, facing = 0 },
			})
			local remnant = Battle.regiment(s, 1) :: any
			put(s, 1, 0, 0)
			for slot = 1, 31 do
				RegimentSim.kill(remnant, slot)
			end
			run(s, 10)
			t.expect(node(s, 2).up).toBeNear(0.5, 0.02)
			t.expect(node(s, 3).up).toBe(0)
			t.expect(node(s, 1).up).toBe(0)
			put(s, 2, 20, 50)
			Battle.step(s)
			t.expect(node(s, 1).contested).toBe(true)
		end)

		t.it("says when a banner goes up and comes down", function()
			local s = battle()
			put(s, 1, 0, 0)
			local seen: { string } = {}
			for tick = 1, 420 do
				if tick == 150 then
					put(s, 1, 0, -1000)
					put(s, 2, 0, 0)
				end
				for _, e in Battle.step(s) do
					local ev = e :: any
					if ev.kind == "Banner" then
						table.insert(seen, `{ev.node} {ev.side} {ev.what}`)
					end
				end
			end
			t.expect(seen).toEqual({ "1 1 up", "1 1 down", "1 2 up" })
		end)
	end)

	t.describe("Take and Hold: points", function()
		t.it("only the difference scores, every tick", function()
			local s = battle()
			give(s, 1, 1) -- 2 against 1
			give(s, 2, 2)
			run(s, TakeAndHold.tickSeconds - 0.2)
			t.expect(s.hold.points[1]).toBe(0)
			run(s, 0.4)
			t.expect(s.hold.points[1]).toBe(1)
			t.expect(s.hold.points[2]).toBe(0)
			give(s, 3, 2) -- 2 against 2
			run(s, 30)
			t.expect(s.hold.points[1]).toBe(1)
			t.expect(s.hold.points[2]).toBe(0)
		end)

		t.it("ends at the points to win, never on losses, and at the clock on who is ahead", function()
			local s = battle()
			local watch = MatchRules.newWatch()
			watch.battleSeconds = TakeAndHold.battleSeconds
			s.tickets[1] = 0
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			s.time = TakeAndHold.battleSeconds
			t.expect(MatchRules.outcome(s, watch)).toEqual({ winner = 0, reason = "time" })
			s.hold.points = { 10, 11 }
			t.expect(MatchRules.outcome(s, watch)).toEqual({ winner = 2, reason = "time" })
			s.time = 60
			t.expect(MatchRules.outcome(s, watch)).toBe(nil)
			give(s, 1, 1)
			s.hold.points = { TakeAndHold.pointsToWin - 1, 11 }
			run(s, 5)
			t.expect(s.hold.points[1]).toBe(TakeAndHold.pointsToWin)
			t.expect(MatchRules.outcome(s, watch)).toEqual({ winner = 1, reason = "points" })
		end)
	end)

	t.describe("Take and Hold: coming back", function()
		t.it("comes back at a held node with no enemy near, after 20 s", function()
			local s = battle()
			give(s, 2, 1)
			local r = Battle.regiment(s, 1) :: any
			wipe(r)
			run(s, TakeAndHold.respawnSeconds - 1)
			t.expect(r.strength).toBe(0)
			t.expect((Respawn.backAt(s, r) :: number) - s.time).toBeNear(1, 0.15)
			run(s, 1.5)
			t.expect(r.strength).toBe(40)
			t.expect(r.x).toBe(-600)
			t.expect(r.z).toBe(-40)
		end)

		t.it("goes to a camp when an enemy is near the node, or its player asks for one", function()
			local s = battle()
			give(s, 2, 1)
			local r = Battle.regiment(s, 1) :: any
			t.expect(Objectives.respawnSpot(s, r, 70)).toBeTruthy()
			r.respawnNode = 0
			t.expect(Objectives.respawnSpot(s, r, 70)).toBe(nil)
			r.respawnNode = nil
			put(s, 2, -600 + TakeAndHold.respawnClear - 10, 0)
			t.expect(Objectives.respawnSpot(s, r, 70)).toBe(nil)
			wipe(r)
			run(s, TakeAndHold.respawnSeconds + 0.5)
			t.expect(r.z).toBe(-1500)
		end)

		t.it("never at an enemy's node, nor on top of a friend", function()
			local s = battle({ { id = 3, side = 1, strength = 40, x = -590, z = -45, facing = 0 } })
			local r = Battle.regiment(s, 1) :: any
			give(s, 2, 2)
			t.expect(Objectives.respawnSpot(s, r, 70)).toBe(nil)
			give(s, 2, 1)
			t.expect(Objectives.respawnSpot(s, r, 70)).toBe(nil)
			put(s, 3, 0, -1000)
			t.expect(Objectives.respawnSpot(s, r, 70)).toBeTruthy()
		end)

		t.it("takes the node its player chose", function()
			local nodes = table.clone(NODES)
			nodes[3] = table.clone(nodes[3])
			nodes[3].musters = { { { x = 600, z = -40, facing = 0 } }, {} }
			local s = battle()
			s.hold = Objectives.new(nodes, TakeAndHold)
			give(s, 2, 1)
			give(s, 3, 1)
			local r = Battle.regiment(s, 1) :: any
			for _, id in { 2, 3 } do
				r.respawnNode = id
				t.expect((Objectives.respawnSpot(s, r, 70) :: any).x).toBe(node(s, id).x)
			end
		end)
	end)
end
