--!strict
-- Mortars (Jeremy Dec 24): bombs thrown in a high arc, hurting everyone near where they land.
local BrassLayout = require("../src/client/UI/BrassLayout")
local Artillery = require("../src/shared/Sim/Artillery")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local BatteryDrill = require("../src/shared/Sim/BatteryDrill")
local ContextBar = require("../src/client/Input/ContextBar")
local Grid = require("../src/shared/Sim/Grid")
local GunDrill = require("../src/client/Render/Anim/GunDrill")
local GunStats = require("../src/shared/Config/GunStats")
local SimpleBots = require("../src/shared/Sim/SimpleBots")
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

-- The small brass one, which its crew can carry.
local function royal(): { [string]: any }
	local b = battery()
	b.gunType, b.arms = nil, { gun = "gun_royal" }
	return b
end

local ROYAL: any = {
	drill = "royal",
	limber = "",
	towTurn = 0,
	towBehind = 0,
	seats = {},
	reach = { muzzle = 0, vent = 0, trail = 0 },
}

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
			t.expect(math.sin(f)).toBeLessThan(-0.4)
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

		t.it("the small one is picked up, carried slowly and set down again, and fires only where it stands", function()
			local s = Battle.new({ seed = 1, balance = B, regiments = { royal(), line(2, 2, 0, 420) } :: any })
			local r = s.regiments[1]
			local bombs = 0
			local function count(e)
				bombs += if e.kind == "Shell" then 1 else 0
			end
			Battle.order(s, 1, { kind = "Move", x = 0, z = 200 } :: any)
			run(s, 5, count)
			t.expect(math.abs(r.z) < 1).toBe(true) -- on the ground it stays, until it is told
			Battle.order(s, 1, { kind = "Formation", formation = "Limbered" } :: any)
			run(s, 1, count)
			t.expect(r.formingTo).toBe("Limbered")
			run(s, 6, count)
			t.expect(r.formingTo).toBe(nil)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 200 } :: any)
			Battle.order(s, 1, { kind = "Pace", run = true } :: any)
			t.expect(r.running).toBe(false)
			run(s, 20, count)
			t.expect(r.z > 60 and r.z < 90).toBe(true) -- about 4 studs a second
			run(s, 60, count)
			t.expect(math.abs(r.z - 200) < 5).toBe(true)
			t.expect(bombs).toBe(0) -- (the line has long been in range)
			Battle.order(s, 1, { kind = "Formation", formation = "Unlimbered" } :: any)
			run(s, 5, count)
			t.expect(bombs).toBe(0)
			run(s, 30, count)
			t.expect(bombs > 0).toBe(true)
		end)

		t.it("the big ones stay where they are", function()
			for _, gun in { "gun_mortar", "gun_teninch" } do
				local b = royal()
				b.arms = { gun = gun }
				local s = Battle.new({ seed = 1, balance = B, regiments = { b } :: any })
				Battle.order(s, 1, { kind = "Formation", formation = "Limbered" } :: any)
				t.expect(s.regiments[1].formation).toBe("Unlimbered")
			end
		end)

		t.it("a bot carries it up behind the foot, sets it down in range and throws", function()
			local eyes = line(3, 1, 60, -150)
			eyes.facing = 0
			local s = Battle.new({ seed = 3, balance = B, regiments = { royal(), line(2, 2, 0, 0), eyes } :: any })
			local r = s.regiments[1]
			r.z, r.formation = -480, "Limbered"
			local bots = SimpleBots.new(function(id)
				return id ~= 1
			end)
			local bombs = 0
			for _ = 1, 1500 do
				SimpleBots.step(bots, s)
				for _, e in Battle.step(s) :: { any } do
					bombs += if e.kind == "Shell" then 1 else 0
				end
			end
			t.expect(r.formation).toBe("Unlimbered")
			t.expect(bombs > 1).toBe(true)
		end)

		t.it("its men lift it, march with it and set it down without a jump, clear of one another", function()
			local function at(phase: any, time: number, walked: number, march: number): GunDrill.Plan
				return GunDrill.plan(
					{ phase = phase, t = time, reload = 22, side = 1, walked = walked, march = march },
					ROYAL
				)
			end
			local steps: { GunDrill.Plan } = { at("Unlimbered", 60, 0, 0) }
			for i = 0, 120 do
				table.insert(steps, at("Limbering", i / 20, 0, 0))
			end
			for i = 0, 100 do -- off, 60 studs, and halted
				local march = math.clamp(math.min(i, 100 - i) / 10, 0, 1)
				table.insert(steps, at("Limbered", i / 20, i * 0.2, march))
			end
			for i = 0, 120 do
				table.insert(steps, at("Unlimbering", i / 20, 20, 0))
			end
			table.insert(steps, at("Unlimbered", 60, 0, 0))
			local highest = 0
			for i, plan in steps do
				highest = math.max(highest, plan.rise or 0)
				local before = steps[i - 1]
				if before then
					t.expect(math.abs((plan.rise or 0) - (before.rise or 0)) < 0.15).toBe(true)
				end
				for a = 1, 5 do
					local man = plan.men[a]
					local f = man and man.frame
					local old = before and before.men[a] and before.men[a].frame
					if f and old then
						t.expect(math.abs(f.x - old.x) + math.abs(f.z - old.z) < 0.5).toBe(true)
						for j, pose in f.joints do -- no limb swings half round between two frames
							local was = old.joints[j]
							local dot = 0
							for q = 4, 7 do
								dot += pose[q] * was[q]
							end
							t.expect(math.abs(dot)).toBeGreaterThan(0.85)
						end
					end
					for b = a + 1, 5 do
						local other = plan.men[b] and plan.men[b].frame
						if f and other then
							local apart = math.sqrt((f.x - other.x) ^ 2 + (f.z - other.z) ^ 2)
							t.expect(apart).toBeGreaterThan(1.4)
						end
					end
				end
			end
			t.expect(highest).toBeNear(1.25, 0.1)
			local carried = at("Limbered", 1, 3, 1)
			for place = 1, 5 do -- the rules have them where they are drawn
				local f, p = carried.men[place].frame :: any, BatteryDrill.Carried[place]
				t.expect(math.abs(f.x - p.x) + math.abs(f.z - p.z) < 0.15).toBe(true)
			end
		end)

		t.it("its buttons say what is being done with it", function()
			local s = Strings.Hud
			for _, touch in { false, true } do
				local function item(formation: string, changing: boolean, id: string): any
					local view: any = {
						role = "Artillery",
						formation = formation,
						changing = changing,
						mortar = true,
						carried = true,
						canOrder = true,
					}
					for _, it in BrassLayout.items(view, touch, 1, Strings) do
						if it.id == id then
							return it
						end
					end
					return nil
				end
				t.expect(item("Unlimbered", false, "Formation").label).toBe(s.FormCarry)
				t.expect(item("Limbered", true, "Formation").label).toBe(s.PickingUp)
				t.expect(item("Limbered", false, "Formation").label).toBe(s.FormSetDown)
				t.expect(item("Unlimbered", true, "Formation").label).toBe(s.SettingDown)
				t.expect(item("Unlimbered", false, "Round").dim).toBe(false)
				t.expect(item("Limbered", false, "Round").dim).toBe(true)
				t.expect(item("Unlimbered", true, "Round").dim).toBe(true)
				t.expect(item("Limbered", false, "Follow") ~= nil).toBe(true)
				t.expect(item("Limbered", false, "Run")).toBe(nil)
			end
		end)

		t.it("the crew loads as long as the rules say", function()
			t.expect(GunStats.seconds("royal")).toBe(B.mortar.interval)
		end)
	end)
end
