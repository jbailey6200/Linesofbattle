--!strict
-- A battery reached by the enemy (Jeremy Dec 24): riders in the saddle, guards beside them, crews with rammers.
local Battery = require("../src/shared/Sim/Battery")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function charged(seed: number): (any, any, any)
	local state = Battle.new({
		seed = seed,
		balance = B,
		regiments = {
			{ id = 1, side = 1, role = "Artillery", strength = 20, x = 0, z = 0, facing = 0, holdFire = true },
			{ id = 2, side = 2, strength = 40, x = 0, z = 50, facing = math.pi, holdFire = true },
		},
	} :: any)
	Battle.order(state, 1, { kind = "FireMode", holdFire = true })
	Battle.order(state, 2, { kind = "FireMode", holdFire = true })
	Battle.order(state, 2, { kind = "Charge", targetId = 1 })
	return state, Battle.regiment(state, 1), Battle.regiment(state, 2)
end

local function untilBrawl(state: any, r: any): boolean
	for _ = 1, 400 do
		Battle.step(state)
		if r.brawl then
			return true
		end
	end
	return false
end

return function(t: TestKit.Kit)
	t.describe("A battery hand to hand", function()
		t.it("puts its four riders in the saddle and nobody else, and none stay back with the colours", function()
			local state, r = charged(3)
			t.expect(untilBrawl(state, r)).toBe(true)
			local mounted, back = 0, 0
			for _, f in r.fighters do
				if f.mounted then
					mounted += 1
					back += if f.colours then 1 else 0
				end
			end
			t.expect(mounted).toBe(4)
			t.expect(back).toBe(0)
			local gunners = 0
			for _ in r.gunners do
				gunners += 1
			end
			t.expect(gunners).toBe(10)
			-- (Jeremy Dec 24: "the guns go everywhere when theyre charged") The battery is where its guns are.
			local x, z, facing = r.x, r.z, r.facing
			for _ = 1, 60 do
				Battle.step(state)
				t.expect(math.abs(r.x - x) + math.abs(r.z - z) + math.abs(r.facing - facing) < 1e-6).toBe(true)
			end
		end)

		t.it(
			"is no match for a line, but costs it men; on foot again afterwards, and fires no gun meanwhile",
			function()
				local lineLost, gunsLost = 0, 0
				for seed = 1, 12 do
					local state, r, line = charged(seed)
					untilBrawl(state, r)
					local shots = 0
					for _ = 1, 600 do
						for _, e in Battle.step(state) do
							shots += if e.kind == "RoundShot" or e.kind == "Canister" then 1 else 0
						end
						if r.brawl == nil then
							break
						end
					end
					t.expect(shots).toBe(0)
					lineLost += 40 - line.strength
					gunsLost += 20 - r.strength
					for _, m in r.men or {} do
						t.expect(m.mounted == true and r.brawl == nil).toBe(false)
					end
				end
				print(string.format("  (a charging line loses %.1f, the battery %.1f)", lineLost / 12, gunsLost / 12))
				t.expect(gunsLost > lineLost).toBe(true)
				t.expect(lineLost / 12 > 1).toBe(true)
			end
		)

		t.it("riders are the two mounted places of each gun", function()
			local alive = table.create(20, true)
			local riders, crew = Battery.riders(alive, 20, 2)
			for _, slot in { 6, 7, 16, 17 } do
				t.expect(riders[slot]).toBe(true)
			end
			t.expect(riders[8]).toBe(nil)
			t.expect(crew[1] and crew[15]).toBe(true)
			t.expect(crew[8]).toBe(nil)
		end)
	end)
end
