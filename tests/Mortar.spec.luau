--!strict
-- Mortars (Jeremy Dec 24): bombs thrown in a high arc, hurting everyone near where they land.
local BrassLayout = require("../src/client/UI/BrassLayout")
local Artillery = require("../src/shared/Sim/Artillery")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local ContextBar = require("../src/client/Input/ContextBar")
local Grid = require("../src/shared/Sim/Grid")
local GunStats = require("../src/shared/Config/GunStats")
local SimTypes = require("../src/shared/Sim/SimTypes")
local Strings = require("../src/shared/Strings")
local TargetChoice = require("../src/client/Input/TargetChoice")
local TestKit = require("./lib/TestKit")
local UnitTest = require("../src/shared/Net/UnitTestRules")

local B: SimTypes.Balance = Balance :: any

local function battery(): { [string]: any }
	return {
		id = 1,
		side = 1,
		role = "Artillery",
		strength = 20,
		guns = 2,
		gunType = "mortar",
		x = 0,
		z = 0,
		facing = 0,
	}
end

local function line(id: number, side: number, x: number, z: number): { [string]: any }
	return { id = id, side = side, strength = 40, x = x, z = z, facing = math.pi, holdFire = true }
end

local function run(state: SimTypes.BattleState, seconds: number, each: (SimTypes.Event) -> ())
	for _ = 1, math.round(seconds / B.tickSeconds) do
		for _, e in Battle.step(state) do
			each(e)
		end
	end
end

return function(t: TestKit.Kit)
	t.describe("Mortars", function()
		t.it("nobody dies before the bomb lands, and then only near it", function()
			local s = Battle.new({ seed = 4, balance = B, regiments = { battery(), line(2, 2, 0, 250) } :: any })
			local firstShot: number? = nil
			local flight, kills, bombs = 0, 0, 0
			run(s, 90, function(e)
				if e.kind == "Shell" then
					bombs += 1
					t.expect(e.hits).toBe(0)
					if firstShot == nil then
						firstShot, flight = s.time, e.flight
					end
				elseif e.kind == "Death" then
					kills += 1
					t.expect(e.cause).toBe("shell")
					t.expect(s.time - (firstShot :: number) >= flight - 2 * B.tickSeconds).toBe(true)
				end
			end)
			t.expect(flight > 2.5 and flight < 4.5).toBe(true)
			t.expect(bombs).toBeGreaterThan(4)
			t.expect(kills).toBeGreaterThan(4)
			t.expect(kills / bombs <= B.mortar.maxKills).toBe(true)
		end)

		t.it("one bomb hurts every enemy regiment in reach of it, never its own side", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { battery(), line(2, 2, 0, 250), line(4, 2, 0, 256), line(3, 1, 0, 262) } :: any,
			})
			local hit: { [number]: number } = {}
			s.bombs = { { from = 1, x = 0, z = 0, at = 0, toX = 0, toZ = 253 } }
			run(s, 0.2, function(e)
				if e.kind == "Death" then
					hit[e.regiment] = (hit[e.regiment] or 0) + 1
				end
			end)
			t.expect((hit[2] or 0) > 0).toBe(true)
			t.expect((hit[4] or 0) > 0).toBe(true)
			t.expect(hit[3]).toBe(nil)
		end)

		t.it("a regiment that has moved off is missed", function()
			local s = Battle.new({ seed = 1, balance = B, regiments = { battery(), line(2, 2, 0, 250) } :: any })
			s.bombs = { { from = 1, x = 0, z = 0, at = 0, toX = 0, toZ = 200 } }
			local kills = 0
			run(s, 0.2, function(e)
				kills += if e.kind == "Death" then 1 else 0
			end)
			t.expect(kills).toBe(0)
		end)

		t.it("can't throw at anyone too near, and never moves or limbers", function()
			local s = Battle.new({ seed = 1, balance = B, regiments = { battery(), line(2, 2, 0, 80) } :: any })
			Battle.order(s, 1, { kind = "Formation", formation = "Limbered" } :: any)
			Battle.order(s, 1, { kind = "Move", x = 0, z = -100 } :: any)
			local bombs = 0
			run(s, 30, function(e)
				bombs += if e.kind == "Shell" then 1 else 0
			end)
			t.expect(bombs).toBe(0)
			t.expect(s.regiments[1].formation).toBe("Unlimbered")
			t.expect(math.abs(s.regiments[1].z) < 1).toBe(true)
		end)

		t.it("throws over a hill only at whom its side can see: friends spot for it", function()
			local grid = Grid.new(100, 100, 10, -500, -500)
			for i = 0, 100 do
				grid.heights[60 * 101 + i + 1] = 40 -- a ridge along z = 100
			end
			local function bombs(friend: any?, pick: number?, seconds: number?): { [number]: number }
				local list: { any } = { battery(), line(2, 2, 0, 200), line(4, 2, 60, 260) }
				if friend then
					table.insert(list, friend)
				end
				local s = Battle.new({ seed = 1, balance = B, grid = grid, regiments = list } :: any)
				if pick then
					Battle.order(s, 1, { kind = "Target", targetId = pick } :: any)
				end
				local at: { [number]: number } = {}
				run(s, seconds or 40, function(e)
					if e.kind == "Shell" then
						at[e.to] = (at[e.to] or 0) + 1
					end
				end)
				return at
			end
			t.expect(next(bombs(nil))).toBe(nil)
			local eyes = line(3, 1, -200, 180) -- beyond the ridge
			local closest = bombs(eyes)
			t.expect(closest[2] or 0).toBeGreaterThan(1)
			t.expect(closest[4]).toBe(nil)
			local picked = bombs(eyes, 4)
			t.expect(picked[4] or 0).toBeGreaterThan(1)
			t.expect(picked[2]).toBe(nil)

			local s = Battle.new({
				seed = 1,
				balance = B,
				grid = grid,
				regiments = { battery(), line(2, 2, 0, 200), eyes, line(5, 2, 0, 95) },
			} :: any)
			s.regiments[4].z = 92 -- on this side of it: the battery sees that one itself
			local marks = Artillery.marks(s, s.regiments[1])
			t.expect(#marks).toBe(2)
			t.expect(marks[1].spotted).toBe("own")
			t.expect(marks[2].spotted).toBe("friend")
		end)

		t.it("turns to the closest it can throw at, not to one too near or unseen", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = { battery(), line(2, 2, 0, -80), line(4, 2, -200, 0) },
			} :: any)
			run(s, 25, function() end)
			local f = s.regiments[1].facing
			t.expect(math.sin(f)).toBeLessThan(-0.8)
		end)

		t.it("reads the server's list of them", function()
			local ids, spotted = TargetChoice.marks("4,7s")
			t.expect(ids).toEqual({ 4, 7 })
			t.expect(spotted[7]).toBe(true)
			t.expect(spotted[4]).toBe(nil)
			t.expect(#(TargetChoice.marks(nil))).toBe(0)
		end)

		t.it("the testing ground serves the gun that was picked, on both sides", function()
			local setup = UnitTest.setup("Artillery", 1, "Artillery", 1, nil, "teninch")
			for _, spec in UnitTest.roster(setup :: any, 40) do
				t.expect(spec.gunType).toBe("mortar")
				t.expect(spec.arms).toEqual({ gun = "teninch" })
			end
			local light = UnitTest.setup("Artillery", 1, "Line", 1, nil, "french") :: any
			t.expect(UnitTest.roster(light, 40)[1].gunType).toBe(nil)
			t.expect(UnitTest.setup("Artillery", 1, "Line", 1, nil, "laser")).toBe(nil)
		end)

		t.it("its bar has Bombs, and nothing to limber or move with", function()
			local view: any = { role = "Artillery", formation = "Unlimbered", mortar = true, canOrder = true }
			for _, touch in { false, true } do
				local seen: { [string]: string } = {}
				for _, it in BrassLayout.items(view, touch, 1, Strings) do
					seen[it.id] = it.label
				end
				t.expect(seen.RoundShot).toBe(Strings.Belt.Bombs)
				t.expect(seen.Canister).toBe(nil)
				t.expect(seen.Formation).toBe(nil)
				t.expect(seen.Follow).toBe(nil)
			end
			for _, b in (ContextBar :: any).buttons(view, Strings) do
				t.expect(b.id == "Formation" or b.id == "Follow").toBe(false)
			end
		end)

		t.it("the crew loads as long as the rules say", function()
			t.expect(GunStats.seconds("royal")).toBe(B.mortar.interval)
		end)
	end)
end
