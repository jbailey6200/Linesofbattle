--!strict
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Formations = require("../src/shared/Sim/Formations")
local Grid = require("../src/shared/Sim/Grid")
local OfficerRules = require("../src/shared/Net/OfficerRules")
local OrderCodec = require("../src/shared/Net/OrderCodec")
local OrderRules = require("../src/shared/Net/OrderRules")
local RateLimiter = require("../src/server/Util/RateLimiter")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance
local ORIGIN = -1600

local function state(): any
	return Battle.new({
		seed = 1,
		balance = B,
		regiments = {
			{ id = 1, side = 1, strength = 80, x = 0, z = 0, facing = 0 },
			{ id = 2, side = 2, strength = 80, x = 0, z = 100, facing = math.pi },
			{ id = 3, side = 1, role = "Artillery", strength = 20, guns = 5, x = 100, z = 0, facing = 0 },
			{ id = 4, side = 1, role = "Cavalry", strength = 40, x = -100, z = 0, facing = 0 },
		},
	})
end

local function ctx(s: any, id: number?): OrderRules.Context
	return { state = s, regimentId = id or 1, originX = ORIGIN, originZ = ORIGIN, halfSize = 1600 }
end

-- A wire order as the client sends it, run through the codec both ways.
local function wire(kind: string, x: number?, z: number?, arg: number?, facing: number?): any
	local w: OrderCodec.Wire =
		{ kind = kind, x = (x or 0) - ORIGIN, z = (z or 0) - ORIGIN, facing = facing, arg = arg or 0 }
	return OrderCodec.decode(OrderCodec.encode(w))
end

return function(t: TestKit.Kit)
	t.describe("OrderRules (6.1 Order)", function()
		t.it("turns a move into world space, with the append bit as a waypoint", function()
			local s = state()
			local o = OrderRules.toSim(wire("Move", 40, 60, 1, math.pi / 2), ctx(s)) :: any
			t.expect(o.kind).toBe("Move")
			t.expect(o.x).toBeNear(40, 0.05)
			t.expect(o.z).toBeNear(60, 0.05)
			t.expect(o.append).toBe(true)
			t.expect(o.facing).toBeNear(math.pi / 2, 0.03)
			t.expect((OrderRules.toSim(wire("Move", 0, 0, 0), ctx(s)) :: any).append).toBe(false)
		end)

		t.it("item 10: a drag's open order is clamped and kept until the next drag; a plain click keeps it", function()
			local s = state()
			local w = OrderCodec.decode(
				OrderCodec.encode({ kind = "Move", x = 40 - ORIGIN, z = -20 - ORIGIN, arg = 20 * 2, spacing = 2.55 })
			)
			local o = OrderRules.toSim(w, ctx(s)) :: any
			t.expect(o.spacing).toBe(Formations.MAX_SPACING) -- the server's clamp
			t.expect((OrderRules.toSim(wire("Move", 0, 0, 0), ctx(s)) :: any).spacing).toBe(nil)
			Battle.order(s, 1, o)
			Battle.step(s)
			local r = Battle.regiment(s, 1) :: any
			t.expect(r.spacing).toBe(Formations.MAX_SPACING)
			-- Its men stand that much further apart along the front and between ranks.
			local layout = RegimentSim.layout(r)
			-- (two neighbours standing in one rank: the enemy's first volley may have killed slot 1)
			local a, b
			for k = 1, #r.alive - 3 do
				local p, q = layout[k], layout[k + 1]
				if p and q and p.z == q.z then
					a, b = p, q
					break
				end
			end
			t.expect(math.abs(b.x - a.x)).toBeNear(Formations.MAX_SPACING * Formations.FILE_SPACING, 1e-6)
			Battle.order(s, 1, OrderRules.toSim(wire("Move", 0, -10, 0), ctx(s)) :: any)
			Battle.step(s)
			t.expect(r.spacing).toBe(Formations.MAX_SPACING) -- a plain click keeps it
		end)

		t.it("refuses moves off the map or into a river, and bad enums", function()
			local s = state()
			local _, why = OrderRules.toSim({ kind = "Move", x = 3250, z = 1600, arg = 0 }, ctx(s))
			t.expect(why).toBe("outOfBounds")
			local c = ctx(s)
			c.edge = 480
			local kept = OrderRules.toSim(wire("Move", 100, -800), c)
			t.expect(kept.x).toBe(100)
			t.expect(kept.z).toBe(-480) -- past the end of the ground: to its edge
			local grid = Grid.new(20, 20, 10, -100, -100)
			local i, j = Grid.cellAt(grid, 5, 5)
			Grid.setCell(grid, i :: number, j :: number, "river")
			s.grid = grid
			_, why = OrderRules.toSim(wire("Move", 5, 5), ctx(s))
			t.expect(why).toBe("impassable")
			-- Move's arg carries files (bits 1-7): never trusted, clamped to 2 .. half the living men.
			local narrow = OrderRules.toSim(wire("Move", 50, 50, 2), ctx(s)) :: any
			t.expect(narrow.files).toBe(2)
			local wide = OrderRules.toSim(wire("Move", 50, 50, 254), ctx(s)) :: any
			t.expect(wide.files).toBe(40)
			_, why = OrderRules.toSim(wire("FireMode", 0, 0, 7), ctx(s))
			t.expect(why).toBe("badEnum")
		end)

		t.it("only targets and charges enemies, and checks who may do what", function()
			local s = state()
			t.expect((OrderRules.toSim(wire("Charge", 0, 0, 2), ctx(s)) :: any).targetId).toBe(2)
			t.expect((OrderRules.toSim(wire("Charge", 0, 0, 0), ctx(s)) :: any).targetId).toBe(nil)
			local _, why = OrderRules.toSim(wire("Charge", 0, 0, 3), ctx(s))
			t.expect(why).toBe("badTarget") -- a friend
			_, why = OrderRules.toSim(wire("Target", 0, 0, 99), ctx(s))
			t.expect(why).toBe("badTarget")
			_, why = OrderRules.toSim(wire("Charge", 0, 0, 2), ctx(s, 3))
			t.expect(why).toBe("cannotOrder") -- guns don't charge
			_, why = OrderRules.toSim(wire("AutoCountercharge", 0, 0, 1), ctx(s))
			t.expect(why).toBe("cannotOrder") -- cavalry only
			t.expect((OrderRules.toSim(wire("AutoCountercharge", 0, 0, 0), ctx(s, 4)) :: any).on).toBe(false)
		end)

		t.it("allows Line, Column and Square for infantry, not Square for cavalry", function()
			local s = state()
			local sq = OrderRules.formationArg("Square")
			t.expect((OrderRules.toSim(wire("Formation", 0, 0, sq), ctx(s)) :: any).formation).toBe("Square")
			local _, why = OrderRules.toSim(wire("Formation", 0, 0, sq), ctx(s, 4))
			t.expect(why).toBe("badEnum")
			t.expect(
				(OrderRules.toSim(wire("Formation", 0, 0, OrderRules.formationArg("Wedge")), ctx(s, 4)) :: any).formation
			)
				.toBe("Wedge") -- horse only (Jeremy Dec 22)
			_, why = OrderRules.toSim(wire("Formation", 0, 0, OrderRules.formationArg("Wedge")), ctx(s))
			t.expect(why).toBe("badEnum")
			_, why = OrderRules.toSim(wire("Formation", 0, 0, 200), ctx(s))
			t.expect(why).toBe("badEnum")
		end)

		t.it("refuses broken regiments, no battle, and kinds not built yet", function()
			local s = state()
			local _, why = OrderRules.toSim(wire("Refill"), ctx(s))
			t.expect(why).toBe("unsupported")
			_, why = OrderRules.toSim(wire("Halt"), ctx(nil :: any))
			t.expect(why).toBe("noBattle")
			_, why = OrderRules.toSim(wire("Halt"), ctx(s, 9))
			t.expect(why).toBe("noRegiment");
			(Battle.regiment(s, 1) :: any).moraleState = "Broken"
			_, why = OrderRules.toSim(wire("Halt"), ctx(s))
			t.expect(why).toBe("cannotOrder")
		end)

		t.it("rejects wrong-length buffers and unknown kinds", function()
			t.expect(OrderCodec.decode(buffer.create(6))).toBe(nil)
			t.expect(OrderCodec.decode("hello")).toBe(nil)
			local b = buffer.create(7)
			buffer.writeu8(b, 0, 250)
			t.expect(OrderCodec.decode(b)).toBe(nil)
		end)
	end)

	t.describe("RateLimiter (SE-5)", function()
		t.it("allows 10 orders per 2.5 s sliding window and drops the rest", function()
			local l = RateLimiter.new(RateLimiter.ORDER)
			for i = 1, 10 do
				t.expect((RateLimiter.check(l, "p", i * 0.1))).toBe(true)
			end
			t.expect((RateLimiter.check(l, "p", 1.05))).toBe(false)
			t.expect((RateLimiter.check(l, "q", 1.05))).toBe(true) -- per player
			t.expect((RateLimiter.check(l, "p", 2.65))).toBe(true) -- the first one has left the window
		end)

		t.it("asks for a kick after 5 violations in 5 minutes, not for 5 spread over longer", function()
			local l = RateLimiter.new(RateLimiter.ORDER)
			local function flood(at: number): boolean
				local kick = false
				for k = 1, 11 do
					local _, kk = RateLimiter.check(l, "p", at + k * 0.01)
					kick = kick or kk
				end
				return kick
			end
			for v = 1, 4 do
				t.expect(flood(v * 10)).toBe(false)
			end
			t.expect(flood(50)).toBe(true)
			local once = RateLimiter.new(RateLimiter.ORDER)
			for k = 1, 60 do
				local _, kick = RateLimiter.check(once, "p", k * 0.02) -- 60 orders in 1.2 s: one burst
				t.expect(kick).toBe(false)
			end
			local spread = RateLimiter.new(RateLimiter.ORDER)
			l = spread
			for v = 1, 6 do
				t.expect(flood(v * 100)).toBe(false)
			end
		end)
	end)

	t.describe("OfficerRules (8.7, 12.3)", function()
		t.it("accepts a walk at the regiment's speed and snaps back a teleport", function()
			local p, bad = OfficerRules.check({ x = 0, z = 0 }, 4, 0, 0.5, 8, 1600, nil)
			t.expect(bad).toBe(false)
			t.expect(p.x).toBe(4)
			local q, tp = OfficerRules.check({ x = 0, z = 0 }, 40, 0, 0.5, 8, 1600, nil)
			t.expect(tp).toBe(true)
			t.expect(q.x).toBe(0)
			local _, nan = OfficerRules.check({ x = 0, z = 0 }, 0 / 0, 0, 0.5, 8, 1600, nil)
			t.expect(nan).toBe(true)
		end)

		t.it(
			"stands the officer 4 studs behind the regiment (rear rank and bearers), facing the regiment's way",
			function()
				local r = Fixtures.regiment(1, 1, 10, 20, 0) -- facing +z: the rear is toward -z
				local x, z, facing = OfficerRules.commandPoint(r)
				t.expect(x).toBeNear(10)
				-- Behind the rear rank (4 back since R7) and the colour files' third rank (8 back), with
				-- the 4-stud gap, but close.
				t.expect(z).toBeLessThan(20 - 4 - 4 + 0.01)
				t.expect(z).toBeGreaterThan(6)
				t.expect(facing).toBe(0)
				local turned = Fixtures.regiment(2, 1, 0, 0, math.pi / 2)
				local tx, tz = OfficerRules.commandPoint(turned)
				t.expect(tx).toBeLessThan(-5)
				t.expect(tz).toBeNear(0, 0.01)
				t.expect(OfficerRules.mounted("Cavalry")).toBe(true)
				t.expect(OfficerRules.mounted("Line")).toBe(false)
				t.expect(OfficerRules.hipHeight(4.85)).toBeNear(2.85)
			end
		)

		t.it("clamps to the map and won't step into a river", function()
			local p = OfficerRules.check({ x = 1598, z = 0 }, 1603, 0, 0.5, 8, 1600, nil)
			t.expect(p.x).toBe(1600)
			local grid = Grid.new(20, 20, 10, -100, -100)
			local i, j = Grid.cellAt(grid, 5, 5)
			Grid.setCell(grid, i :: number, j :: number, "river")
			local q, bad = OfficerRules.check({ x = 2, z = 2 }, 5, 5, 0.5, 8, 1600, grid)
			t.expect(bad).toBe(false)
			t.expect(q.x).toBe(2)
		end)
	end)
end
