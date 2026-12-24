--!strict
-- Riders with pistols: when they fire (Sim/Fire, Balance weapons.pistol) and what each is seen doing (PistolClips).
local Arcs = require("../src/shared/Sim/Arcs")
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local PistolClips = require("../src/client/Render/Anim/PistolClips")
local PistolKeys = require("../src/client/Render/Anim/PistolKeys")
local TestKit = require("./lib/TestKit")
local UnitTest = require("../src/shared/Net/UnitTestRules")

local B = Fixtures.realBalance

local function battle(away: number, arms: any): (any, any)
	local s = Battle.new({
		seed = 3,
		balance = B,
		regiments = {
			{ id = 1, side = 1, role = "Cavalry", strength = 20, x = 0, z = 0, facing = 0, arms = arms },
			{ id = 2, side = 2, role = "Line", strength = 40, x = 0, z = away, facing = 0 }, -- its back to them
		} :: any,
	})
	local foot = Battle.regiment(s, 2) :: any
	foot.holdFire, foot.holdFacing = true, true
	return s, Battle.regiment(s, 1) :: any
end

-- The times regiment 1 fires in `seconds`.
local function volleys(s: any, seconds: number): { any }
	local out = {}
	local till = s.time + seconds
	while s.time < till do
		for _, e in Battle.step(s) :: { any } do
			if e.kind == "Volley" and e.from == 1 then
				table.insert(out, { at = s.time, shooters = e.shooters })
			end
		end
	end
	return out
end

return function(t: TestKit.Kit)
	t.describe("Riders' pistols", function()
		local PISTOL = { pistol = "pist_american" }
		t.it("only horse with pistols fires, and only close", function()
			t.expect(#volleys(battle(30, nil), 40)).toBe(0)
			t.expect(#volleys(battle(100, PISTOL), 40)).toBe(0)
			t.expect(#volleys(battle(30, PISTOL), 10)).toBe(1)
		end)
		t.it("only the front rank fires, then it loads for about 30 seconds", function()
			local s, r = battle(30, PISTOL)
			local front = #Arcs.firingSlots(r, B)
			local all = volleys(s, 50)
			t.expect(#all).toBe(2)
			t.expect(front > 0 and front <= 12).toBe(true)
			t.expect(all[1].shooters <= front and all[1].shooters > 0).toBe(true)
			t.expect(all[2].at - all[1].at > 24).toBe(true)
		end)
		t.it("not on the move: they halt, draw, then fire", function()
			local s, r = battle(110, PISTOL)
			Battle.order(s, 1, { kind = "Move", x = 0, z = 80, facing = 0 } :: any)
			local halted, fired = nil, nil
			while s.time < 40 and fired == nil do
				local events = Battle.step(s) :: { any }
				if r.move == nil and not r.marching and r.z > 60 then
					halted = halted or s.time
				end
				for _, e in events do
					if e.kind == "Volley" and e.from == 1 then
						fired = s.time
					end
				end
			end
			t.expect(halted ~= nil and fired ~= nil).toBe(true)
			t.expect((fired :: any) - (halted :: any) >= (B :: any).weapons.pistol.draw - 0.3).toBe(true)
		end)
		t.it("hold fire holds", function()
			local s, r = battle(30, PISTOL)
			r.holdFire = true
			t.expect(#volleys(s, 20)).toBe(0)
		end)
	end)
	t.describe("PistolClips", function()
		t.it("draws, aims, waits for his moment, fires, puts it back, and sits until he has loaded", function()
			local m = PistolClips.new()
			t.expect((PistolClips.clip(m, true, nil, 0))).toBe("ride_pistol_draw")
			t.expect((PistolClips.clip(m, true, nil, 1))).toBe("ride_pistol_aim")
			t.expect((PistolClips.clip(m, false, -0.4, 2))).toBe("ride_pistol_aim")
			t.expect((PistolClips.clip(m, false, 0.1, 2.5))).toBe("ride_pistol_fire")
			t.expect((PistolClips.clip(m, false, 0.8, 3.2))).toBe("ride_pistol_stow")
			t.expect((PistolClips.clip(m, false, 1.6, 4))).toBe(nil)
			t.expect((PistolClips.clip(m, true, nil, 35))).toBe("ride_pistol_draw")
		end)
		t.it("puts it back when the enemy goes, and at once when he rides", function()
			local m = PistolClips.new()
			PistolClips.clip(m, true, nil, 0)
			t.expect((PistolClips.clip(m, false, nil, 1))).toBe("ride_pistol_stow")
			PistolClips.away(m)
			t.expect((PistolClips.clip(m, false, nil, 1.1))).toBe(nil)
		end)
		t.it("has the clips' own lengths", function()
			for name, seconds in
				{
					draw = PistolClips.DRAW,
					aim = PistolClips.AIM,
					fire = PistolClips.FIRE,
					stow = PistolClips.STOW,
				}
			do
				t.expect(math.abs(PistolKeys.clips["ride_pistol_" .. name].seconds - seconds) < 0.011).toBe(true)
			end
		end)
	end)
	t.describe("Riders on the testing ground", function()
		t.it("carry what was picked, and only a known pick is taken", function()
			t.expect(UnitTest.setup("Cavalry", 1, "Line", 1, "Cannons")).toBe(nil)
			t.expect(UnitTest.setup("Cavalry", 1, "Line", 1, 3)).toBe(nil)
			local setup = UnitTest.setup("Cavalry", 1, "Line", 1, "Pistols") :: UnitTest.Setup
			local specs = UnitTest.roster(setup, 40)
			t.expect(specs[1].arms.pistol).toBe("pist_american")
			t.expect(specs[2].arms).toBe(nil)
			local lance = UnitTest.roster(UnitTest.setup("Cavalry", 1, "Line", 1, "Lance") :: UnitTest.Setup, 40)
			t.expect(lance[1].arms.blade).toBe("lance_french")
		end)
	end)
end
