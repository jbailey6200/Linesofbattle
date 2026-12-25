--!strict
--[[
	Formations
	Slot positions per formation and strength (bible 7.2). Pure Luau, no Roblox APIs: the server uses it
	for arcs, cover and round-shot paths, the client for drawing, so both agree on where every man stands.

	Local regiment space, in studs:
	  x  along the front, negative = left, the line is centered on x = 0
	  z  depth, 0 = the front rank, positive = toward the rear

	Slots: 1..strength are soldiers, the last two (strength + 1, strength + 2) are the flag bearers.
	Soldier slot i starts at file (i - 1) % files, rank floor((i - 1) / files).

	Closing ranks: inside each file the living men step forward to fill the front ranks, keeping their
	order. A file with nobody alive is dropped and the remaining files close toward the center, so a
	shrinking line gets narrower, not gappy. The client eases men to the new layout over 1.5 s; the
	server uses it at once.

	Wedge (horse, Jeremy Dec 22) is a point one man wide, two more in each rank behind it.

	Loose (light infantry, Jeremy Dec 23: "light infantry ... have a further range and spread out"):
	two staggered ranks like a line but LOOSE_FILE studs between files and LOOSE_RANK between ranks,
	each man a small fixed offset off his spot (from his slot number, so every run, the server and
	every client agree) so the screen reads scattered. It closes ranks like a line.
]]

-- Sim modules require siblings by relative string path; this works the same in Lune and Roblox
-- (docs/decisions.md D7).
local Battery = require("./Battery")
local Vec2 = require("./Vec2")

local Formations = {}

export type Vec2 = Vec2.Vec2
export type FormationName = "Line" | "Column" | "Square" | "Wedge" | "Loose" | "Limbered" | "Unlimbered"

--[[
	Real spacing (stage 2 item 8, R7): the Sim's men stand where they are seen. Files 5 studs apart
	(a full-size soldier is about 4 across the arms), ranks 4 apart. Before, the Sim kept 2.5 x 2.5
	and clients drew the men 2x wider and 1.6x deeper (DRAW_SPREAD, DRAW_DEPTH); now both are 1, so
	balls, flanks, cover and cannon fire meet the men where the player sees them.
]]
Formations.FILE_SPACING = 5
Formations.RANK_SPACING = 4
Formations.CAVALRY_RANKS = 2.75 -- horse: ranks this many times further apart (a horse's length, 11 studs)
-- Open order (item 10): the drag's wheel spreads files and ranks alike, from 1 (normal) to this.
-- (2.5 until Dec 24: volleys simply missed an open line, which won every fire fight against a closed one
-- at no cost, 60 of 60. At 1.05 it wins about 60 of 100; tools/spacingtest.)
Formations.MAX_SPACING = 1.05
Formations.BEARERS = 2
-- Kept for the drawing code: the drawn spot is the Sim's spot.
Formations.DRAW_SPREAD = 1
Formations.DRAW_DEPTH = 1

-- A slot's local position as drawn (x along the front, z toward the rear).
function Formations.drawn(x: number, z: number): (number, number)
	return x * Formations.DRAW_SPREAD, z * Formations.DRAW_DEPTH
end
-- Bearers stand this far either side of the center line.
Formations.BEARER_HALF_GAP = 2.5
-- Loose order: studs between files and between the two ranks, and the most a man stands off his spot.
Formations.LOOSE_FILE = 10
Formations.LOOSE_RANK = 10
Formations.LOOSE_JITTER = 2

-- Studs between files in a formation (open order not counted).
function Formations.fileSpacing(formation: string): number
	return if formation == "Loose" then Formations.LOOSE_FILE else Formations.FILE_SPACING
end

-- Studs between ranks (open order counted; Loose has its own and ignores it).
function Formations.rankStep(formation: string, spacing: number?): number
	return if formation == "Loose" then Formations.LOOSE_RANK else Formations.RANK_SPACING * (spacing or 1)
end

-- The formation a role opens into: light infantry skirmishes in Loose, guns unlimber, the rest forms Line.
function Formations.openFor(role: string?): FormationName
	if role == "Artillery" then
		return "Unlimbered"
	end
	return if role == "Light" then "Loose" else "Line"
end

-- A slot's fixed offset in Loose order, (dx, dz) within ±LOOSE_JITTER: the same for every run.
function Formations.looseJitter(slot: number): (number, number)
	local a = (slot * 7919 + 13) % 97 / 96 -- two cheap, well spread hashes in 0..1
	local b = (slot * 104729 + 71) % 89 / 88
	return (a * 2 - 1) * Formations.LOOSE_JITTER, (b * 2 - 1) * Formations.LOOSE_JITTER
end

local SUPPORTED: { [string]: boolean } = {
	Line = true,
	Column = true,
	Square = true,
	Wedge = true,
	Loose = true,
	Limbered = true,
	Unlimbered = true,
}

--[[
	Files a formation starts with for a given strength (bible 7.2):
	  Line: strength / 2 (two ranks: 40 files for 80 men, 20 for 40)
	  Column: 10 ranks deep (8 files for 80 men, 4 for 40, 3 for 30)
]]
function Formations.defaultFiles(formation: FormationName, strength: number): number
	assert(SUPPORTED[formation], `Formations: unsupported formation {formation}`)
	assert(strength >= 1, "Formations: strength must be at least 1")
	if formation == "Square" then
		return math.max(1, (strength - 4) // 4) -- men per face
	end
	if formation == "Wedge" then
		return 2 * math.ceil(math.sqrt(strength + Formations.BEARERS)) - 1 -- the widest rank
	end
	if Battery.is(formation) then
		return Battery.guns(strength) -- a battery's "files" are its guns
	end
	if formation == "Line" or formation == "Loose" then
		return math.ceil(strength / 2)
	end
	return math.ceil(strength / 10)
end

-- Total slots for a strength, bearers included.
function Formations.slotCount(strength: number): number
	return strength + Formations.BEARERS
end

-- A full alive mask (every slot alive) for a strength.
function Formations.fullMask(strength: number): { boolean }
	local mask = table.create(strength + Formations.BEARERS, true)
	return mask
end

--[[
	layout(formation, files, aliveMask) -> positions
	aliveMask has one entry per slot (soldiers then the two bearers). positions[i] is slot i's
	position, or nil when slot i is dead. Iterate it with a numeric for over 1..#aliveMask.
]]
--[[
	Each soldier's home in the full-strength block: its rank and file (0-based), as the cells are
	dealt out with everyone alive (the colours in the middle of the front rank). Cached by shape.
]]
type Homes = { list: { { rank: number, file: number } }, colourFile: number, byRank: { [number]: { number } } }
local homeCache: { [number]: Homes } = {}
function Formations.homes(_formation: string, files: number, strength: number, ranks: number?): Homes
	-- (formation doesn't change the homes: Line and Column deal the cells out alike)
	local key = (files * 4096 + strength) * 256 + (ranks or 0)
	local cached = homeCache[key]
	if cached then
		return cached
	end
	local cells = strength + Formations.BEARERS
	local width = if ranks
		then math.clamp(math.ceil(math.max(strength, 1) / math.max(ranks, 1)), 1, files)
		else math.clamp(cells, 1, files)
	width = math.min(math.max(width, Formations.BEARERS), cells)
	local first = (width - Formations.BEARERS) // 2
	local out: { { rank: number, file: number } } = {}
	local totalRanks = math.ceil(cells / width)
	local lastShift = (width - (cells - (totalRanks - 1) * width)) / 2 -- a short last rank is centred
	local k, rank, col = 0, 0, 0
	while k < strength do
		local colour = rank == 0 and col >= first and col < first + Formations.BEARERS
		if not colour then
			k += 1
			out[k] = { rank = rank, file = col + (if rank == totalRanks - 1 then lastShift else 0) }
		end
		col += 1
		if col >= width then
			col, rank = 0, rank + 1
		end
	end
	local byRank: { [number]: { number } } = {}
	for _, h in out do
		local list = byRank[h.rank]
		if list == nil then
			list = {}
			byRank[h.rank] = list
		end
		table.insert(list, h.file)
	end
	local homes = { list = out, colourFile = first, byRank = byRank }
	homeCache[key] = homes
	return homes
end

function Formations.layout(
	formation: FormationName,
	files: number,
	aliveMask: { boolean },
	ranks: number?,
	spacing: number?,
	rankScale: number?, -- horse: Formations.CAVALRY_RANKS
	gun: string? -- a battery's (Config/GunNames)
): { [number]: Vec2 }
	assert(SUPPORTED[formation], `Formations: unsupported formation {formation}`)
	local slots = #aliveMask
	local strength = slots - Formations.BEARERS
	assert(strength >= 1, "Formations: aliveMask needs at least one soldier and two bearers")
	if formation == "Square" then
		return Formations.squareLayout(aliveMask)
	end
	if formation == "Wedge" then
		return Formations.wedgeLayout(aliveMask, rankScale)
	end
	if Battery.is(formation) then
		return Battery.layout(formation, aliveMask, Formations.BEARERS, files, gun) :: any
	end
	assert(files >= 1 and math.floor(files) == files, "Formations: files must be a whole number >= 1")

	local loose = formation == "Loose"
	-- (Loose is open order already: the drag's wheel doesn't spread it further.)
	local open = if loose then 1 else math.clamp(spacing or 1, 1, Formations.MAX_SPACING)
	local fileSpacing = (if loose then Formations.LOOSE_FILE else Formations.FILE_SPACING) * open
	local rankSpacing = if loose then Formations.LOOSE_RANK else Formations.RANK_SPACING * open * (rankScale or 1)

	-- The living, in slot order (arrays only, for determinism).
	local living: { number } = {}
	for i = 1, strength do
		if aliveMask[i] then
			table.insert(living, i)
		end
	end
	local bearers: { number } = {}
	for b = strength + 1, strength + Formations.BEARERS do
		if aliveMask[b] then
			table.insert(bearers, b)
		end
	end
	local positions: { [number]: Vec2 } = {}
	local n, colours = #living, #bearers
	local cells = n + colours
	if cells == 0 then
		return positions
	end
	--[[
		Closing gaps (Jeremy Dec 21): the block keeps its ordered depth and loses width. `ranks` is the
		depth it was ordered at (nil: as deep as `files` makes it, which is how clients draw the width
		the server sends); the width is as many files as that depth needs, never more than ordered.
		Cells fill rank by rank, left to right, the front rank first; the colours hold the centre of
		the front rank (Jeremy Dec 21); a short last rank is centred.
	]]
	local width = if ranks
		then math.clamp(math.ceil(math.max(n, 1) / math.max(ranks, 1)), 1, files)
		else math.clamp(cells, 1, files)
	width = math.min(math.max(width, colours), cells) -- room for both colours in the front rank
	local totalRanks = math.ceil(cells / width)
	local lastCount = cells - (totalRanks - 1) * width
	-- The cells, rank by rank, left to right (colour cells kept apart).
	local rankCells: { { number } } = {}
	for rank = 0, totalRanks - 1 do
		local inRank = if rank == totalRanks - 1 then lastCount else width
		local shift = (width - inRank) / 2 -- centre a short last rank
		local xs: { number } = {}
		for col = 0, inRank - 1 do
			-- Item 22: in a line, every second rank stands half a file over, so each rear man fires
			-- through the gap between two front men (ranks alternate a quarter file each way, so
			-- the block stays centred). Columns keep their files straight.
			local stagger = if formation == "Line" or loose then (if rank % 2 == 0 then -0.25 else 0.25) else 0
			table.insert(xs, (col + shift + stagger - (width - 1) / 2) * fileSpacing)
		end
		rankCells[rank + 1] = xs
	end
	--[[
		Who takes which cell (Dec 23, "Idk why our battles are so messy"): every man keeps his place
		in the full-strength block (his home rank and file) and the rank and file order among the
		living. A gap in a rank is filled by the man behind it nearest to it, and the rest of that rank
		only edges along. Before, cells were dealt out in slot order, so every death moved each man
		after it one cell on and the man at the end of each rank across the whole line to the next.
	]]
	local homes = Formations.homes(formation, files, strength, ranks)
	local home = homes.list
	local pool: { number } = living -- in slot order = home rank, then file (not used after this)
	for rank = 1, totalRanks do
		local need = #rankCells[rank] - (if rank == 1 then colours else 0)
		if need <= 0 and rank > 1 then
			continue
		end
		-- The living from the frontmost home rank left, then as many from behind as it takes, each
		-- the nearest to a gap (by home file).
		local taken: { number } = {}
		local rest: { number } = {}
		local promoted = false
		local level = if #pool > 0 then home[pool[1]].rank else 0
		for _, slot in pool do
			if home[slot].rank == level and #taken < need then
				table.insert(taken, slot)
			else
				table.insert(rest, slot)
			end
		end
		-- A gap is a home file of this level (not the colours') with nobody taken: the nearest man
		-- behind fills it.
		local gaps: { number } = {}
		if #taken < need then
			local used: { [number]: boolean } = {}
			for _, slot in taken do
				used[home[slot].file] = true
			end
			for _, f in homes.byRank[level] or {} do
				if not used[f] then
					used[f] = true
					table.insert(gaps, f)
				end
			end
		end
		while #taken < need and #rest > 0 do
			-- The nearest pair of a gap and a man behind (the nearer rank first).
			local best, bestGap, bestD = 1, 0, math.huge
			for k, slot in rest do
				local h = home[slot]
				if (h.rank - level) * 1000 > bestD then
					break -- rest is in slot order: nobody further back can be nearer
				end
				if #gaps == 0 then
					local d = (h.rank - level) * 1000
					if d < bestD then
						best, bestD = k, d
					end
				end
				for gi, gapFile in gaps do
					local d = (h.rank - level) * 1000 + math.abs(h.file - gapFile)
					if d < bestD then
						best, bestGap, bestD = k, gi, d
					end
				end
			end
			if bestGap > 0 then
				table.remove(gaps, bestGap)
			end
			table.insert(taken, table.remove(rest, best) :: number)
			promoted = true
		end
		-- (Taken from one rank only, they are in slot order, which is file order already.)
		if promoted then
			table.sort(taken, function(a: number, b: number): boolean
				local ha, hb = home[a], home[b]
				if ha.file ~= hb.file then
					return ha.file < hb.file
				end
				return a < b
			end)
		end
		local xs = rankCells[rank]
		local z = (rank - 1) * rankSpacing
		-- The colours stand in the front rank between the men of the left and the right of the
		-- block (near its middle), so nobody walks through them when the line narrows.
		local start = #xs + 1
		if rank == 1 and colours > 0 then
			local left = 0
			for _, slot in taken do
				if home[slot].file < homes.colourFile then
					left += 1
				end
			end
			start = math.clamp(left, 0, #xs - colours) + 1
			for k, b in bearers do
				positions[b] = Vec2.new(xs[start + k - 1], 0)
			end
		end
		for k, slot in taken do
			local cell = if k >= start then k + colours else k
			if loose then
				local jx, jz = Formations.looseJitter(slot)
				positions[slot] = Vec2.new(xs[cell] + jx, math.max(0, z + jz))
			else
				positions[slot] = Vec2.new(xs[cell], z)
			end
		end
		pool = rest
	end

	return positions
end

-- The width a regiment shows now: its ordered depth kept, as many files as its living need.
function Formations.liveFiles(files: number, ranks: number?, living: number): number
	local depth = ranks or math.ceil(living / math.max(files, 1))
	return math.clamp(math.ceil(living / math.max(depth, 1)), 1, math.max(files, 1))
end

--[[
	Square (bible 7.2): a hollow square of 4 faces plus 4 corner men (80 = 4 × 19 + 4), the bearers in
	the middle. Its front face is at z = 0 and the square runs back from there. Men keep their own
	spots (a square doesn't close ranks across faces); the dead just leave gaps. Slots go front face,
	right face, rear face, left face, then the corners; any left over (strength not 4n + 4) join the
	front face.
]]
function Formations.squareLayout(aliveMask: { boolean }): { [number]: Vec2 }
	local strength = #aliveMask - Formations.BEARERS
	-- The square re-forms smaller as men fall (Dec 21): laid out for the living, who take its spots
	-- in slot order.
	local living: { number } = {}
	for i = 1, strength do
		if aliveMask[i] then
			table.insert(living, i)
		end
	end
	local count = math.max(#living, 1)
	local perFace = Formations.defaultFiles("Square", count)
	local frontCount = math.max(0, count - 4 - perFace * 3)
	local step = Formations.FILE_SPACING
	local half = (perFace + 1) * step / 2
	local positions: { [number]: Vec2 } = {}
	local spot = 0
	local function place(x: number, z: number)
		spot += 1
		local slot = living[spot]
		if slot then
			positions[slot] = Vec2.new(x, z)
		end
	end
	for k = 1, frontCount do -- front face
		place((k - (frontCount + 1) / 2) * step, 0)
	end
	for k = 1, perFace do -- right face, front to back
		place(half, k * step)
	end
	for k = 1, perFace do -- rear face, right to left
		place(((perFace + 1) / 2 - k) * step, 2 * half)
	end
	for k = 1, perFace do -- left face, back to front
		place(-half, 2 * half - k * step)
	end
	place(-half, 0) -- corners
	place(half, 0)
	place(half, 2 * half)
	place(-half, 2 * half)
	if aliveMask[strength + 1] then
		positions[strength + 1] = Vec2.new(-Formations.BEARER_HALF_GAP, half)
	end
	if aliveMask[strength + 2] then
		positions[strength + 2] = Vec2.new(Formations.BEARER_HALF_GAP, half)
	end
	return positions
end

--[[
	Wedge: ranks of 1, 3, 5, 7... men from the point back, the colours inside the third
	rank, a short last rank centred. Like the square it is laid out for the living, so it stays a
	point as men fall. One rider follows straight behind another, so the files stay a horse apart.
]]
function Formations.wedgeLayout(aliveMask: { boolean }, rankScale: number?): { [number]: Vec2 }
	local strength = #aliveMask - Formations.BEARERS
	local living: { number } = {}
	for i = 1, strength do
		if aliveMask[i] then
			table.insert(living, i)
		end
	end
	local bearers: { number } = {}
	for b = strength + 1, strength + Formations.BEARERS do
		if aliveMask[b] then
			table.insert(bearers, b)
		end
	end
	local positions: { [number]: Vec2 } = {}
	local rankSpacing = Formations.RANK_SPACING * (rankScale or 1)
	local cells = #living + #bearers
	local soldier, bearer, rank = 0, 0, 0
	while cells > 0 do
		local inRank = math.min(2 * rank + 1, cells)
		cells -= inRank
		for col = 0, inRank - 1 do
			local slot: number?
			local colours = (rank == 2 and col % 2 == 1) or soldier >= #living
			if colours and bearer < #bearers then
				bearer += 1
				slot = bearers[bearer]
			else
				soldier += 1
				slot = living[soldier]
			end
			if slot then
				positions[slot] = Vec2.new((col - (inRank - 1) / 2) * Formations.FILE_SPACING, rank * rankSpacing)
			end
		end
		rank += 1
	end
	return positions
end

-- A shape of its own, which a dragged-out width or open order doesn't change.
function Formations.fixedShape(formation: string): boolean
	return formation == "Square" or formation == "Wedge" or Battery.is(formation)
end

-- Front width in studs of a layout (0 when one file or fewer is left).
function Formations.width(positions: { [number]: Vec2 }, slots: number): number
	local minX, maxX = math.huge, -math.huge
	for i = 1, slots - Formations.BEARERS do
		local p = positions[i]
		if p then
			minX = math.min(minX, p.x)
			maxX = math.max(maxX, p.x)
		end
	end
	if minX > maxX then
		return 0
	end
	return maxX - minX
end

return Formations
