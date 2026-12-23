--!strict
local Formations = require("../src/shared/Sim/Formations")
local Rng = require("../src/shared/Sim/Rng")
local TestKit = require("./lib/TestKit")

-- R7 (stage 2 item 8): the real spacing; every distance below is in these.
local F, R = Formations.FILE_SPACING, Formations.RANK_SPACING

type Vec2 = Formations.Vec2

local function count(positions: { [number]: Vec2 }, slots: number): number
	local n = 0
	for i = 1, slots do
		if positions[i] then
			n += 1
		end
	end
	return n
end

local function soldierDepth(positions: { [number]: Vec2 }, strength: number): number
	local maxZ = 0
	for i = 1, strength do
		local p = positions[i]
		if p then
			maxZ = math.max(maxZ, p.z)
		end
	end
	return maxZ
end

-- No two living men on the same spot.
local function noOverlap(positions: { [number]: Vec2 }, slots: number): boolean
	local seen: { [string]: boolean } = {}
	for i = 1, slots do
		local p = positions[i]
		if p then
			local key = string.format("%.3f,%.3f", p.x, p.z)
			if seen[key] then
				return false
			end
			seen[key] = true
		end
	end
	return true
end

return function(t: TestKit.Kit)
	t.describe("Formations", function()
		t.describe("slot counts", function()
			t.it("adds two bearers to every role", function()
				t.expect(Formations.slotCount(80)).toBe(82)
				t.expect(Formations.slotCount(40)).toBe(42)
				t.expect(Formations.slotCount(30)).toBe(32)
				t.expect(Formations.slotCount(20)).toBe(22)
			end)

			t.it("lays out every slot of a full regiment", function()
				for _, strength in { 80, 40, 30, 20 } do
					for _, formation: Formations.FormationName in { "Line", "Column" } do
						local mask = Formations.fullMask(strength)
						local files = Formations.defaultFiles(formation, strength)
						local positions = Formations.layout(formation, files, mask)
						t.expect(count(positions, #mask)).toBe(strength + 2)
						t.expect(noOverlap(positions, #mask)).toBe(true)
					end
				end
			end)

			t.it("uses the bible's default files", function()
				t.expect(Formations.defaultFiles("Line", 80)).toBe(40)
				t.expect(Formations.defaultFiles("Line", 40)).toBe(20)
				t.expect(Formations.defaultFiles("Column", 80)).toBe(8)
				t.expect(Formations.defaultFiles("Column", 40)).toBe(4)
				t.expect(Formations.defaultFiles("Column", 30)).toBe(3)
			end)
		end)

		t.describe("Line", function()
			local mask = Formations.fullMask(80)
			local positions = Formations.layout("Line", 40, mask)

			t.it("is 40 files of 2 ranks, files 5 and ranks 4 studs apart (about 200 studs wide, R7)", function()
				-- Item 22: the ranks stand half a file apart sideways, so the block is half a file wider.
				t.expect(Formations.width(positions, 82)).toBeNear(39.5 * F)
				-- 2 ranks, plus the two men of the colour files standing behind the bearers (Dec 21).
				t.expect(soldierDepth(positions, 80)).toBeNear(2 * R)
				t.expect(positions[2].x - positions[1].x).toBeNear(F)
				t.expect(positions[41].z - positions[1].z).toBeNear(R)
			end)

			t.it("fills the front rank first, left to right, around the colours (Dec 21)", function()
				-- Front rank a quarter file left, second rank a quarter file right (item 22).
				t.expect(positions[1].x).toBeNear(-19.75 * F)
				t.expect(positions[1].z).toBeNear(0)
				t.expect(positions[38].x).toBeNear(19.25 * F) -- the 38th soldier ends the front rank
				t.expect(positions[38].z).toBeNear(0)
				t.expect(positions[39].x).toBeNear(-19.25 * F) -- the second rank starts on the left
				t.expect(positions[39].z).toBeNear(R)
				t.expect(positions[80].z).toBeNear(2 * R) -- two men in a short third rank, centred
				t.expect(positions[79].x + positions[80].x).toBeNear(-F / 2, 1e-6) -- third rank like the front
			end)

			t.it("is centered on x = 0", function()
				local sum = 0
				for i = 1, 80 do
					sum += positions[i].x
				end
				t.expect(sum).toBeNear(0, 1e-6)
			end)

			t.it("puts the bearers in the middle of the front rank (Jeremy Dec 21)", function()
				t.expect(positions[81].z).toBeNear(0)
				t.expect(positions[82].z).toBeNear(0)
				t.expect(positions[81].x + positions[82].x).toBeNear(-F / 2) -- the front rank's quarter file
				t.expect(positions[82].x - positions[81].x).toBeNear(F)
			end)
		end)

		t.describe("Column", function()
			local mask = Formations.fullMask(80)
			local positions = Formations.layout("Column", 8, mask)

			t.it("is 8 files, 10 ranks deep", function()
				t.expect(Formations.width(positions, 82)).toBeNear(7 * F)
				t.expect(soldierDepth(positions, 80)).toBeNear(10 * R) -- colour files one rank deeper
				t.expect(positions[81].z).toBeNear(0) -- the colours lead the column
			end)
		end)

		t.describe("closing ranks", function()
			-- Closing gaps (Jeremy Dec 21): the block keeps its ordered depth and loses width.
			t.it("keeps the ordered depth and shrinks the width as men fall", function()
				local mask = Formations.fullMask(80)
				local full = Formations.layout("Line", 40, mask, 2)
				t.expect(Formations.width(full, 82)).toBeNear(39.5 * F) -- staggered ranks (item 22)
				for i = 1, 20 do
					mask[i * 3] = false -- 20 dead, anywhere in the block
				end
				local after = Formations.layout("Line", 40, mask, 2)
				t.expect(Formations.width(after, 82)).toBeNear(29.5 * F) -- 60 men two deep: 30 files
				t.expect(soldierDepth(after, 80)).toBeNear(2 * R) -- still two ranks (and the colours' two)
				t.expect(noOverlap(after, 82)).toBe(true)
				t.expect(Formations.liveFiles(40, 2, 60)).toBe(30)
			end)

			t.it("fills the front rank before the rear when a man falls", function()
				local mask = Formations.fullMask(80)
				mask[1] = false
				local after = Formations.layout("Line", 40, mask, 2)
				local front = 0
				for i = 1, 82 do
					local p = after[i]
					if p and p.z < 0.01 then
						front += 1
					end
				end
				t.expect(front).toBe(40) -- the front rank stays full (79 men two deep is 40 files)
			end)

			t.it("keeps an ordered column's depth: 10 deep at any strength", function()
				local mask = Formations.fullMask(80)
				for i = 1, 40 do
					mask[i] = false
				end
				local after = Formations.layout("Column", 8, mask, 10)
				t.expect(Formations.width(after, 82)).toBeNear(3 * F) -- 40 men 10 deep: 4 files
			end)

			t.it("keeps the line gap-free and centered as men fall at random", function()
				local rng = Rng.new(31)
				local mask = Formations.fullMask(80)
				for _ = 1, 60 do
					local victim
					repeat
						victim = rng:int(1, 80)
					until mask[victim]
					mask[victim] = false
					local positions = Formations.layout("Line", 40, mask)
					-- Front x positions form an unbroken row, one file spacing apart, centered on 0.
					local xs: { number } = {} -- the front rank, colours included
					for i = 1, 82 do
						local p = positions[i]
						if p and p.z == 0 then
							table.insert(xs, p.x)
						end
					end
					table.sort(xs)
					for k = 2, #xs do
						t.expect(xs[k] - xs[k - 1]).toBeNear(F, 1e-6)
					end
					t.expect(xs[1] + xs[#xs]).toBeNear(-F / 2, 1e-6) -- the front rank sits a quarter file left
					t.expect(noOverlap(positions, 82)).toBe(true)
					t.expect(positions[81]).toBeTruthy()
				end
			end)

			t.it("a man falling moves the others a few files at most: nobody crosses the line (Dec 23)", function()
				-- Before, the cells were dealt out in slot order: one death moved every man after him
				-- a cell on, and the last man of each rank across the whole line to the next rank.
				local rng = Rng.new(7)
				local mask = Formations.fullMask(60)
				local before = Formations.layout("Line", 30, mask)
				for _ = 1, 20 do
					local victim
					repeat
						victim = rng:int(1, 60)
					until mask[victim]
					mask[victim] = false
					local after = Formations.layout("Line", 30, mask)
					local most = 0
					for i = 1, 62 do
						if before[i] and after[i] then
							most = math.max(most, math.abs(after[i].x - before[i].x))
						end
					end
					t.expect(most <= 5 * F + 1e-6).toBe(true) -- a few files at most (the line is 30 wide)
					t.expect(noOverlap(after, 62)).toBe(true)
					before = after
				end
			end)

			t.it("leaves only the bearers when every soldier is dead", function()
				local mask = Formations.fullMask(80)
				for i = 1, 80 do
					mask[i] = false
				end
				local positions = Formations.layout("Line", 40, mask)
				t.expect(count(positions, 82)).toBe(2)
				t.expect(Formations.width(positions, 82)).toBe(0)
			end)

			t.it("gives the same layout for the same mask (deterministic)", function()
				local rng = Rng.new(8)
				local mask = Formations.fullMask(80)
				for _ = 1, 25 do
					mask[rng:int(1, 80)] = false
				end
				local a = Formations.layout("Column", 8, mask)
				local b = Formations.layout("Column", 8, table.clone(mask))
				t.expect(a).toEqual(b)
			end)
		end)

		t.describe("regiment sizes (Jeremy Dec 21: 25, 40, 60, 80)", function()
			for _, size in { 25, 40, 60, 80 } do
				t.it(`{size} men: every formation places everyone, nobody on the same spot`, function()
					local mask = Formations.fullMask(size)
					for _, formation: Formations.FormationName in { "Line", "Column", "Square" } do
						local files = Formations.defaultFiles(formation, size)
						local positions = Formations.layout(formation, files, mask)
						t.expect(count(positions, #mask)).toBe(size + 2)
						t.expect(noOverlap(positions, #mask)).toBe(true)
					end
				end)
			end

			t.it("25 men two deep: 13 files, a front of 13 (with the colours) and a second rank of 12", function()
				local mask = Formations.fullMask(25)
				local files = Formations.defaultFiles("Line", 25)
				t.expect(files).toBe(13)
				local positions = Formations.layout("Line", files, mask, 2)
				local ranks: { [number]: number } = {}
				for i = 1, 27 do
					local p = positions[i]
					if p then
						local r = math.floor(p.z / Formations.RANK_SPACING + 0.5)
						ranks[r] = (ranks[r] or 0) + 1
					end
				end
				t.expect(ranks[0]).toBe(13)
				t.expect(ranks[1]).toBe(13)
				t.expect(ranks[2]).toBe(1) -- 25 soldiers + 2 colours = 27 = 13 + 13 + 1, centred
			end)
		end)

		t.describe("Wedge (Jeremy Dec 22)", function()
			t.it("is a point: 1, 3, 5, 7, 9 and the rest, everyone placed, nobody on the same spot", function()
				local positions = Formations.layout("Wedge", 1, Formations.fullMask(30), nil, nil, 2.75)
				t.expect(count(positions, 32)).toBe(32)
				t.expect(noOverlap(positions, 32)).toBe(true)
				local ranks: { [number]: number } = {}
				for i = 1, 32 do
					local rank = math.floor(positions[i].z / (R * 2.75) + 0.5)
					ranks[rank] = (ranks[rank] or 0) + 1
				end
				t.expect(table.concat({ ranks[0], ranks[1], ranks[2], ranks[3], ranks[4], ranks[5] }, " "))
					.toBe("1 3 5 7 9 7")
				t.expect(positions[31].z).toBe(2 * R * 2.75)
			end)

			t.it("stays a point as men fall", function()
				local mask = Formations.fullMask(30)
				for i = 1, 23 do
					mask[i] = false
				end
				local positions = Formations.layout("Wedge", 1, mask)
				t.expect(count(positions, 32)).toBe(9)
				t.expect(positions[24].x).toBe(0)
				t.expect(positions[24].z).toBe(0)
				t.expect(soldierDepth(positions, 30)).toBe(2 * R)
			end)
		end)

		t.it("rejects unsupported formations and bad files", function()
			t.expect(function()
				Formations.layout("Bogus" :: any, 4, Formations.fullMask(80))
			end).toThrow()
			t.expect(function()
				Formations.layout("Line", 0, Formations.fullMask(80))
			end).toThrow()
		end)
	end)
end
