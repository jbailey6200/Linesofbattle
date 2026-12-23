--!strict
--[[
	cavmatch (Dec 22): what the horse does in whole AI v AI matches of Take and Hold on Millfield.
	  lune run tools/cavmatch [seeds = 16] [first seed = 1]
	Prints every charge ordered by who charges, whom and why it could (the target's flank, on the
	march, in a brawl, a countercharge ...); horse charges a side and what they cost each side; how
	long a horse regiment lives; how it spends the match; the men lost by role and cause; and the
	match length, wins and musket fire's share, as tools/holdtest does.
	The seeds are shared out over JOBS copies of itself, each printing its matches as JSON.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Arcs = require("../src/shared/Sim/Arcs")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local StatTiers = require("../src/shared/Config/StatTiers")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")

local JOBS = 4
local B = Balance :: any
local SEEDS = tonumber(process.args[1]) or 16
local FIRST = tonumber(process.args[2]) or 1
local WORKER = process.args[3] == "worker"
local FOOT, HORSE = TakeAndHold.roster.foot, TakeAndHold.roster.horse
local FAR = 200 -- studs: horse this far from every friend is off on its own
local LOOSE = 160 -- ... and this far from the middle of every friendly foot regiment is not with the line

type Count = { [string]: number }

local function add(t: Count, key: string, n: number?)
	t[key] = (t[key] or 0) + (n or 1)
end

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

local function arm(r: any): string
	return if r.role == "Cavalry" then "horse" else "foot"
end

-- Why this charge could be made, as the charger found the target.
-- (first: it charged first, and the target charged back in the same tick).
local function reason(r: any, t: any, first: boolean): string
	if t.charge and t.charge.targetId == r.id and not first then
		return "countercharge"
	elseif t.brawl then
		return "in a brawl"
	elseif t.formation == "Square" then
		return "square"
	end
	local band = Arcs.band(t, r.x, r.z, B)
	if band ~= "Front" then
		return string.lower(band)
	elseif t.role ~= "Cavalry" and t.formation == "Column" then
		return "column"
	elseif t.marching or t.move then
		return "marching, head-on"
	elseif t.strength <= 0.5 * r.strength then
		return "weak, head-on"
	end
	return "standing, head-on"
end

local function play(seed: number): any
	local rules = TakeAndHold :: any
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
	local planners = { AIPlanner.new(1, seed), AIPlanner.new(2, seed) }
	s.ai = AIPlanner.hook(planners)
	local sent: { [number]: any } = {}
	local m = {
		seed = seed,
		charges = {} :: Count, -- "horse on foot: flank" and so on
		horseCharges = { 0, 0 },
		what = {} :: Count, -- the horse's Charge events
		deaths = {} :: Count, -- "horse volley" and so on
		time = {} :: Count, -- horse regiment-seconds by what it is doing
		lives = {} :: { number },
		cost = {} :: Count, -- men lost by each side of the fights horse charged into
		foot = 0, -- foot regiment-seconds, and those in square or forming it
		square = 0,
		turns = 0, -- times the place a horse regiment is sent to jumped 60 studs or more
		tired = 0, -- horse regiment-seconds under the stamina a charge needs
		far = 0, -- horse regiment-seconds over FAR studs from every friend (centre to centre)
		loose = 0, -- ... over LOOSE studs from the centre of every friendly foot regiment
		alive = 0, -- horse regiment-seconds alive
		allCharges = 0, -- charges started by anyone
		raised = 0, -- banners raised to the top
		hvh = {} :: Count, -- horse on horse hand to hand: how many, and how each ended
	}
	-- Horse on horse hand to hand going on: "a:b" to both strengths when it began.
	local melees: { [string]: { a: any, b: any, sa: number, sb: number } } = {}
	local born: { [number]: number } = {}
	-- A horse charge that reached its man: both strengths then, until the horse is out of the brawl.
	local fights: { [number]: { t: any, own: number, enemy: number, key: string } } = {}
	local o = nil
	while o == nil do
		local started: { [number]: boolean } = {}
		for _, e in Battle.step(s) do
			local ev = e :: any
			if ev.kind == "Banner" and ev.what == "up" then
				m.raised += 1
			elseif ev.kind == "Death" then
				local r = Battle.regiment(s, ev.regiment) :: any
				if ev.slot <= r.startingStrength then -- (not the colours)
					add(m.deaths, `{arm(r)} {ev.cause or "volley"}`)
				end
			elseif ev.kind == "Charge" then
				local r = Battle.regiment(s, ev.regiment) :: any
				local t = Battle.regiment(s, ev.target) :: any
				if ev.what == "start" and t then
					m.allCharges += 1
					started[r.id] = true
					local first = t.charge ~= nil and t.charge.startedAt == s.time and not started[t.id]
					add(m.charges, `{arm(r)} on {arm(t)}: {reason(r, t, first)}`)
					if r.role == "Cavalry" then
						m.horseCharges[r.side] += 1
					end
				end
				if r.role == "Cavalry" then
					add(m.what, ev.what)
					if ev.what == "impact" and t then
						fights[r.id] = { t = t, own = r.strength, enemy = t.strength, key = arm(t) }
					end
				end
			end
		end
		-- Horse on horse: begun when two enemy horse regiments share a brawl, ended when they don't.
		for _, a in s.regiments do
			for _, b in s.regiments do
				if a.role == "Cavalry" and b.role == "Cavalry" and a.side == 1 and b.side == 2 then
					local key = `{a.id}:{b.id}`
					local together = a.brawl ~= nil and a.brawl == b.brawl and a.strength > 0 and b.strength > 0
					local f = melees[key]
					if together and f == nil then
						melees[key] = { a = a, b = b, sa = a.strength, sb = b.strength }
						add(m.hvh, "fights")
					elseif not together and f then
						melees[key] = nil
						local low = math.min(a.strength, b.strength)
						add(m.hvh, "men lost", (f.sa - a.strength) + (f.sb - b.strength))
						add(
							m.hvh,
							if low <= 0
								then "ended: one wiped out"
								elseif low <= B.charge.horseRemnant then "ended: one down to a handful"
								else "ended: both rode out"
						)
					end
				end
			end
		end
		for _, r in s.regiments do
			local f = fights[r.id]
			if f and r.brawl == nil then
				fights[r.id] = nil
				add(m.cost, `{f.key} fights`)
				add(m.cost, `{f.key} own`, math.max(0, f.own - r.strength))
				local left = if f.t.strength > f.enemy then 0 else f.t.strength -- (come back whole since)
				add(m.cost, `{f.key} enemy`, f.enemy - left)
				add(m.cost, `{f.key} wiped`, if r.strength <= 0 then 1 else 0)
			end
			if r.role == "Cavalry" then
				if r.strength > 0 and born[r.id] == nil then
					born[r.id] = s.time
				elseif r.strength <= 0 and born[r.id] then
					table.insert(m.lives, s.time - born[r.id])
					born[r.id] = nil
				end
			end
		end
		if s.tick % 10 == 0 then
			for _, r in s.regiments do
				if r.role ~= "Cavalry" and r.strength > 0 then
					m.foot += 1
					m.square += if r.formation == "Square" or r.formingTo == "Square" then 1 else 0
				end
				if r.role == "Cavalry" then
					local doing = if r.strength <= 0
						then "dead"
						elseif r.brawl or s.inMelee[r.id] then "fighting"
						elseif r.charge then "charging"
						elseif r.move == nil then "standing"
						elseif r.running then "running"
						else "walking"
					add(m.time, doing)
					local slot = planners[r.side].slots[r.id] :: any
					local was = sent[r.id]
					if slot and was and (slot.x - was.x) ^ 2 + (slot.z - was.z) ^ 2 >= 3600 then
						m.turns += 1
					end
					sent[r.id] = slot
					add(m.time, "all")
					if r.strength > 0 and r.stamina < B.stamina.minRun then
						m.tired += 1
					end
					if r.strength > 0 then
						m.alive += 1
						local friend, foot = math.huge, math.huge
						for _, q in s.regiments do
							if q ~= r and q.side == r.side and q.strength > 0 then
								local d = math.sqrt((q.x - r.x) ^ 2 + (q.z - r.z) ^ 2)
								friend = math.min(friend, d)
								if q.role ~= "Cavalry" then
									foot = math.min(foot, d)
								end
							end
						end
						m.far += if friend > FAR then 1 else 0
						m.loose += if foot > LOOSE then 1 else 0
					end
				end
			end
		end
		o = MatchRules.outcome(s, watch)
	end
	local out = m :: any
	out.winner, out.seconds = (o :: any).winner, s.time
	return out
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
			local done = process.exec("lune", { "run", "tools/cavmatch", tostring(count), tostring(first), "worker" })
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

local n = #matches
local function total(key: string): Count
	local out: Count = {}
	for _, m in matches do
		for k, v in m[key] do
			add(out, k, v)
		end
	end
	return out
end
local function list(t: Count, format: string, by: number)
	local keys: { string } = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		print(string.format(format, k, t[k] / by))
	end
end

local wins, seconds, a, b, most = { [0] = 0, 0, 0 }, 0, 0, 0, 0
local lives: { number } = {}
local tired, turns, foot, square = 0, 0, 0, 0
local far, loose, alive, allCharges, raised = 0, 0, 0, 0, 0
for _, m in matches do
	far += m.far
	loose += m.loose
	alive += m.alive
	allCharges += m.allCharges
	raised += m.raised
	wins[m.winner] += 1
	seconds += m.seconds
	a += m.horseCharges[1]
	b += m.horseCharges[2]
	most = math.max(most, m.horseCharges[1], m.horseCharges[2])
	tired += m.tired
	turns += m.turns
	foot += m.foot
	square += m.square
	for _, life in m.lives do
		table.insert(lives, life)
	end
end
table.sort(lives)
print(
	string.format(
		"%d matches: average %d:%02d, wins south %d, north %d, draws %d",
		n,
		seconds / n // 60,
		seconds / n % 60,
		wins[1],
		wins[2],
		wins[0]
	)
)
print("charges ordered, a match:")
list(total("charges"), "  %-34s %5.1f", n)
print(string.format("horse charges a match: south %.1f, north %.1f, the most by a side %d", a / n, b / n, most))
list(total("what"), "  %-34s %5.1f", n)
local cost = total("cost")
for _, key in { "foot", "horse" } do
	local k = cost[`{key} fights`] or 0
	if k > 0 then
		print(
			string.format(
				"  a charge that hit %s cost it %.1f men and the horse %.1f; the horse was wiped out in %.0f%%",
				key,
				(cost[`{key} enemy`] or 0) / k,
				(cost[`{key} own`] or 0) / k,
				100 * (cost[`{key} wiped`] or 0) / k
			)
		)
	end
end
if #lives > 0 then
	print(
		string.format(
			"horse regiments wiped out: %.1f a match; the middle one lived %.0f s",
			#lives / n,
			lives[math.ceil(#lives / 2)]
		)
	)
end
local time = total("time")
print("the horse's time:")
list(time, "  %-34s %5.1f%%", time.all / 100)
print(string.format("  too blown to charge %.1f%%", 100 * tired / time.all))
print(string.format("  sent somewhere else (60 studs or more) %.1f times a minute", 60 * turns / time.all))
print(
	string.format(
		"  alive and over %d studs from every friend %.1f%%, over %d from every foot regiment's middle %.1f%%",
		FAR,
		100 * far / math.max(alive, 1),
		LOOSE,
		100 * loose / math.max(alive, 1)
	)
)
print("horse on horse hand to hand, a match:")
list(total("hvh"), "  %-34s %5.1f", n)
print(
	string.format(
		"charges started by anyone %.1f a match (%.2f a minute); banners raised %.1f a match",
		allCharges / n,
		allCharges / (seconds / 60),
		raised / n
	)
)
print(string.format("the foot stood in square %.1f%% of the time", 100 * square / foot))
local deaths = total("deaths")
print("men lost, a match:")
list(deaths, "  %-34s %5.1f", n)
local all, volley = 0, 0
for k, v in deaths do
	all += v
	volley += if string.find(k, "volley", 1, true) then v else 0
end
print(string.format("  musket fire's share of all %.0f%% (%.0f men a match)", 100 * volley / all, all / n))
