--!strict
-- Guns: limbering up and unlimbering, round shot or canister, and who serves them (Dec 24).
local Battery = require("../src/shared/Sim/Battery")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local OrderCodec = require("../src/shared/Net/OrderCodec")
local OrderRules = require("../src/shared/Net/OrderRules")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local SnapshotBuilder = require("../src/shared/Net/SnapshotBuilder")
local SnapshotCodec = require("../src/shared/Net/SnapshotCodec")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- A battery of 20 at the origin facing +z, and a line holding its fire at z = far.
local function battle(far: number, formation: string?, human: boolean?): (any, any)
	local state = Battle.new({
		seed = 4,
		balance = B,
		isHuman = if human
			then function(id: number): boolean
				return id == 1
			end
			else nil,
		regiments = {
			{
				id = 1,
				side = 1,
				role = "Artillery",
				strength = 20,
				x = 0,
				z = 0,
				facing = 0,
				formation = formation :: any,
			},
			{ id = 2, side = 2, strength = 40, x = 0, z = far, facing = math.pi },
		},
	})
	Battle.order(state, 2, { kind = "FireMode", holdFire = true })
	return state, Battle.regiment(state, 1)
end

local function run(state: any, seconds: number): { [string]: number }
	local seen: { [string]: number } = {}
	for _ = 1, math.round(seconds / B.tickSeconds) do
		for _, e in Battle.step(state) do
			seen[e.kind] = (seen[e.kind] or 0) + 1
		end
	end
	return seen
end

return function(t: TestKit.Kit)
	t.describe("Battery", function()
		t.it("has two guns for 20 men, ten to a gun, each with a place of his own", function()
			local _, r = battle(300)
			t.expect(#r.gunReload).toBe(2)
			t.expect(r.formation).toBe("Unlimbered")
			for _, formation in { "Limbered", "Unlimbered" } do
				r.formation = formation
				local layout = RegimentSim.layout(r)
				for a = 1, 22 do
					for b = a + 1, 22 do
						local p, q = layout[a], layout[b]
						t.expect((p.x - q.x) ^ 2 + (p.z - q.z) ^ 2 > 1.5 ^ 2).toBe(true)
					end
				end
			end
		end)

		t.it("fires only unlimbered, and takes 6 s to unlimber", function()
			local state, r = battle(300, "Limbered")
			t.expect(run(state, 10).RoundShot).toBe(nil)
			Battle.order(state, 1, { kind = "Formation", formation = "Unlimbered" })
			t.expect(run(state, B.artillery.limberSeconds - 0.5).RoundShot).toBe(nil)
			t.expect(r.formingTo).toBe("Unlimbered")
			t.expect(run(state, 2).RoundShot).toBe(2)
			t.expect(r.formingTo).toBe(nil)
		end)

		t.it("in action it will not move until told to limber up; then it goes, and stays limbered there", function()
			local state, r = battle(600)
			Battle.order(state, 1, { kind = "Move", x = 0, z = -100 })
			Battle.order(state, 1, { kind = "Follow", on = true })
			run(state, 3)
			t.expect(r.formation).toBe("Unlimbered")
			t.expect(r.following == true or r.move ~= nil or #r.waypoints > 0).toBe(false)
			Battle.order(state, 1, { kind = "Formation", formation = "Limbered" })
			run(state, 1)
			Battle.order(state, 1, { kind = "Move", x = 0, z = -100 })
			run(state, B.artillery.limberSeconds - 1.5)
			t.expect(RegimentSim.distance(r.x, r.z, 0, 0) < 0.1).toBe(true)
			t.expect(r.formation).toBe("Limbered")
			run(state, 40)
			t.expect(RegimentSim.distance(r.x, r.z, 0, -100) < 1).toBe(true)
			t.expect(r.formation).toBe("Limbered")
			t.expect(r.formingTo).toBe(nil)
		end)

		t.it("told to unlimber on the road, stops there and does", function()
			local state, r = battle(600, "Limbered")
			Battle.order(state, 1, { kind = "Move", x = 0, z = 200 })
			run(state, 5)
			Battle.order(state, 1, { kind = "Formation", formation = "Unlimbered" })
			run(state, 8)
			t.expect(r.formation).toBe("Unlimbered")
			t.expect(r.move).toBe(nil)
			t.expect(r.z > 5 and r.z < 100).toBe(true)
		end)

		t.it("turned back half way, takes as long again as it had spent", function()
			local state, r = battle(600, "Limbered")
			Battle.order(state, 1, { kind = "Formation", formation = "Unlimbered" })
			run(state, 2)
			Battle.order(state, 1, { kind = "Formation", formation = "Limbered" })
			run(state, 1)
			t.expect(r.formingTo).toBe("Limbered")
			run(state, 1.5)
			t.expect(r.formingTo).toBe(nil)
			t.expect(r.formation).toBe("Limbered")
		end)

		t.it("a turn on the spot turns the guns slowly without limbering up", function()
			local state, r = battle(600)
			Battle.order(state, 1, { kind = "Move", x = 1, z = 0, facing = math.rad(60) })
			run(state, 2)
			t.expect(r.formation).toBe("Unlimbered")
			t.expect(r.facing < math.rad(40)).toBe(true)
			run(state, 6)
			t.expect(math.abs(r.facing - math.rad(60)) < 0.01).toBe(true)
		end)

		t.it("fires what it is told: canister holds its fire beyond 120, round shot goes at any range", function()
			local state = battle(200)
			Battle.order(state, 1, { kind = "Shot", shot = "canister" })
			t.expect(run(state, 20).Canister).toBe(nil)
			state = battle(90)
			Battle.order(state, 1, { kind = "Shot", shot = "canister" })
			local seen = run(state, 20)
			t.expect((seen.Canister or 0) >= 2).toBe(true)
			t.expect(seen.RoundShot).toBe(nil)
			state = battle(90)
			Battle.order(state, 1, { kind = "Shot", shot = "round" })
			seen = run(state, 20)
			t.expect((seen.RoundShot or 0) >= 2).toBe(true)
			t.expect(seen.Canister).toBe(nil)
		end)

		t.it("a person's guns fire round shot until told; a bot's choose by range", function()
			t.expect(run(battle(90, nil, true), 3).Canister).toBe(nil)
			t.expect(run(battle(90), 3).Canister).toBe(2)
		end)

		t.it("a loaded gun draws its charge before the other shot", function()
			local state, r = battle(300, "Limbered")
			Battle.order(state, 1, { kind = "Shot", shot = "canister" })
			Battle.step(state)
			t.expect(r.gunReload[1]).toBe(B.artillery.swapSeconds)
		end)

		t.it("fills the serving places first, lends men to a short gun, and loads slower with fewer", function()
			local alive = table.create(20, true)
			alive[2] = false
			local posts = Battery.posts(alive, 20, 2)
			t.expect(posts[1][2]).toBe(10) -- the last guard takes the sponge
			t.expect(Battery.crew(posts[1])).toBe(9)
			for i = 1, 10 do
				alive[i] = false
			end
			posts = Battery.posts(alive, 20, 2)
			t.expect(Battery.crew(posts[1])).toBe(3)
			t.expect(Battery.crew(posts[2])).toBe(7)
			t.expect(Battery.loadRate(10, 10)).toBe(1)
			t.expect(Battery.loadRate(3, 10)).toBe(0.6)
			t.expect(Battery.loadRate(4, 4)).toBe(1)
		end)

		t.it("its guards fire muskets at what comes near, not far off", function()
			local near = battle(100)
			Battle.order(near, 1, { kind = "Shot", shot = "round" })
			t.expect((run(near, 5).Volley or 0) > 0).toBe(true)
			t.expect(run(battle(300), 25).Volley).toBe(nil)
			local _, r = battle(100)
			t.expect(#Battery.guards(r)).toBe(6)
		end)

		t.it("broken, runs with its teams", function()
			local state, r = battle(300)
			r.morale = 0
			run(state, 0.5)
			t.expect(r.moraleState).toBe("Broken")
			t.expect(r.formation).toBe("Limbered")
		end)

		t.it("goes over the wire: the orders, the state, the shot and the loading", function()
			local state, r = battle(300, "Limbered")
			local ctx = { state = state, regimentId = 1, originX = -500, originZ = -500, halfSize = 500 }
			local function send(kind: string, arg: number): any
				local wire = OrderCodec.decode(OrderCodec.encode({ kind = kind, x = 0, z = 0, arg = arg }))
				return OrderRules.toSim(wire, ctx)
			end
			t.expect(send("Formation", OrderRules.formationArg("Unlimbered")).formation).toBe("Unlimbered")
			t.expect(send("Formation", OrderRules.formationArg("Line"))).toBe(nil)
			t.expect(send("Shot", 0).shot).toBe("round")
			Battle.order(state, 1, send("Shot", 1))
			Battle.order(state, 1, send("Formation", OrderRules.formationArg("Unlimbered")))
			Battle.step(state)
			local snap = SnapshotBuilder.snapshot(state, { battleId = 1, originX = -500, originZ = -500 })
			local got = (SnapshotCodec.decode(SnapshotCodec.encode(snap), 2) :: any).regiments[1]
			t.expect(SnapshotCodec.FORMATIONS[got.formation]).toBe("Unlimbered")
			t.expect(bit32.btest(got.flags, SnapshotCodec.FLAGS.canister)).toBe(true)
			t.expect(bit32.btest(got.flags, SnapshotCodec.FLAGS.changingFormation)).toBe(true)
			t.expect(got.reloadPhase < 255).toBe(true)
			t.expect(got.files).toBe(2)
			ctx.regimentId = 2
			t.expect(send("Shot", 1)).toBe(nil)
			t.expect(r.shot).toBe("canister")
		end)
	end)
end
