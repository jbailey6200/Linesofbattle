--!strict
--[[
	holdtest (Jeremy Dec 22, Take and Hold): whole AI v AI matches of the mode on Millfield.
	  lune run tools/holdtest [seeds = 48] [foot a side = 3] [horse a side = 1] [points to win] [first seed = 1]
	Prints a line for every match, then the average length, how the points ran, wins a side, how
	often the banners changed, how much of the time regiments stood in a node with nothing to do
	there, and spawn killing: men lost within 15 s of coming back.
	The seeds are shared out over JOBS copies of itself, each printing its matches as JSON.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")

local JOBS = 4
local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 48
local FOOT = tonumber(process.args[2]) or TakeAndHold.roster.foot
local HORSE = tonumber(process.args[3]) or TakeAndHold.roster.horse
local POINTS = tonumber(process.args[4]) or TakeAndHold.pointsToWin
local FIRST = tonumber(process.args[5]) or 1
local WORKER = process.args[6] == "worker"

local EARLY = 15 -- seconds after coming back
local TARGETS = { 160, 180, 200, 220, 240, 260, 280, 300 } -- points to win to compare in one go

local function specs(): { any }
	local out: { any } = {}
	for side = 1, 2 do
		for k = 1, FOOT + HORSE do
			local at = (Millfield.STARTS :: any)[side][k]
			local horse = k > FOOT
			table.insert(out, {
				id = (k - 1) * 2 + side,
				side = side,
				role = if horse then "Cavalry" else "Line",
				strength = if horse then 30 else 40,
				x = at.x,
				z = at.z,
				facing = at.facing,
			})
		end
	end
	return out
end

local function play(seed: number): any
	local rules = table.clone(TakeAndHold) :: any
	rules.pointsToWin = POINTS
	local hold = Objectives.new(Millfield.NODES :: any, rules)
	local s = Battle.new({
		seed = seed,
		balance = B,
		regiments = specs(),
		statTiers = StatTiers,
		grid = Millfield.grid(),
		obstacles = Millfield.obstacles(),
		camps = Millfield.CAMPS :: any,
		hold = hold,
	})
	local watch = MatchRules.newWatch()
	watch.battleSeconds = rules.battleSeconds
	local back: { [number]: number } = {}
	local m = {
		seed = seed,
		respawns = 0,
		atNode = 0, -- ... of them at a node
		early = 0,
		raised = 0,
		idle = 0, -- regiment-seconds in a node that was ours, up and quiet
		alive = 0, -- regiment-seconds in all
		contested = 0, -- node-seconds
		scoring = 0, -- seconds with one side ahead
		leads = 0, -- how often the lead changed hands
		curve = {} :: { any }, -- the points each minute
		reached = {} :: { any }, -- per TARGETS: { when a side first had that many, which }
		charges = {} :: { [string]: number }, -- Charge events by what (start, locked, missed, impact)
		deaths = {} :: { [string]: number }, -- by cause
		volleys = 0,
		stuck = 0, -- regiment-seconds spent far from where it was sent, not marching nor fighting
	}
	local lead = 0
	local planners = { AIPlanner.new(1, seed), AIPlanner.new(2, seed) }
	s.ai = AIPlanner.hook(planners)
	local waiting: { [number]: number } = {}
	local o = nil
	while o == nil do
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Respawn" then
				back[ev.regiment] = s.time
				m.respawns += 1
				local r = Battle.regiment(s, ev.regiment) :: any
				for _, c in (Millfield.CAMPS :: any)[r.side] do
					if c.x == r.x and c.z == r.z then
						m.atNode -= 1
					end
				end
				m.atNode += 1
			elseif ev.kind == "Death" then
				if back[ev.regiment] and s.time - back[ev.regiment] < EARLY then
					m.early += 1
				end
				m.deaths[ev.cause or "volley"] = (m.deaths[ev.cause or "volley"] or 0) + 1
			elseif ev.kind == "Charge" then
				m.charges[ev.what] = (m.charges[ev.what] or 0) + 1
			elseif ev.kind == "Volley" then
				m.volleys += 1
			elseif ev.kind == "Banner" and ev.what == "up" then
				m.raised += 1
			end
		end
		if s.tick % 10 == 0 then
			local a, b = Objectives.worth(hold)
			if a ~= b then
				m.scoring += 1
			end
			for _, n in hold.nodes do
				if n.contested then
					m.contested += 1
				end
				for _, r in s.regiments do
					if r.strength > 0 and Objectives.inside(hold, n, r) and n.up == 1 and n.banner == r.side then
						local quiet = not n.contested and r.move == nil and r.charge == nil and r.targetId == nil
						m.idle += if quiet then 1 else 0
					end
				end
			end
			for _, r in s.regiments do
				m.alive += if r.strength > 0 then 1 else 0
				local slot = planners[r.side].slots[r.id]
				local off = if slot then math.sqrt((slot.x - r.x) ^ 2 + (slot.z - r.z) ^ 2) else 0
				local busy = r.move ~= nil or r.charge ~= nil or r.brawl ~= nil or r.targetId ~= nil or r.strength <= 0
				waiting[r.id] = if busy or off < 30 then 0 else (waiting[r.id] or 0) + 1
				m.stuck += if waiting[r.id] > 15 then 1 else 0
			end
			local now = math.sign(hold.points[1] - hold.points[2])
			if now ~= 0 and now ~= lead then
				m.leads += if lead ~= 0 then 1 else 0
				lead = now
			end
		end
		local target = TARGETS[#m.reached + 1]
		local p1, p2 = hold.points[1], hold.points[2]
		if target and math.max(p1, p2) >= target then
			table.insert(m.reached, { s.time, if p1 > p2 then 1 else 2 })
		end
		if s.tick % 600 == 0 then
			table.insert(m.curve, { hold.points[1], hold.points[2] })
		end
		o = MatchRules.outcome(s, watch)
	end
	local r = o :: any
	local out = m :: any
	out.winner, out.reason, out.seconds = r.winner, r.reason, s.time
	out.points, out.lost = hold.points, s.lost
	return out
end

local function clock(seconds: number): string
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

if WORKER then
	for seed = FIRST, FIRST + SEEDS - 1 do
		print(serde.encode("json", play(seed)))
	end
	return
end

local matches: { any } = {}
local running = 0
for job = 0, JOBS - 1 do
	local first = FIRST + math.floor(SEEDS * job / JOBS)
	local count = FIRST + math.floor(SEEDS * (job + 1) / JOBS) - first
	if count > 0 then
		running += 1
		task.spawn(function()
			local args = { "run", "tools/holdtest", count, FOOT, HORSE, POINTS, first, "worker" }
			for i, a in args do
				(args :: any)[i] = tostring(a)
			end
			local done = process.exec("lune", args :: any)
			if not done.ok then
				print(done.stderr)
				process.exit(1)
			end
			for text in string.gmatch(done.stdout, "[^\n]+") do
				table.insert(matches, serde.decode("json", text))
			end
			running -= 1
		end)
	end
end
while running > 0 do
	task.wait(0.1)
end
table.sort(matches, function(a: any, b: any): boolean
	return a.seed < b.seed
end)

local sum: { [string]: number } = {}
local wins, byTime = { [0] = 0, 0, 0 }, 0
local lengths: { number } = {}
for _, m in matches do
	print(
		string.format(
			"seed %d: side %d by %s at %s, points %d-%d, lost %d/%d, %d respawns (%d at a node), %d killed early, %d banners up, lead changed %d times",
			m.seed,
			m.winner,
			m.reason,
			clock(m.seconds),
			m.points[1],
			m.points[2],
			m.lost[1],
			m.lost[2],
			m.respawns,
			m.atNode,
			m.early,
			m.raised,
			m.leads
		)
	)
	wins[m.winner] += 1
	byTime += if m.reason == "time" then 1 else 0
	table.insert(lengths, m.seconds)
	for _, key in
		{
			"seconds",
			"respawns",
			"atNode",
			"early",
			"raised",
			"idle",
			"alive",
			"contested",
			"stuck",
			"scoring",
			"leads",
		}
	do
		sum[key] = (sum[key] or 0) + m[key]
	end
	sum.lost = (sum.lost or 0) + m.lost[1] + m.lost[2]
	sum.loser = (sum.loser or 0) + math.min(m.points[1], m.points[2])
end
table.sort(lengths)
local n = #matches
print(string.format("\n%d matches, %d foot + %d horse a side, %d points to win", n, FOOT, HORSE, POINTS))
print(
	string.format(
		"length: average %s, middle %s, shortest %s, longest %s, a quarter under %s, a quarter over %s; %d went to the clock",
		clock(sum.seconds / n),
		clock(lengths[math.ceil(n / 2)]),
		clock(lengths[1]),
		clock(lengths[n]),
		clock(lengths[math.ceil(n / 4)]),
		clock(lengths[math.ceil(n * 3 / 4)]),
		byTime
	)
)
local ch, de, vol, secs = {} :: { [string]: number }, {} :: { [string]: number }, 0, 0
for _, m in matches do
	for k, v in m.charges do
		ch[k] = (ch[k] or 0) + v
	end
	for k, v in m.deaths do
		de[k] = (de[k] or 0) + v
	end
	vol += m.volleys
	secs += m.seconds
end
local dead = (de.volley or 0) + (de.melee or 0) + (de.charge or 0)
print(
	string.format(
		"charges a match: started %.1f (one every %.0f s), locked %.1f, missed %.1f; volleys %.0f a match (%.1f a charge)",
		(ch.start or 0) / n,
		secs / math.max(ch.start or 0, 1),
		(ch.locked or 0) / n,
		(ch.missed or 0) / n,
		vol / n,
		vol / math.max(ch.start or 0, 1)
	)
)
print(
	string.format(
		"men killed by: musket fire %d%%, charge impact %d%%, hand to hand %d%%",
		math.round(100 * (de.volley or 0) / math.max(dead, 1)),
		math.round(100 * (de.charge or 0) / math.max(dead, 1)),
		math.round(100 * (de.melee or 0) / math.max(dead, 1))
	)
)
print(string.format("wins: south %d, north %d, draws %d", wins[1], wins[2], wins[0]))
print(
	string.format(
		"points: somebody ahead %.0f%% of the time, the loser ended on %.0f, the lead changed %.1f times a match",
		100 * sum.scoring / sum.seconds,
		sum.loser / n,
		sum.leads / n
	)
)
print(
	string.format(
		"banners up %.1f a match; nodes contested %.0f%% of the time; regiments idle in a safe node %.1f%%, stuck %.1f%% of the time",
		sum.raised / n,
		100 * sum.contested / (5 * sum.seconds),
		100 * sum.idle / sum.alive,
		100 * sum.stuck / sum.alive
	)
)
print(
	string.format(
		"men lost %.0f a match; %.1f respawns (%.0f%% at a node); killed within %d s of coming back: %.1f a match, %.2f%% of all",
		sum.lost / n,
		sum.respawns / n,
		100 * sum.atNode / math.max(sum.respawns, 1),
		EARLY,
		sum.early / n,
		100 * sum.early / math.max(sum.lost, 1)
	)
)
-- How the points ran: the average of the winner's and the loser's, each three minutes.
for minute = 3, 24, 3 do
	local w, l, k = 0, 0, 0
	for _, m in matches do
		local c = m.curve[minute]
		if c then
			w += math.max(c[1], c[2])
			l += math.min(c[1], c[2])
			k += 1
		end
	end
	if k > 0 then
		print(string.format("  at %2d:00  ahead %3.0f, behind %3.0f (%d matches still going)", minute, w / k, l / k, k))
	end
end
-- The same matches, had they been played to fewer points (nobody plays to the score, so they'd have
-- run the same way).
for k, target in TARGETS do
	if target < POINTS then
		local total, south = 0, 0
		for _, m in matches do
			local at = m.reached[k]
			total += if at then at[1] else m.seconds
			south += if (if at then at[2] else m.winner) == 1 then 1 else 0
		end
		print(string.format("  to %d points: average %s, south wins %d", target, clock(total / n), south))
	end
end
