--!strict
-- Horses move as horses (Jeremy Dec 22, "dragging the horse lines"): arcs, no spinning, right spacing.
local Battle = require("../src/shared/Sim/Battle")
local Fixtures = require("./lib/Fixtures")
local Locomotion = require("../src/shared/Sim/Locomotion")
local Men = require("../src/shared/Sim/Men")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance
local DT = 0.1

local function wrap(a: number): number
	return math.atan2(math.sin(a), math.cos(a))
end

return function(t: TestKit.Kit)
	t.describe("Horses (Dec 22)", function()
		t.it("arrives at spots all round it, standing the ordered way, without circling them", function()
			for k = 0, 11 do
				for _, dist in { 6, 15, 40, 120 } do
					local a = k / 12 * 2 * math.pi
					local s = Locomotion.new(0, 0, 0, true)
					local tx, tz = math.sin(a) * dist, math.cos(a) * dist
					local seconds = 0
					while seconds < 60 do
						Locomotion.step(s, tx, tz, 1, DT, 28, 0)
						seconds += DT
						if (s.x - tx) ^ 2 + (s.z - tz) ^ 2 < 0.01 and math.abs(wrap(s.yaw - 1)) < 0.01 then
							break
						end
					end
					t.expect(seconds < dist / 28 + 8).toBe(true)
				end
			end
		end)

		t.it("wheels round in an arc: it never moves against the way it points, nor turns too fast", function()
			local s = Locomotion.new(0, 0, 0, true)
			local widest = 0
			for _ = 1, 100 do
				local x, z, yaw = s.x, s.z, s.yaw
				local v = Locomotion.step(s, 0, -60, math.pi, DT, 28, 0)
				widest = math.max(widest, math.abs(s.x))
				t.expect(math.abs(wrap(s.yaw - yaw)) <= Locomotion.HORSE_TURN * DT + 1e-6).toBe(true)
				if v > Locomotion.HORSE_SHUFFLE_SPEED + 1 then
					local dx, dz = s.x - x, s.z - z
					t.expect(dx * math.sin(s.yaw) + dz * math.cos(s.yaw) > 0).toBe(true)
				end
			end
			t.expect(widest > 2).toBe(true) -- a real arc to one side
		end)

		t.it("turns about where it stands: no horse rides through the other rank", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 900, facing = math.pi, holdFire = true },
				},
			})
			local r = Battle.regiment(s, 1) :: any
			for _ = 1, 20 do
				Battle.step(s)
			end
			-- The new front where the second full rank stands, facing back.
			Battle.order(s, 1, { kind = "Move", x = 0, z = -11, facing = math.pi, keepFacing = true })
			local before = {}
			Battle.step(s)
			for slot, m in r.men do
				before[slot] = { x = m.x, z = m.z }
			end
			local far = 0
			for _ = 1, 100 do
				Battle.step(s)
			end
			for slot, m in r.men do
				if RegimentSim.distance(m.x, m.z, before[slot].x, before[slot].z) > 6 then
					far += 1
				end
				t.expect(math.abs(wrap(m.yaw - math.pi)) < 0.05).toBe(true)
			end
			-- Only the two colours, the men they trade places with and the two left over behind change
			-- ranks; it was every horse in the regiment.
			t.expect(far).toBeLessThan(7)
		end)

		t.it("keeps its colours near the fight: they pull up, not ride on across the field", function()
			local s = Battle.new({
				seed = 3,
				balance = B,
				regiments = {
					{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 90, facing = math.pi, holdFire = true },
				},
			})
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			local r = Battle.regiment(s, 1) :: any
			local farthest = 0
			for _ = 1, 200 do
				Battle.step(s)
				if r.brawl then
					for _, slot in { 31, 32 } do
						local m = r.men[slot]
						if m then
							farthest = math.max(farthest, math.sqrt(m.x ^ 2 + (m.z - 90) ^ 2))
						end
					end
				end
			end
			t.expect(farthest > 0).toBe(true)
			t.expect(farthest).toBeLessThan(70)
		end)

		t.it("mobs the last few men: the fight ends soon after a side is down to three", function()
			local tails = {}
			for seed = 1, 12 do
				local s = Battle.new({
					seed = seed,
					balance = B,
					regiments = {
						{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 138, z = 92, facing = -math.pi / 2 },
						{ id = 2, side = 2, strength = 40, x = 0, z = 90, facing = math.pi, holdFire = true },
						{ id = 3, side = 1, strength = 40, x = 0, z = 0, facing = 0, holdFire = true },
					},
				})
				Battle.order(s, 1, { kind = "Charge", targetId = 2 })
				Battle.order(s, 3, { kind = "Charge", targetId = 2 })
				local low: number? = nil
				for _ = 1, 900 do
					Battle.step(s)
					local left = (Battle.regiment(s, 2) :: any).strength
					if left <= 3 then
						low = low or s.time
					end
					if left == 0 then
						break
					end
				end
				if low then
					table.insert(tails, s.time - low)
				end
			end
			table.sort(tails)
			t.expect(#tails > 8).toBe(true)
			t.expect(tails[math.floor(#tails * 0.9)]).toBeLessThan(10) -- was about 40 s
		end)

		t.it("thrown back by a square, rides clear of its muskets before it re-forms", function()
			local s = Battle.new({
				seed = 2,
				balance = B,
				regiments = {
					{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 90, facing = math.pi, formation = "Square" },
				},
			})
			Battle.order(s, 1, { kind = "Charge", targetId = 2 })
			for _ = 1, 400 do
				Battle.step(s)
			end
			local r, q = Battle.regiment(s, 1) :: any, Battle.regiment(s, 2) :: any
			t.expect(RegimentSim.distance(r.x, r.z, q.x, q.z) > B.weapons.musket.effectiveRange).toBe(true)
		end)

		t.it("marches, wheels about and lines up again, no horse inside another", function()
			local s = Battle.new({
				seed = 1,
				balance = B,
				regiments = {
					{ id = 1, side = 1, role = "Cavalry", strength = 30, x = 0, z = 0, facing = 0 },
					{ id = 2, side = 2, strength = 40, x = 0, z = 900, facing = math.pi, holdFire = true },
				},
			})
			local r = Battle.regiment(s, 1) :: any
			for _, o in { { 60, 120, 0.6 }, { -40, -40, math.pi } } do
				Battle.order(s, 1, { kind = "Move", x = o[1], z = o[2], facing = o[3], keepFacing = true, files = 10 })
				for _ = 1, 350 do
					Battle.step(s)
				end
				local _, most = Men.drift(r)
				t.expect(most < 0.5).toBe(true)
				local ps = {}
				for _, p in Men.positions(r) do
					table.insert(ps, p)
				end
				local least = math.huge
				for i = 1, #ps do
					for j = i + 1, #ps do
						least = math.min(least, RegimentSim.distance(ps[i].x, ps[i].z, ps[j].x, ps[j].z))
					end
				end
				t.expect(least > 3).toBe(true)
			end
		end)
	end)
end
