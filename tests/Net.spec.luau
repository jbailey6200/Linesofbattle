--!strict
local Battle = require("../src/shared/Sim/Battle")
local EventCodec = require("../src/shared/Net/EventCodec")
local Fixtures = require("./lib/Fixtures")
local OrderCodec = require("../src/shared/Net/OrderCodec")
local SnapshotBuilder = require("../src/shared/Net/SnapshotBuilder")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance
-- R7: lines are ~200 studs wide, so the 8 a side stand 220 apart and the origin is further out.
local OPTS = { battleId = 7, originX = -1600, originZ = -600 }

local function battle()
	local regiments = {}
	for i = 1, 16 do
		local side = if i <= 8 then 1 else 2
		table.insert(regiments, {
			id = i,
			side = side,
			strength = 80,
			x = (i % 8) * 220 - 800,
			z = if side == 1 then -120 else 120,
			facing = if side == 1 then 0 else math.pi,
		})
	end
	local state = Battle.new({ seed = 3, balance = B, regiments = regiments })
	for i = 1, 16 do
		Battle.order(state, i, { kind = "Move", x = (i % 8) * 220 - 800, z = 0 })
	end
	return state
end

local function near(a: number, b: number, tol: number): boolean
	return math.abs(a - b) <= tol
end

return function(t: TestKit.Kit)
	t.describe("SnapshotCodec", function()
		t.it("is 9 + 16 × 18 = 297 bytes per tick for 16 regiments", function()
			local state = battle()
			Battle.step(state)
			local b = SnapshotCodec.encode(SnapshotBuilder.snapshot(state, OPTS))
			t.expect(buffer.len(b)).toBe(297)
		end)

		t.it("adds alive bitmasks on every 20th tick (a keyframe), under the 900-byte packet limit", function()
			local state = battle()
			for _ = 1, 20 do
				Battle.step(state)
			end
			local snap = SnapshotBuilder.snapshot(state, OPTS)
			t.expect(snap.masks ~= nil).toBe(true)
			local b = SnapshotCodec.encode(snap)
			t.expect(buffer.len(b)).toBe(297 + 16 * (1 + 11))
			t.expect(buffer.len(b) < 900).toBe(true)
		end)

		t.it("round-trips every field within its step, every tick of a 60 s battle", function()
			local state = battle()
			for _ = 1, 600 do
				Battle.step(state)
				local snap = SnapshotBuilder.snapshot(state, OPTS)
				local back = SnapshotCodec.decode(SnapshotCodec.encode(snap), 16) :: SnapshotCodec.Snapshot
				assert(back, `tick {state.tick} did not decode`)
				assert(back.battleId == 7 and back.tick == state.tick % 65536, "header")
				assert(near(back.serverTime, state.time, 1e-4), "serverTime")
				for i, r in snap.regiments do
					local d = back.regiments[i]
					assert(d.id == r.id, "id")
					assert(near(d.x, r.x, 0.025 + 1e-6) and near(d.z, r.z, 0.025 + 1e-6), "position") -- (half a step, and float noise)
					local df = math.abs(((d.facing - r.facing + math.pi) % (2 * math.pi)) - math.pi)
					assert(df <= math.pi / 256 + 1e-9, "facing")
					assert(d.formation == r.formation and d.moraleState == r.moraleState, "enums")
					assert(d.strength == r.strength and d.flags == r.flags and d.targetId == r.targetId, "fields")
					assert(near(d.morale, r.morale, 0.5) and near(d.speed, r.speed, 0.125), "morale / speed")
				end
				if snap.masks then
					t.expect(back.masks).toEqual(snap.masks)
				end
			end
		end)

		t.it("rejects wrong lengths and bad enums", function()
			local state = battle()
			Battle.step(state)
			local b = SnapshotCodec.encode(SnapshotBuilder.snapshot(state, OPTS))
			t.expect(SnapshotCodec.decode(b, 15)).toBe(nil)
			local short = buffer.create(264)
			buffer.copy(short, 0, b, 0, 264)
			t.expect(SnapshotCodec.decode(short, 16)).toBe(nil)
			local long = buffer.create(250)
			buffer.copy(long, 0, b, 0, 249)
			t.expect(SnapshotCodec.decode(long, 16)).toBe(nil)
			buffer.writeu8(b, 9 + 6, 0xFF) -- formation 16, morale 16
			t.expect(SnapshotCodec.decode(b, 16)).toBe(nil)
		end)
	end)

	t.describe("EventCodec", function()
		t.it("round-trips every record kind", function()
			local batch: EventCodec.Batch = {
				battleId = 3,
				tick = 1234,
				records = {
					{ kind = "Death", regiment = 4, slot = 81, cause = "ball" },
					{ kind = "Death", regiment = 5, slot = 12, cause = "melee", by = 7 },
					{
						kind = "Volley",
						from = 1,
						to = 9,
						hits = 7,
						band = "Flank",
						cover = 0,
						spread = math.rad(4.2),
						seed = 4321,
						shooters = 4,
					},
					{
						kind = "RoundShot",
						from = 2,
						to = 10,
						hits = 3,
						raking = true,
						gx = 812.5,
						gz = 1033.25,
						sx = 1100,
						sz = 1250,
						heading = 64 / 256 * 2 * math.pi,
					},
					{ kind = "Shell", from = 2, to = 11, hits = 5, gx = 10, gz = 20, bx = 300, bz = 40, flight = 3 },
					{ kind = "MoraleState", regiment = 9, state = "Broken" },
					{ kind = "Formation", regiment = 5, formation = "Column", auto = true },
					{ kind = "Tickets", side1 = 498, side2 = 471 },
				},
			}
			t.expect(EventCodec.decode(EventCodec.encode(batch))).toEqual(batch)
		end)

		t.it("carries a battle's deaths and the exact tickets", function()
			local state = battle()
			local deaths = 0
			for _ = 1, 900 do
				Battle.step(state)
				local batch = EventCodec.decode(EventCodec.encode(SnapshotBuilder.events(state, OPTS))) :: any
				for _, r in batch.records do
					if r.kind == "Death" then
						deaths += 1
					elseif r.kind == "Tickets" then
						assert(r.side1 == state.tickets[1] and r.side2 == state.tickets[2], "tickets")
					end
				end
			end
			t.expect(deaths).toBeGreaterThan(0)
		end)

		-- Dec 24: the kill marker shows a player who his own regiment killed, volley or melee.
		t.it("every death from fire or steel names the regiment that killed him", function()
			local state = battle()
			local named, deaths = 0, 0
			for _ = 1, 900 do
				Battle.step(state)
				local batch = EventCodec.decode(EventCodec.encode(SnapshotBuilder.events(state, OPTS))) :: any
				for _, r in batch.records do
					if r.kind == "Death" then
						deaths += 1
						local killer = r.by and Battle.regiment(state, r.by)
						local dead = Battle.regiment(state, r.regiment)
						if killer and dead and killer.side ~= dead.side then
							named += 1
						end
					end
				end
			end
			t.expect(deaths).toBeGreaterThan(0)
			t.expect(named).toBe(deaths)
		end)

		t.it("rejects truncated and unknown records", function()
			local b = EventCodec.encode({
				battleId = 1,
				tick = 1,
				records = { { kind = "Death", regiment = 1, slot = 2, cause = "volley" } },
			})
			local cut = buffer.create(buffer.len(b) - 1)
			buffer.copy(cut, 0, b, 0, buffer.len(cut))
			t.expect(EventCodec.decode(cut)).toBe(nil)
			buffer.writeu8(b, 5, 99)
			t.expect(EventCodec.decode(b)).toBe(nil)
		end)
	end)

	t.describe("OrderCodec", function()
		t.it("is 8 bytes and round-trips kind, position, facing, arg and spacing", function()
			local b = OrderCodec.encode({ kind = "Move", x = 812.4, z = 33.3, facing = 1.2, arg = 1 })
			t.expect(buffer.len(b)).toBe(8)
			local o = OrderCodec.decode(b) :: OrderCodec.Wire
			t.expect(o.kind).toBe("Move")
			t.expect(o.x).toBeNear(812.4, 0.025)
			t.expect(o.z).toBeNear(33.3, 0.025)
			t.expect(o.facing :: number).toBeNear(1.2, math.pi / 255 + 1e-9)
			t.expect(o.arg).toBe(1)
			local none =
				OrderCodec.decode(OrderCodec.encode({ kind = "Halt", x = 0, z = 0, arg = 0 })) :: OrderCodec.Wire
			t.expect(none.facing).toBe(nil)
			t.expect(none.spacing).toBe(nil) -- a plain order keeps the regiment's own spacing
			local open =
				OrderCodec.decode(OrderCodec.encode({ kind = "Move", x = 0, z = 0, arg = 0, spacing = 1.75 })) :: OrderCodec.Wire
			t.expect(open.spacing :: number).toBeNear(1.75, 0.005)
		end)

		t.it("rejects wrong lengths, unknown kinds and non-buffers", function()
			t.expect(OrderCodec.decode(buffer.create(6))).toBe(nil)
			local b = buffer.create(8)
			buffer.writeu8(b, 0, 200)
			t.expect(OrderCodec.decode(b)).toBe(nil)
			t.expect(OrderCodec.decode("hello")).toBe(nil)
		end)
	end)
end
