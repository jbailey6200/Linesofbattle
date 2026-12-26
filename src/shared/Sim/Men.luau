--!strict
--[[
	Men (stage 2 item 11, "each man finds his own way"): where every man of a regiment really is.

	The regiment's block (x, z, facing, formation, files, spacing) still says where each man's spot
	is (RegimentSim.worldPositions), and the regiment itself steers by its A* path (Movement, Path).
	Each man walks to his spot with the same Locomotion the clients draw with: accelerating and
	braking, at most CATCH_UP times the regiment's pace, after a short start delay of his own, so a
	line steps off and closes its gaps as men rather than as one block. Men keep a little room
	between them (MIN_GAP, pushed apart in slot order). Balls (Combat) and melee contact use these
	positions (Men.positions).

	Pure and deterministic: the start delays come from a hash of (regiment, slot), never
	from the battle's Rng, so adding men changes no other random draw.
]]

local Battery = require("./Battery")
local Formations = require("./Formations")
local Locomotion = require("./Locomotion")
local RegimentSim = require("./RegimentSim")
local Steer = require("./Steer")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type Vec2 = Formations.Vec2

local Men = {}

Men.MIN_GAP = 1.1 -- studs: men closer than this are pushed apart (a man is about 2 wide, 1 deep)
Men.HORSE_GAP = 3.4 -- studs: horses keep this far apart (0.88 scale: about 2 wide, 8 long)
-- Start delay on a new order (Dec 23, was up to 0.4 s at random): RANK_DELAY a rank, front rank
-- first, so the step-off ripples back through the block, plus up to MAX_DELAY of his own.
Men.MAX_DELAY = 0.35
Men.RANK_DELAY = 0.2
-- A man left more than LAG studs behind his spot (a long line turning to face, a big re-form) runs
-- to it, up to RUN_CAP studs/s, so the line bends rather than breaks (Dec 23).
Men.LAG = 4
Men.RUN_CAP = 11
Men.ABOUT_WORD = 0.4 -- seconds: an about-face, from the word to the first man turning
Men.ABOUT_SPREAD = 0.8 -- seconds: and to the last
Men.RANKS_DELAYED = 3 -- ranks further back wait no longer than the third
Men.SNAP = 25
Men.PASSES = 2 -- relaxation passes of the keep-room push
Men.enabled = true -- tools/mentime turns it off to time the Sim without the men -- studs: a man further than this from his spot (a teleport, a respawn) jumps to it

-- A small deterministic hash in [0, 1) (no Rng: it must not change the battle's random stream).
function Men.hash01(a: number, b: number, c: number): number
	local h = 2166136261 % 2147483647
	for _, v in { a, b, c } do
		h = (h * 31 + (math.floor(v) % 65536)) % 2147483647
		h = (h * 16807) % 2147483647
	end
	return (h % 100003) / 100003
end

-- The regiment's speed now (studs/s), for the men's cap.
local function pace(r: Regiment, speed: number): number
	return if r.marching then (r.pace or speed) else 0
end

--[[
	After an about-face: each man (the colours keep theirs) takes the nearest spot in the new front,
	so the rear rank becomes the front rank and nobody crosses the block. Clients do the same with
	the drawn men (RegimentView, remap). Nearest pairs first; ties go by slot, so it is deterministic.
]]
function Men.aboutFace(r: Regiment)
	local men = r.men
	if men == nil then
		return
	end
	local spots = RegimentSim.worldPositions(r)
	local pairs_: { { d: number, from: number, to: number } } = {}
	local last = #r.alive - Formations.BEARERS
	for from = 1, last do
		local s = men[from]
		if s and spots[from] then
			for to = 1, last do
				local p = spots[to]
				if p and men[to] then
					table.insert(pairs_, { d = (s.x - p.x) ^ 2 + (s.z - p.z) ^ 2, from = from, to = to })
				end
			end
		end
	end
	table.sort(pairs_, function(a: any, b: any): boolean
		if a.d ~= b.d then
			return a.d < b.d
		end
		return if a.from ~= b.from then a.from < b.from else a.to < b.to
	end)
	local taken: { [number]: boolean } = {}
	local placed: { [number]: Locomotion.State } = {}
	for _, p in pairs_ do
		if not taken[p.from] and placed[p.to] == nil then
			taken[p.from] = true
			placed[p.to] = men[p.from] :: Locomotion.State
		end
	end
	for slot, s in placed do
		men[slot] = s
		-- The word of command, then each man faces about at his own moment (Dec 23): the block has
		-- turned in about 1.5 to 2 s, a ripple rather than all at once.
		if not s.mounted then
			s.wait = Men.ABOUT_WORD + Men.hash01(r.id, slot, 1) * Men.ABOUT_SPREAD
			s.held = true
		end
	end
end

-- Where a man put straight onto his spot stands: beside whatever is in it.
local function place(world: Steer.World?, p: Vec2): (number, number)
	if world then
		return Steer.freeNear(world, p.x, p.z)
	end
	return p.x, p.z
end

--[[
	Steps every living man of `r` by dt toward his spot. `speed` is the regiment's own marching speed
	(Movement.speed). Men of the dead are dropped.
]]
function Men.step(r: Regiment, dt: number, speed: number, world: Steer.World?)
	if r.brawl ~= nil and r.men ~= nil then
		return -- in a brawl every man is his own fighter (Brawl moves him); nobody refills anything
	end
	local layout = RegimentSim.layout(r)
	local spots: { [number]: Vec2 } = {}
	for i = 1, #r.alive do
		local q = layout[i]
		if q then
			local wx, wz = RegimentSim.toWorld(r, q.x, q.z)
			spots[i] = { x = wx, z = wz }
		end
	end
	local rankStep = Formations.rankStep(r.formation, r.spacing)
	local horse = r.role == "Cavalry"
	local gap = if horse then Men.HORSE_GAP else Men.MIN_GAP
	local men = r.men
	if men == nil then
		local fresh: { [number]: Locomotion.State } = {}
		for slot, p in spots do
			local x, z = place(world, p)
			fresh[slot] = Locomotion.new(x, z, r.facing, horse)
		end
		r.men = fresh
		return
	end
	-- (Limbering up, the drivers go the length of the battery: they ride it.)
	local snap = if Battery.is(r.formation) then Men.SNAP * 5 else Men.SNAP * 2
	local cap = Locomotion.cap(pace(r, speed))
	for slot = 1, #r.alive do
		local p = spots[slot]
		local s = men[slot]
		if p == nil then
			men[slot] = nil
		elseif s == nil or math.abs(s.x - p.x) + math.abs(s.z - p.z) > snap then
			local x, z = place(world, p)
			men[slot] = Locomotion.new(x, z, r.facing, horse)
		else
			local rank = math.min(math.floor(math.max(layout[slot].z, 0) / rankStep + 0.5), Men.RANKS_DELAYED - 1)
			local delay = rank * Men.RANK_DELAY + Men.hash01(r.id, slot, 0) * Men.MAX_DELAY
			local behind = math.abs(s.x - p.x) + math.abs(s.z - p.z)
			local own = if behind > Men.LAG * 1.4 then math.max(cap, Men.RUN_CAP) else cap
			if world then
				Steer.step(world, s, p.x, p.z, r.facing, dt, own, delay)
			else
				Locomotion.step(s, p.x, p.z, r.facing, dt, own, delay)
			end
		end
	end
	for _ = 1, Men.PASSES do
		-- Keep a little room between men: a pair closer than MIN_GAP is pushed apart, half each, in
		-- slot order (deterministic). Neighbours only, through a coarse grid.
		local cell = math.max(2, gap)
		local grid: { [number]: { number } } = {}
		local function key(x: number, z: number): number
			return math.floor(x / cell) * 100003 + math.floor(z / cell)
		end
		for slot = 1, #r.alive do
			local s = men[slot]
			if s then
				local k = key(s.x, s.z)
				local list = grid[k]
				if list == nil then
					list = {}
					grid[k] = list
				end
				table.insert(list, slot)
			end
		end
		local gap2 = gap * gap
		for slot = 1, #r.alive do
			local a = men[slot]
			if a then
				local cx, cz = math.floor(a.x / cell), math.floor(a.z / cell)
				for ix = cx - 1, cx + 1 do
					for iz = cz - 1, cz + 1 do
						local list = grid[ix * 100003 + iz]
						if list then
							for _, other in list do
								if other > slot then
									local b = men[other] :: Locomotion.State
									local dx, dz = b.x - a.x, b.z - a.z
									local d2 = dx * dx + dz * dz
									if d2 < gap2 then
										local d = math.sqrt(d2)
										if d < 1e-6 then
											-- On top of each other: part them each a different way.
											local angle = (slot * 7 + other * 13) * 0.61803
											dx, dz, d = math.cos(angle), math.sin(angle), 1
										end
										local push = (gap - math.min(d, gap)) / 2
										local ux, uz = dx / d, dz / d
										a.x -= ux * push
										a.z -= uz * push
										b.x += ux * push
										b.z += uz * push
									end
								end
							end
						end
					end
				end
			end
		end
	end
	-- The push never leaves a man inside a tree or a wall.
	if world and (#world.obstacles > 0 or world.grid ~= nil) then
		for slot = 1, #r.alive do
			local m = men[slot]
			if m and Steer.blocked(world, m.x, m.z) then
				m.x, m.z = Steer.freeNear(world, m.x, m.z)
			end
		end
	end
end

-- Where each living man is (keyed by slot): his own position, or his spot before the first step.
function Men.positions(r: Regiment): { [number]: Vec2 }
	local men = r.men
	if men == nil then
		return RegimentSim.worldPositions(r)
	end
	local out = RegimentSim.worldPositions(r) -- a man not stepped yet stands on his spot
	for slot, p in out do
		local s = men[slot]
		if s then
			p.x, p.z = s.x, s.z
		end
	end
	return out
end

-- How far the men are from their spots: the mean and the largest (for reports and specs).
function Men.drift(r: Regiment): (number, number)
	local men = r.men
	if men == nil then
		return 0, 0
	end
	local spots = RegimentSim.worldPositions(r)
	local sum, n, most = 0, 0, 0
	for slot, p in spots do
		local s = men[slot]
		if s then
			local d = math.sqrt((s.x - p.x) ^ 2 + (s.z - p.z) ^ 2)
			sum += d
			n += 1
			most = math.max(most, d)
		end
	end
	return if n > 0 then sum / n else 0, most
end

return Men
