--!strict
-- Dec 25, the code audit: guns pushed about by friends, guards losing their load without a shot, late
-- snapshots bringing the dead back, the colour party in "men lost", the battle's clock after a hitch.
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local KillTally = require("../src/shared/Lobby/KillTally")
local LobbyRules = require("../src/shared/Sim/LobbyRules")
local SnapshotOrder = require("../src/shared/Net/SnapshotOrder")
local TestKit = require("./lib/TestKit")

local B = Fixtures.realBalance

return function(t: TestKit.Kit)
	t.describe("Audit fixes (Dec 25)", function()
		for _, first in { "guns", "foot" } do
			t.it(`friends walking into guns in action don't move them ({first} the lower id)`, function()
				local gunId = if first == "guns" then 1 else 2
				local footId = 3 - gunId
				local guns: any = {
					id = gunId,
					side = 1,
					role = "Artillery",
					strength = 20,
					x = 0,
					z = 0,
					facing = 0,
					formation = "Unlimbered",
				}
				local foot: any = { id = footId, side = 1, strength = 40, x = 0, z = -60, facing = 0 }
				local s = Battle.new({
					seed = 1,
					balance = B,
					regiments = if first == "guns" then { guns, foot } else { foot, guns },
				} :: any)
				Battle.order(s, footId, { kind = "Move", x = 0, z = 0, facing = 0 })
				for _ = 1, 400 do
					Battle.step(s)
				end
				local r, f = Battle.regiment(s, gunId) :: any, Battle.regiment(s, footId) :: any
				t.expect(math.abs(r.x) + math.abs(r.z) < 1e-6).toBe(true)
				t.expect(f.z > -60).toBe(true) -- (it did walk up to them)
			end)
		end

		t.it("guards who can't hit an enemy at the edge of their range keep their load", function()
			for _, deg in { 0, 20, 40 } do
				local a = math.rad(deg)
				local s = Battle.new({
					seed = 1,
					balance = B,
					regiments = {
						{
							id = 1,
							side = 1,
							role = "Artillery",
							strength = 20,
							x = 0,
							z = 0,
							facing = 0,
							formation = "Unlimbered",
						},
						{
							id = 2,
							side = 2,
							strength = 40,
							x = math.sin(a) * 150,
							z = math.cos(a) * 150,
							facing = a + math.pi,
							holdFire = true,
						},
					},
				} :: any)
				local r = Battle.regiment(s, 1) :: any
				r.reload = 0
				for _, e in Battle.step(s) :: { any } do
					t.expect(e.kind == "Volley" and e.from == 1).toBe(false)
				end
				t.expect(r.reload <= 1).toBe(true)
			end
		end)

		t.it("knows a late snapshot from a new one, across the tick's wrap too", function()
			t.expect(SnapshotOrder.newer(11, 10)).toBe(true)
			t.expect(SnapshotOrder.newer(10, 10)).toBe(false)
			t.expect(SnapshotOrder.newer(9, 10)).toBe(false)
			t.expect(SnapshotOrder.newer(3, 65530)).toBe(true)
			t.expect(SnapshotOrder.newer(65530, 3)).toBe(false)
		end)

		t.it("a keyframe from before a death doesn't bring the man back; one from after decides", function()
			local died = { [2] = 21, [3] = 15 }
			local m = SnapshotOrder.mask({ true, true, true }, 20, died)
			t.expect(m[1]).toBe(true)
			t.expect(m[2]).toBe(false)
			t.expect(m[3]).toBe(true) -- (back since: the regiment respawned)
			t.expect(died[3]).toBe(nil)
			t.expect(SnapshotOrder.mask({ true, true, true }, 40, died)[2]).toBe(true)
		end)

		t.it("the colour party going down with the last man isn't in his men lost", function()
			local tally = KillTally.new()
			local mine: any = { id = 1, side = 1, killed = 0, strength = 0, x = 0, z = 0, facing = 0 }
			local state: any = {
				regiments = { mine },
				events = {
					{ kind = "Death", regiment = 1, slot = 40, cause = "melee", by = 2 },
					{ kind = "Death", regiment = 1, slot = 41, cause = "melee" },
					{ kind = "Death", regiment = 1, slot = 42, cause = "melee" },
				},
			}
			KillTally.step(tally, state.regiments, { [1] = 77 }, state)
			t.expect(tally.lost[77]).toBe(1)
		end)

		t.it("the battle's clock follows the battle once they are a second apart", function()
			t.expect(LobbyRules.resync(1000, 900, 100.4)).toBe(1000)
			t.expect(LobbyRules.resync(1000, 900, 104)).toBe(1004)
			t.expect(LobbyRules.resync(1000, 1002, -1)).toBe(1002)
		end)
	end)
end
