--!strict
-- The clash (Jeremy Dec 22): a charge that reaches a foot line dissolves both into one brawl.
local Battle = require("../src/shared/Sim/Battle")
local Brawl = require("../src/shared/Sim/Brawl")
local BrawlClips = require("../src/client/Render/Anim/BrawlClips")
local Fixtures = require("./lib/Fixtures")
local StatTiers = require("../src/shared/Config/StatTiers")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

local function fight(seed: number, extra: { any }?): any
	local specs: { any } = {
		{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0, holdFire = true },
		{ id = 2, side = 2, strength = 40, x = 0, z = 50, facing = math.pi, holdFire = true },
	}
	for _, s in extra or {} do
		table.insert(specs, s)
	end
	local s = Battle.new({ seed = seed, balance = B, regiments = specs })
	Battle.order(s, 1, { kind = "Charge", targetId = 2 })
	return s
end

local function stepUntil(s: any, ticks: number, pred: (any) -> boolean): boolean
	for _ = 1, ticks do
		Battle.step(s)
		if pred(s) then
			return true
		end
	end
	return false
end

local function alive(r: any): { any }
	local out = {}
	for _, f in r.fighters or {} do
		table.insert(out, f.pos)
	end
	return out
end

return function(t: TestKit.Kit)
	t.describe("The clash (Dec 22)", function()
		t.it("dissolves both regiments into one brawl, everyone engaged within a few seconds", function()
			local s = fight(1)
			t.expect(stepUntil(s, 200, function(st: any): boolean
				return Battle.regiment(st, 1).brawl ~= nil
			end)).toBe(true)
			local a, b = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			t.expect(a.brawl).toBe(b.brawl)
			-- 4 s on, nearly every soldier outside the colour party has a man to fight.
			for _ = 1, 40 do
				Battle.step(s)
			end
			local engaged, total = 0, 0
			for _, r in { a, b } do
				for _, f in r.fighters or {} do
					if not f.colours then
						total += 1
						if f.target ~= nil then
							engaged += 1
						end
					end
				end
			end
			t.expect(total).toBeGreaterThan(20)
			t.expect(engaged / total).toBeGreaterThan(0.8)
		end)

		t.it("doesn't refill the ranks, and keeps bodies apart (no two men in one spot)", function()
			local s = fight(2)
			stepUntil(s, 200, function(st: any): boolean
				return Battle.regiment(st, 1).brawl ~= nil
			end)
			for _ = 1, 60 do
				Battle.step(s)
			end
			local men = {}
			for _, id in { 1, 2 } do
				local r = Battle.regiment(s, id) :: any
				t.expect(r.move).toBe(nil) -- nobody walks back to a slot
				for _, m in alive(r) do
					table.insert(men, m)
				end
			end
			local close = 0
			for i = 1, #men do
				for j = i + 1, #men do
					local d = math.sqrt((men[i].x - men[j].x) ^ 2 + (men[i].z - men[j].z) ^ 2)
					if d < 1.2 then
						close += 1
					end
				end
			end
			t.expect(close <= 2).toBe(true)
		end)

		t.it("ends with the winners re-formed around their colours", function()
			local s = fight(3)
			stepUntil(s, 200, function(st: any): boolean
				return Battle.regiment(st, 1).brawl ~= nil
			end)
			t.expect(stepUntil(s, 1200, function(st: any): boolean
				return Battle.regiment(st, 1).brawl == nil
			end)).toBe(true)
			local winner = if Battle.regiment(s, 1).strength > 0 then Battle.regiment(s, 1) else Battle.regiment(s, 2)
			t.expect((winner :: any).brawl).toBe(nil)
			t.expect((winner :: any).fighters).toBe(nil)
		end)

		t.it("lets a third regiment join the brawl, and nobody fires into it", function()
			local s = fight(4, {
				{ id = 3, side = 1, strength = 40, x = 40, z = 20, facing = 0, holdFire = false },
			})
			stepUntil(s, 200, function(st: any): boolean
				return Battle.regiment(st, 1).brawl ~= nil
			end)
			local id = Battle.regiment(s, 1).brawl
			Battle.order(s, 3, { kind = "Charge", targetId = 2 })
			local fired = 0
			local joined = stepUntil(s, 200, function(st: any): boolean
				for _, e in st.events do
					if e.kind == "Volley" and e.regimentId == 3 then
						fired += 1
					end
				end
				return Battle.regiment(st, 3).brawl == id
			end)
			t.expect(joined).toBe(true)
			t.expect(fired).toBe(0)
		end)

		t.it("gives a charger of Bayonet 5 the better of a Bayonet 1 line clearly", function()
			local wins = 0
			for seed = 1, 20 do
				local s = Battle.new({
					seed = seed,
					balance = B,
					statTiers = StatTiers,
					regiments = {
						{ id = 1, side = 1, strength = 40, x = 0, z = 0, facing = 0, holdFire = true, tier = 5 },
						{ id = 2, side = 2, strength = 40, x = 0, z = 50, facing = math.pi, holdFire = true, tier = 1 },
					},
				})
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				stepUntil(s, 1500, function(st: any): boolean
					return Battle.regiment(st, 1).strength == 0 or Battle.regiment(st, 2).strength == 0
				end)
				if Battle.regiment(s, 1).strength > Battle.regiment(s, 2).strength then
					wins += 1
				end
			end
			t.expect(wins).toBeGreaterThan(15)
		end)
	end)

	t.describe("BrawlClips", function()
		t.it(
			"a horseman raises his sabre near his man, hacks down on that man's side, and keeps to it riding past",
			function()
				local function rider(yaw: number, more: any?): any
					local f: any = { key = 1, target = 2, mounted = true, pos = { x = 0, z = 0, yaw = yaw } }
					for k, v in more or {} do
						f[k] = v
					end
					return f
				end
				local man: any = { key = 2, pos = { x = -3, z = 4, yaw = 0 } }
				-- Facing +Z his right hand is on the -X side; turned about it is the other way round.
				for _, case in { { 0, "right" }, { math.pi, "left" } } do
					local f = rider(case[1] :: number)
					BrawlClips.aim({ f, man })
					t.expect((BrawlClips.ride(f, {}, 10))).toBe("ride_raise")
					f.blowStart = 10
					local name, u = BrawlClips.ride(f, {}, 10.47)
					t.expect(name).toBe("ride_hack_" .. (case[2] :: string))
					t.expect(math.abs(u * BrawlClips.RIDE[name :: string] - 0.47) < 1e-6).toBe(true)
				end
				-- In passing the sabre is up already, and the side holds once the man is behind him.
				local f = rider(0, { through = { x = 0, z = 22 }, lastCut = 2, blowStart = 5 })
				BrawlClips.aim({ f, man })
				local name, u = BrawlClips.ride(f, {}, 5)
				t.expect(name).toBe("ride_hack_right")
				t.expect(u > 0.25).toBe(true)
				f.pos.x, f.pos.z = -8, 20
				BrawlClips.aim({ f, man })
				t.expect((BrawlClips.ride(f, {}, 5.3))).toBe("ride_hack_right")
				-- Level cuts at another horseman; nothing of his own with no man near.
				local other: any = { key = 2, mounted = true, target = 1, pos = { x = -5, z = 2, yaw = 0 } }
				local g = rider(0, { blowStart = 7 })
				BrawlClips.aim({ g, other })
				t.expect((BrawlClips.ride(g, {}, 7.1))).toBe("ride_cut_right")
				local far = rider(0)
				BrawlClips.aim({ far, { key = 2, pos = { x = 0, z = 60, yaw = 0 } } :: any })
				t.expect((BrawlClips.ride(far, {}, 3))).toBe(nil)
			end
		)

		t.it("plays a move while it's under way, a reaction as it lands, guard otherwise", function()
			local a = { key = 1001, target = 2001, blowStart = 10 }
			local d = { key = 2001, target = 1001 }
			local struck = BrawlClips.struck({ a, d } :: any)
			local name, u = BrawlClips.clip(a, struck, 10.5)
			t.expect(name == "thrust" or name == "butt").toBe(true)
			t.expect(u > 0 and u < 1).toBe(true)
			local before = BrawlClips.clip(d, struck, 10.05)
			t.expect(before).toBe("guard")
			local after = BrawlClips.clip(d, struck, 10 + BrawlClips.CONTACT + 0.05)
			t.expect(after == "parry" or after == "hit").toBe(true)
			t.expect((BrawlClips.clip(d, {}, 3))).toBe("guard")
		end)

		t.it("shares Brawl's moment of contact", function()
			t.expect(BrawlClips.CONTACT).toBe(Brawl.CONTACT)
		end)
	end)
end
