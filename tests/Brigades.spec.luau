--!strict
-- The AI general in Take and Hold (Jeremy Dec 22: "you and the AI didn't work together, didn't make
-- lines you could follow"): one plan for the brigade, kept, and a line a player can fall in beside.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local AI = TakeAndHold.ai

local function foot(id: number, side: number, x: number, z: number): any
	return { id = id, side = side, strength = 40, x = x, z = z, facing = if side == 1 then 0 else math.pi }
end

-- Open ground, side 1 has a general; `players` are left alone. Side 2 stands where it is put.
local function battle(regiments: { any }, nodes: { any }, players: { [number]: boolean }?): (any, any)
	local s = Battle.new({
		seed = 1,
		balance = B,
		regiments = regiments,
		camps = { { { x = 0, z = -900, facing = 0 } }, { { x = 0, z = 900, facing = math.pi } } },
		hold = Objectives.new(nodes, TakeAndHold),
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

local function reg(s: any, id: number): any
	return Battle.regiment(s, id)
end

-- How far the regiments are out of one line, front to back, as they face.
local function depth(s: any, ids: { number }, facing: number): number
	local fx, fz = RegimentSim.forward(facing)
	local lo, hi = math.huge, -math.huge
	for _, id in ids do
		local r = reg(s, id)
		local d = r.x * fx + r.z * fz
		lo, hi = math.min(lo, d), math.max(hi, d)
	end
	return hi - lo
end

local NODES: { any } = {
	{ id = 1, name = "Middle", primary = true, x = 0, z = 0 },
	{ id = 2, name = "Left", x = -400, z = 0 },
	{ id = 3, name = "Right", x = 400, z = 0 },
}

return function(t: TestKit.Kit)
	t.describe("AI general: brigades (Take and Hold)", function()
		t.it("marches its foot to one node side by side, and stands there in line", function()
			local s, p = battle({
				foot(1, 1, 0, -420),
				foot(3, 1, 130, -460), -- they start uneven
				foot(5, 1, -130, -500),
				foot(2, 2, 0, 1500),
			}, NODES)
			-- (uneven, they close up first: line 1 of the pair list)
			run(s, 1)
			t.expect(#p.brigades).toBe(1)
			local b = p.brigades[1]
			for _ = 1, 30 do
				if b.objective and b.objective.node then
					break
				end
				run(s, 1)
			end
			t.expect(b.objective.kind).toBe("take")
			local node = b.objective.node
			for _, id in { 1, 3, 5 } do
				t.expect(p.nodes[id]).toBe(node)
			end
			local arrived = false
			run(s, 90, function()
				if b.phase == "hold" and not arrived then
					arrived = true
					t.expect(depth(s, b.members, b.line.facing)).toBeLessThan(30)
				end
			end)
			t.expect(arrived).toBe(true)
		end)

		t.it("gives its order once and then lets them walk", function()
			local s = battle({
				foot(1, 1, 0, -420),
				foot(3, 1, 120, -420),
				foot(5, 1, -120, -420),
				foot(2, 2, 0, 1500),
			}, { NODES[1] })
			local general = s.ai
			local moves = 0
			s.ai = function(state: any)
				local before = #state.orders
				general(state)
				for i = before + 1, #state.orders do
					moves += if state.orders[i].kind == "Move" then 1 else 0
				end
			end
			run(s, 90)
			t.expect(moves).toBeLessThan(7) -- three to march, at most three more to dress the line
		end)

		t.it("keeps its objective when another only gets a little better", function()
			local s, p = battle({
				foot(1, 1, 0, -420),
				foot(3, 1, 120, -420),
				foot(5, 1, -120, -420),
				foot(2, 2, 0, 1500),
			}, NODES)
			run(s, 1)
			local b = p.brigades[1]
			local node = b.objective.node
			-- An enemy banner on the others makes them worth twice as much.
			for _, n in s.hold.nodes do
				if n.id ~= node then
					n.banner, n.up, n.held = 2, 1, true
				end
			end
			run(s, AI.commitSeconds - 5, function()
				t.expect(b.objective.node == node or Objectives.holder(Objectives.node(s.hold, node) :: any) == 1)
					.toBe(true)
			end)
		end)

		t.it("halts the whole line when the enemy is in range, and all of it fires", function()
			local s, p = battle({
				foot(1, 1, 0, -300),
				foot(3, 1, 115, -300),
				foot(5, 1, -115, -300),
				foot(2, 2, 0, 0),
				foot(4, 2, 115, 0),
				foot(6, 2, -115, 0),
			}, { NODES[1] })
			local b
			local fired: { [number]: boolean } = {}
			local wasFight = 0
			for _ = 1, 900 do
				for _, e in Battle.step(s) do
					local ev = e :: any
					if ev.kind == "Volley" then
						fired[ev.from] = true
					end
				end
				b = p.brigades[1]
				wasFight += if b.phase == "fight" then 1 else 0
				if wasFight == 70 then -- (7 s: the dressing up to the line is walked, Dec 23 weight)
					for _, id in { 1, 3, 5 } do
						t.expect(reg(s, id).move == nil).toBe(true)
					end
					t.expect(depth(s, b.members, b.line.facing)).toBeLessThan(40)
				end
			end
			t.expect(wasFight).toBeGreaterThan(20)
			for _, id in { 1, 3, 5 } do
				t.expect(fired[id]).toBe(true)
			end
		end)

		t.it("a player near the brigade has a place in its line, and they form on him where he halts", function()
			local s, p = battle({
				foot(1, 1, 0, -60), -- the player's
				foot(3, 1, 130, -150),
				foot(5, 1, -130, -170),
				foot(2, 2, 0, 1500),
			}, { NODES[1] }, { [1] = true })
			Battle.order(s, 1, { kind = "Move", x = 0, z = -30, facing = 0 })
			run(s, 60)
			local b = p.brigades[1]
			t.expect(table.find(b.members, 1) ~= nil).toBe(true)
			t.expect(b.slots[1] ~= nil).toBe(true)
			t.expect(p.slots[1]).toBe(nil) -- ... but he isn't ordered about
			local me = reg(s, 1)
			t.expect(me.x).toBeNear(0, 5) -- (they may jostle him a little coming up)
			t.expect(me.z).toBeNear(-30, 10)
			for _, id in { 3, 5 } do
				local r = reg(s, id)
				t.expect(math.abs(r.z - me.z)).toBeLessThan(15)
				t.expect(math.abs(r.x - me.x)).toBeLessThan(135)
				t.expect(math.abs(r.x - me.x)).toBeGreaterThan(95)
			end
		end)

		t.it("a player who walks off alone is let go, and the brigade carries on", function()
			local s, p = battle({
				foot(1, 1, 900, -420),
				foot(3, 1, 60, -420),
				foot(5, 1, -60, -420),
				foot(2, 2, 0, 1500),
			}, { NODES[1] }, { [1] = true })
			run(s, 80)
			local b = p.brigades[1]
			t.expect(table.find(b.members, 1)).toBe(nil)
			t.expect(b.slots[1]).toBe(nil)
			t.expect(Objectives.holder(Objectives.node(s.hold, 1) :: any)).toBe(1)
		end)

		t.it("splits a big side into pairs with different nodes", function()
			local list = { foot(2, 2, 0, 1500) }
			for k = 0, 5 do
				table.insert(list, foot(k * 2 + 1, 1, -300 + k * 120, -420))
			end
			local s, p = battle(list, NODES)
			run(s, 1)
			t.expect(#p.brigades).toBe(3)
			t.expect(#p.brigades[1].members).toBe(2)
			t.expect(p.brigades[1].objective.node ~= p.brigades[2].objective.node).toBe(true)
			t.expect(p.brigades[3].objective.node ~= p.brigades[2].objective.node).toBe(true)
		end)
	end)
end
