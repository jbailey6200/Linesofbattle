--!strict
-- The pair list (docs/ai-decision-tree.md, Step 2): each line's condition, the fighting retreat's
-- limits, who answers a call for help, and a player's place beside his partner.
local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local HoldPlanner = require("../src/shared/Sim/HoldPlanner")
local Objectives = require("../src/shared/Sim/Objectives")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Strings = require("../src/shared/Strings")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")
local TestKit = require("./lib/TestKit")

local B = Balance :: any
local T = B.ai.tree

local function view(over: { [string]: any }?): any
	local v: { [string]: any } = {
		gap = 10,
		band = "Even",
		friendD = 250,
		retreating = false,
		retreatLeft = 0,
		retreatReady = true,
		helping = false,
		enemyD = math.huge,
		losing = false,
		freeNode = false,
	}
	for k, x in over or {} do
		v[k] = x
	end
	return v
end

local function foot(id: number, side: number, x: number, z: number): any
	return { id = id, side = side, strength = 40, x = x, z = z, facing = if side == 1 then 0 else math.pi }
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
	t.describe("AI general: the pair list (Take and Hold)", function()
		t.it("goes down the list top first: each line's condition", function()
			local c = HoldPlanner.choose
			t.expect(c(view({ gap = T.closeUp + 1, band = "Swamped" }), T)).toBe(1)
			t.expect(c(view({ band = "Swamped" }), T)).toBe(2)
			t.expect(c(view({ band = "Behind" }), T)).toBe(3)
			t.expect(c(view({ helping = true, enemyD = 100 }), T)).toBe(4)
			t.expect(c(view({ enemyD = T.meetRadius - 1 }), T)).toBe(5)
			t.expect(c(view({ losing = true, freeNode = true }), T)).toBe(6)
			t.expect(c(view({ losing = true }), T)).toBe(7)
			t.expect(c(view({ freeNode = true }), T)).toBe(7)
			t.expect(c(view(), T)).toBe(7)
			-- An enemy near beats the points: a pair on its way to a node turns and fights.
			t.expect(c(view({ losing = true, freeNode = true, enemyD = 200 }), T)).toBe(5)
		end)

		t.it("retreats only toward friends near enough, once a minute, 100 studs at most", function()
			local c = HoldPlanner.choose
			-- No friends within retreatFriends, or already at them: stand as Behind.
			t.expect(c(view({ band = "Swamped", friendD = T.retreatFriends + 1 }), T)).toBe(3)
			t.expect(c(view({ band = "Swamped", friendD = T.retreatAt - 1 }), T)).toBe(3)
			-- One begun less than retreatEvery ago: not another.
			t.expect(c(view({ band = "Swamped", retreatReady = false }), T)).toBe(3)
			-- Under way it goes on while Behind, until its studs are used up or it is Even again.
			t.expect(c(view({ band = "Behind", retreating = true, retreatLeft = 40 }), T)).toBe(2)
			t.expect(c(view({ band = "Swamped", retreating = true, retreatLeft = 0 }), T)).toBe(3)
			t.expect(c(view({ band = "Even", retreating = true, retreatLeft = 40 }), T)).toBe(7)
			-- Stepping back is walked backwards, under half speed.
			t.expect(B.movement.backwardsMult < T.retreatSpeed).toBe(true)
		end)

		t.it("a Swamped pair steps back facing the enemy, toward its friends, 100 studs at most", function()
			local function big(id: number, x: number): any
				local r = foot(id, 2, x, -140)
				r.strength = 70
				return r
			end
			-- (pairs are cut left to right: 1 and 3, then 5 and 7, 284 behind on the right)
			local s, p = battle({
				foot(1, 1, -60, -300),
				foot(3, 1, 60, -300),
				foot(5, 1, 160, -480),
				foot(7, 1, 280, -480),
				big(2, -360),
				big(4, -240),
				big(6, -120),
				big(8, 0),
				big(10, 120),
				big(12, 240),
				big(14, 360),
			})
			local b
			local retreats, was = 0, false
			local backed = 0
			local worstTurn = 0
			local start = { [1] = { -60, -300 }, [3] = { 60, -300 } }
			run(s, 40, function()
				b = pairOf(p, 1)
				if b and b.retreating and not was then
					retreats += 1
				end
				was = b ~= nil and b.retreating
				for _, id in { 1, 3 } do
					local r = Battle.regiment(s, id) :: any
					if r.strength > 0 then
						backed = math.max(backed, RegimentSim.distance(r.x, r.z, start[id][1], start[id][2]))
						if b and b.retreating and r.move then
							-- facing the enemy (+z), never turning its back
							worstTurn = math.max(worstTurn, math.abs(RegimentSim.angleDiff(r.facing, 0)))
						end
					end
				end
			end)
			t.expect(retreats).toBe(1)
			t.expect(backed).toBeGreaterThan(30)
			t.expect(backed).toBeLessThan(T.retreatMax + 15)
			t.expect(worstTurn).toBeLessThan(math.rad(60))
		end)

		t.it("the nearest free pair answers a call for help, one call each, within helpRadius", function()
			local calls = {
				{ id = 1, x = 0, z = 0, calling = true, free = false },
				{ id = 2, x = 300, z = 0, calling = false, free = true },
				{ id = 3, x = 200, z = 0, calling = false, free = false }, -- nearer, but not free
				{ id = 4, x = 0, z = 900, calling = true, free = false },
				{ id = 5, x = 0, z = 380, calling = false, free = true },
			}
			local a = HoldPlanner.answer(calls :: any, T.helpRadius)
			t.expect(a[2]).toBe(1)
			t.expect(a[3]).toBe(nil)
			t.expect(a[5]).toBe(nil) -- 520 from the second call: too far; and 380 from the first, but 2 is nearer
			-- With 2 gone, 5 answers the first.
			table.remove(calls, 2)
			local b = HoldPlanner.answer(calls :: any, T.helpRadius)
			t.expect(b[5]).toBe(1)
		end)

		t.it("puts a player's place beside his partner, not out at the pair's objective", function()
			local s, p = battle({
				foot(1, 1, -120, -420), -- the player's: he stands still
				foot(3, 1, 0, -420),
				foot(5, 1, 400, -420),
				foot(2, 2, 0, 1500),
			}, { [1] = true })
			run(s, TakeAndHold.ai.startWait + 10)
			local b = pairOf(p, 1)
			local me, partner = Battle.regiment(s, 1) :: any, Battle.regiment(s, 3) :: any
			local place = b.slots[1]
			t.expect(RegimentSim.distance(place.x, place.z, partner.x, partner.z)).toBeLessThan(140)
			t.expect(RegimentSim.distance(place.x, place.z, partner.x, partner.z)).toBeGreaterThan(90)
			t.expect(RegimentSim.distance(place.x, place.z, me.x, me.z)).toBeLessThan(30)
			-- He marches 300 on: his partner keeps beside him, his own side's gap off.
			Battle.order(s, 1, { kind = "Move", x = me.x, z = me.z + 300, facing = 0 })
			run(s, 120)
			t.expect(math.abs(partner.z - me.z)).toBeLessThan(25)
			local gap = math.abs(partner.x - me.x)
			t.expect(gap).toBeGreaterThan(90)
			t.expect(gap).toBeLessThan(140)
			place = b.slots[1]
			t.expect(RegimentSim.distance(place.x, place.z, me.x, me.z)).toBeLessThan(30)
			t.expect(b.step).toBe(0)
			t.expect(p.bands[3]).toBe(b.band)
		end)

		t.it("says what the player's pair is doing in a short line", function()
			local b = { members = { 1, 3 }, band = "Even", doing = { key = "Firing", who = "4th" } }
			t.expect(HoldPlanner.pairWords(b, 1, (Strings :: any).Hold)).toBe("With the 3rd: Even, firing on the 4th")
			t.expect(
				HoldPlanner.pairWords({ members = { 1 }, band = "Even", doing = b.doing }, 1, (Strings :: any).Hold)
			)
				.toBe(nil)
			t.expect(HoldPlanner.ordinal(1)).toBe("1st")
			t.expect(HoldPlanner.ordinal(12)).toBe("12th")
			t.expect(HoldPlanner.ordinal(22)).toBe("22nd")
		end)
	end)
end
