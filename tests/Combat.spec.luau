--!strict
local Combat = require("../src/shared/Sim/Combat")
local Fixtures = require("./lib/Fixtures")
local Formations = require("../src/shared/Sim/Formations")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

local B = Fixtures.balance

-- Mean kills per ball over n balls from (gx, gz) into a fresh full line at the origin facing +z.
local function ballStats(gx: number, gz: number, n: number, errorDeg: number?): (number, number, number)
	local rng = Rng.new(77)
	local target = Fixtures.regiment(2, 2, 0, 0, 0)
	local total, most, rakingCount = 0, 0, 0
	for _ = 1, n do
		local shot = Combat.roundShot(gx, gz, target, rng, B, errorDeg)
		assert(shot, "out of range")
		total += #shot.victims
		most = math.max(most, #shot.victims)
		if shot.raking then
			rakingCount += 1
		end
	end
	return total / n, most, rakingCount / n
end

return function(t: TestKit.Kit)
	t.describe("Combat", function()
		t.describe("volley", function()
			t.it("base hit falls from 0.13 at 25 studs to 0.04 at max range (0.091 at 100)", function()
				t.expect(Combat.baseHit(10, 200, B)).toBeNear(0.13)
				t.expect(Combat.baseHit(100, 200, B)).toBeNear(0.13 - 0.09 * 75 / 175)
				t.expect(Combat.baseHit(200, 200, B)).toBeNear(0.04)
				t.expect(Combat.baseHit(201, 200, B)).toBe(0)
			end)

			-- Item 7: a ball per shooter. The strike chance was calibrated so two 80-man lines at 80
			-- studs lose men at the old rate (tools/firetest); 100 studs is about 13 a volley (balls
			-- can carry on through a man since the flank-fire change). Since men aim at the target's
			-- centre (Dec 24) about 12.7; 15% of the locks misfire since Dec 25, so about 10.8.
			t.it("78 men at 100 studs average about 10.8 hits over 2,000 seeded volleys", function()
				local rng = Rng.new(2026)
				local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
				local target = Fixtures.regiment(2, 2, 0, 98.75, math.pi)
				local total, shooters = 0, 0
				for _ = 1, 2000 do
					local r = Combat.volley(shooter, target, rng, B)
					total += r.hits
					shooters = r.shooters + r.misfires
				end
				t.expect(shooters).toBe(78) -- two men stand behind the colours in a third rank (Dec 21)
				t.expect(total / 2000).toBeNear(10.8, 0.5)
			end)

			t.it("caps hits at the target's strength and never hits bearers while soldiers live", function()
				local rng = Rng.new(5)
				local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
				local target = Fixtures.regiment(2, 2, 0, 20, math.pi, { strength = 6 })
				-- Every ball that passes a man strikes him.
				local sure = table.clone(B.volley) :: any
				sure.ball = table.clone(B.volley.ball)
				sure.ball.errorDeg, sure.ball.strike, sure.ball.strikeMax = 2, 1000, 1
				local hi = Fixtures.balanceWith({ volley = sure })
				local r = Combat.volley(shooter, target, rng, hi)
				t.expect(r.hits).toBe(6)
				for _, slot in r.victims do
					t.expect(RegimentSim.isBearer(target, slot)).toBe(false)
				end
			end)

			t.it("Jeremy's rule: bunched-up men lose more than men in open order to the same fire", function()
				local function mean(spacing: number): number
					local rng = Rng.new(77)
					local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
					local target = Fixtures.regiment(2, 2, 0, 80, math.pi)
					target.spacing = spacing
					local total = 0
					for _ = 1, 1000 do
						total += Combat.volley(shooter, target, rng, B).hits
					end
					return total / 1000
				end
				local packed, open, wide = mean(1), mean((1 + Formations.MAX_SPACING) / 2), mean(Formations.MAX_SPACING)
				-- (Only a little since Dec 24: MAX_SPACING.)
				t.expect(packed).toBeGreaterThan(open)
				t.expect(open).toBeGreaterThan(wide)
			end)

			t.it("a deep column loses more to the same fire than a line (balls fly on through the ranks)", function()
				local rng = Rng.new(8)
				local shooter = Fixtures.regiment(1, 1, 0, 0, 0)
				local lineT = Fixtures.regiment(2, 2, 0, 80, math.pi)
				local column = Fixtures.regiment(3, 2, 0, 80, math.pi, { formation = "Column" })
				local a, b = 0, 0
				for _ = 1, 1000 do
					a += Combat.volley(shooter, lineT, rng, B).hits
					b += Combat.volley(shooter, column, rng, B).hits
				end
				-- Fewer of the shooter's files bear on a narrow column, but each ball finds more men.
				local lineShooters = Combat.volley(shooter, lineT, rng, B).shooters
				local columnShooters = Combat.volley(shooter, column, rng, B).shooters
				t.expect(b / columnShooters).toBeGreaterThan(a / lineShooters)
			end)

			t.it("keeps the best and worst stacked cases inside the clamps", function()
				-- Best: aim, enfilade and every bonus stacked, into a Column at point blank.
				t.expect(Combat.hitChance(0.13, 1.5 * 1.5 * 1.3, 1.2, B)).toBe(0.30)
				t.expect(math.min(1.5 * 1.5 * 1.3, B.clamps.offenseMax)).toBe(2.0)
				-- Worst: Shaken, at max range, into Loose order behind a wall in smoke.
				t.expect(Combat.hitChance(0.025, 0.8, 0.5 * 0.5 * 0.5, B)).toBe(0.01)
				-- Defense never drops below ×0.30 before the final clamp.
				t.expect(Combat.hitChance(0.13, 1, 0.1, B)).toBeNear(0.13 * 0.30)
			end)

			-- Item 7: no flat ×1.5 any more; from the flank each ball runs down the length of the
			-- line, so it finds a man more often than a ball fired at its face.
			t.it("hits harder from the flank by itself: balls rake down the line", function()
				local rng = Rng.new(9)
				local target = Fixtures.regiment(2, 2, 0, 0, 0)
				-- Shooters 140 studs from the target's centre: one off its right flank, one in front
				-- (inside the 150-stud effective range of each man: range by man, Dec 22).
				local flank = Fixtures.regiment(1, 1, 140, -2, -math.pi / 2)
				local front = Fixtures.regiment(3, 1, 0, 140, math.pi)
				local fh, fs, sh, ss = 0, 0, 0, 0
				local band, bandS
				for _ = 1, 500 do
					local f = Combat.volley(flank, target, rng, B)
					local s = Combat.volley(front, target, rng, B)
					fh += f.hits
					fs += f.shooters
					sh += s.hits
					ss += s.shooters
					band, bandS = f.band, s.band
				end
				t.expect(band).toBe("Flank")
				t.expect(bandS).toBe("Front")
				-- About ×1.1 at 150 studs (it was a flat ×1.5): an 8° error takes most balls out of a
				-- 2-rank line before they pass many men.
				t.expect((fh / fs) / (sh / ss)).toBeGreaterThan(1.05)
			end)
		end)

		-- R7: ranks are 4 studs apart (they were 2.5), so a ball "on the line" between the two ranks
		-- runs at z = -2 (was -1.25).
		t.describe("round shot", function()
			local frontal, frontalMax = ballStats(0, 300, 10000)
			local raking, rakingMax, rakingShare = ballStats(300, -2, 10000, 0)
			print(
				string.format("        frontal %.2f kills/ball, raking %.2f (x%.2f)", frontal, raking, raking / frontal)
			)

			t.it("kills about 1 to 2 with a frontal ball into a 2-rank line", function()
				t.expect(frontal).toBeGreaterThan(0.8)
				t.expect(frontal).toBeLessThan(2.2)
			end)

			t.it("kills ×2.5 to ×4 a frontal ball when raking along the ranks (a ball on the line)", function()
				local ratio = raking / frontal
				t.expect(ratio >= 2.5 and ratio <= 4).toBe(true)
				t.expect(rakingShare).toBe(1)
			end)

			-- D17, Jeremy's call: keep the ±3° aim error, so raking pays mostly up close.
			t.it(
				"raking with the real aim error pays up close (×2.5 to ×4 at 60 studs, still ×1.5+ at 100)",
				function()
					local close = ballStats(60, -2, 10000)
					local mid = ballStats(100, -2, 10000)
					local front60 = ballStats(0, 58, 10000)
					t.expect(close / front60 >= 2.5 and close / front60 <= 4).toBe(true)
					t.expect(mid / front60).toBeGreaterThan(1.5)
				end
			)

			t.it("raking at long range mostly misses (a 2-rank line is a thin target from the flank)", function()
				local rng = Rng.new(21)
				local target = Fixtures.regiment(2, 2, 0, 0, 0)
				local misses = 0
				for _ = 1, 5000 do
					local shot = Combat.roundShot(300, -2, target, rng, B) :: any
					if #shot.victims == 0 then
						misses += 1
					end
				end
				-- R7 retune: the kill radius is 2.2 (was 1.5) to keep kills per minute at today's on the
				-- wider-spaced men, so a slightly smaller share misses: about 59%.
				t.expect(misses / 5000).toBeGreaterThan(0.55)
			end)

			t.it("never kills more than 4 with one ball", function()
				t.expect(frontalMax <= 4).toBe(true)
				t.expect(rakingMax).toBe(4)
			end)

			t.it("never kills more than 25% of a full regiment with a 5-gun salvo", function()
				local rng = Rng.new(3)
				for _ = 1, 2000 do
					local target = Fixtures.regiment(2, 2, 0, 0, 0)
					local killed = 0
					for _ = 1, 5 do
						local shot = Combat.roundShot(300, -2, target, rng, B, 0) :: any
						for _, slot in shot.victims do
							if RegimentSim.kill(target, slot) then
								killed += 1
							end
						end
					end
					assert(killed <= 20, `salvo killed {killed}`)
				end
			end)

			t.it("kills 0 bearers in 10,000 raking and frontal balls while strength is above 0", function()
				local rng = Rng.new(11)
				local target = Fixtures.regiment(2, 2, 0, 0, 0)
				local bearerDeaths = 0
				for i = 1, 10000 do
					local gx, gz = if i % 2 == 0 then 300 else 0, if i % 2 == 0 then -2 else 300
					local shot = Combat.roundShot(gx, gz, target, rng, B) :: any
					for _, slot in shot.victims do
						local hadSoldiers = target.strength > 0
						RegimentSim.kill(target, slot)
						if RegimentSim.isBearer(target, slot) and hadSoldiers then
							bearerDeaths += 1
						end
					end
					if not RegimentSim.isAlive(target) or target.strength == 0 then
						target = Fixtures.regiment(2, 2, 0, 0, 0)
					end
				end
				t.expect(bearerDeaths).toBe(0)
			end)

			t.it("returns nil beyond 400 studs", function()
				t.expect(Combat.roundShot(0, 420, Fixtures.regiment(2, 2, 0, 0, 0), Rng.new(1), B)).toBe(nil)
			end)
		end)
	end)
end
