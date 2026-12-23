--!strict
--[[
	holdtest (Jeremy Dec 22, Take and Hold): whole AI v AI matches of the mode on Millfield.
	  lune run tools/holdtest [seeds = 48] [foot a side = 3] [horse a side = 1] [points to win] [first seed = 1]
	Prints a line for every match, then the average length, how the points ran, wins a side, how
	often the banners changed, how much of the time regiments stood in a node with nothing to do
	there, and spawn killing: men lost within 15 s of coming back.
	Pairs (Jeremy Dec 22: "minimum 2 ai regiments move and act together", "it almost splits the map
	into zones"): how much of the time a regiment is within PAIRED studs of a partner, how many charges
	went in while a partner stood firing near, and how much of the time a side's pairs are apart.
	"Erratic" (Jeremy Dec 22: "they just move erratically around doing whatever"): how often the
	generals send a regiment somewhere, turn it back, or change its mind, and how much of the time the
	foot stands and fires side by side.
	The seeds are shared out over JOBS copies of itself, each printing its matches as JSON.
]]
local process = require("@lune/process")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local AIPlanner = require("../src/shared/Sim/AIPlanner")
local Balance = require("../src/server-storage/Balance")
local Battle = require("../src/shared/Sim/Battle")
local Charge = require("../src/shared/Sim/Charge")
local HorsePlan = require("../src/shared/Sim/HorsePlan")
local MatchRules = require("../src/shared/Sim/MatchRules")
local Millfield = require("../src/shared/Maps/Millfield")
local Objectives = require("../src/shared/Sim/Objectives")
local Odds = require("../src/shared/Sim/Odds")
local StatTiers = require("../src/shared/Config/StatTiers")
local RegimentSim = require("../src/shared/Sim/RegimentSim")
local TakeAndHold = require("../src/shared/Config/TakeAndHold")

local JOBS = tonumber(process.env.HOLD_JOBS) or 4
local B = Balance :: any
-- HOLD_TUNE="ai.foot.chargeEvenShare=0.3,charge.cooldown=40": try Balance numbers without editing it.
local tune = process.env.HOLD_TUNE
if tune and tune ~= "" then
	local function copy(t: any): any
		local out = {}
		for k, v in t do
			out[k] = if type(v) == "table" then copy(v) else v
		end
		return out
	end
	B = copy(Balance)
	for path, value in string.gmatch(tune, "([%w%.]+)=([^,]+)") do
		local keys = string.split(path, ".")
		local t = B
		for i = 1, #keys - 1 do
			t = t[keys[i]]
		end
		t[keys[#keys]] = if value == "true" then true elseif value == "false" then false else tonumber(value)
	end
end
local SEEDS = tonumber(process.args[1]) or 48
local FOOT = tonumber(process.args[2]) or TakeAndHold.roster.foot
local HORSE = tonumber(process.args[3]) or TakeAndHold.roster.horse
local POINTS = tonumber(process.args[4]) or TakeAndHold.pointsToWin
local FIRST = tonumber(process.args[5]) or 1
local WORKER = process.args[6] == "worker"
-- HOLD_TRACE="regiment:from:to" (seconds) with one seed: that regiment's march and orders, a line
-- each second and each order (to look into a loop the detector found).
local TRACE: { id: number, from: number, to: number }? = nil
if process.env.HOLD_TRACE then
	local parts = string.split(process.env.HOLD_TRACE, ":")
	TRACE =
		{ id = tonumber(parts[1]) :: number, from = tonumber(parts[2]) :: number, to = tonumber(parts[3]) :: number }
end
local HORSE_TRACE = process.env.HOLD_HORSE_TRACE ~= nil -- worker: each horse move order to stderr

local EARLY = 15 -- seconds after coming back
local JUMP = 20 -- studs: a move order this far from the last one's target is a new move
local REVERSE, REVERSE_WITHIN = math.rad(90), 10 -- a reversal: marching this far round from a heading this recent
local MOVING = 2.5 -- studs in a second: marching, not jostled
local TURN = math.rad(45) -- a settled turn of the front this big counts
local QUICK = 5 -- s: a pair's step changing again this soon after the last change
local TURNED_BACK, WITHIN = math.rad(120), 20 -- a reversal: this far round from a march begun this many s ago
local ALONE = 120 -- studs from every friendly foot regiment, centre to centre
local APART = 140 -- ... and farther than a neighbour in the line ever stands (110 to 125, and some play)
local BESIDE = 100 -- ... from a friend's nearest man, or centre to centre (two 40-man lines side by side are 110)
local TARGETS = { 160, 180, 200, 220, 240, 260, 280, 300 } -- points to win to compare in one go
local PAIRED = 150 -- studs, centre to centre, from a partner
local ZONES = 250 -- a side's two pairs this far apart (their middles) are in different places
local NEAR_ZONES = 150 -- ... and this far: at least not in one fight
-- Loops (Studio watch Dec 23: a regiment walked round and round by a house for 30 s): its front turns
-- through over LOOP_TURN in all within LOOP_SECONDS on the march, ending under LOOP_NET studs from
-- where it was, having walked over LOOP_NET. Flicks: a formation change back to the one it had
-- within FLICK s (column, line, column).
local LOOP_TURN, LOOP_SECONDS, LOOP_NET = math.rad(270), 30, 40
local FLICK = 30
local HORSE_NEAR = 80 -- studs, nearest men: a horse standing this near its partner foot stands by it
-- Light infantry (Jeremy Dec 23): HOLD_LIGHT=k makes the k-th foot of each side light infantry with a
-- rifle (default 2: the foot nearest the horse at Millfield's starts, the one HoldPlanner pairs with
-- it); HOLD_LIGHT=0: all line. (Until feature/light-unit's roster makes it.)
local LIGHT_K = tonumber(process.env.HOLD_LIGHT or "2") or 0
local BROKE = 0.6 -- a light regiment caught by horse and left with under this share of its men was broken
local SETTLE = 20 -- s after the impact to see how it ended
-- Kills by who made them (Battle's applyHits -> Odds.record), for the match being played.
local current: any = nil
do
	local record = Odds.record;
	(Odds :: any).record = function(state: any, attacker: any, target: any, kills: number)
		local m = current
		if m and kills > 0 then
			local role = attacker.role
			m.kills[role] = (m.kills[role] or 0) + kills
			m.losses[target.role] = (m.losses[target.role] or 0) + kills
			local arm = if role == "Cavalry" then "horse" else (attacker.weapon or "musket")
			m.byArm[arm] = (m.byArm[arm] or 0) + kills
		end
		return record(state, attacker, target, kills)
	end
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
				role = if horse then "Cavalry" elseif k == LIGHT_K then "Light" else "Line",
				weapon = if not horse and k == LIGHT_K then "rifle" else nil,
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
	rules.tickSeconds = tonumber(process.env.HOLD_TICK) or rules.tickSeconds -- HOLD_TICK=4: try the scoring tick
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
		footDead = 0,
		footShot = 0, -- ... of them by musket fire
		volleys = 0,
		moves = 0, -- Move orders the generals gave
		reversals = 0, -- ... that turned a regiment back on a march begun within WITHIN s
		objectives = 0, -- how often a regiment was given another node
		footTime = 0, -- foot regiment-seconds with a friend alive
		alone = 0, -- ... of them farther than ALONE from every one
		apart = 0, -- ... farther than APART
		footVolleys = 0,
		beside = 0, -- volleys with a friend's nearest man within BESIDE
		near = 0, -- ... a friend's centre within BESIDE
		inLine = 0, -- ... a friend within 140 studs, facing the same way, level with it
		stuck = 0, -- regiment-seconds spent far from where it was sent, not marching nor fighting
		square = 0, -- foot regiment-seconds in square or forming it
		footAlive = 0, -- foot regiment-seconds alive
		firstShot = {} :: { number }, -- by side: when it fired its first volley
		contact = {} :: { number }, -- each foot regiment's stamina at its first volley (first life)
		pairTime = 0, -- regiment-seconds with a partner alive
		paired = 0, -- ... of them within PAIRED of one
		pairCharges = 0, -- charges begun with a partner within PAIRED standing and firing
		zoneTime = 0, -- side-seconds with two pairs in the field
		zoned = 0, -- ... of them ZONES apart
		zonedNear = 0, -- ... NEAR_ZONES apart
		zoneNodes = 0, -- ... on different nodes
		footCharges = 0, -- charges begun by foot
		pairVolleys = 0, -- foot volleys with a foot partner alive and firing too
		sameTarget = 0, -- ... of them at the partner's target (the pair's fire on one regiment)
		-- The pair list (docs/ai-decision-tree.md): pair-seconds on each line and in each band,
		-- fighting retreats begun, calls for help made and answered.
		steps = { 0, 0, 0, 0, 0, 0, 0 },
		bands = { Ahead = 0, Even = 0, Behind = 0, Swamped = 0 },
		pairSeconds = 0,
		retreats = 0,
		calls = 0,
		answered = 0,
		-- Steadiness (Jeremy Dec 23: "they moved so erratically couldn't even tell kinda what they were
		-- doing"), foot regiment-seconds and events: move orders whose target jumps over JUMP studs,
		-- reversals (marching heading over 90 degrees round from one within REVERSE_WITHIN s), settled
		-- turns of the front over 45 degrees, formation changes, target switches; seconds marching.
		-- And per pair: band flips, step changes, step changes within QUICK s of the last one.
		steadyMoves = 0,
		jumps = 0,
		reverses = 0,
		turns = 0,
		forms = 0,
		squares = 0, -- ... of them into square
		autoForms = 0, -- ... the march's own auto-column in or out
		flicks = 0, -- ... back to the formation it had within FLICK s
		loops = 0, -- walks round in a loop (LOOP_TURN)
		loopList = {} :: { any }, -- { time, regiment, x, z }
		jumpsBy = {} :: { [any]: number }, -- moves to a new place by the pair's line of the list
		flipsBy = {} :: { [any]: number }, -- step changes by "from>to"
		switches = 0,
		marching = 0,
		bandFlips = 0,
		stepFlips = 0,
		quickFlips = 0,
		-- The horse (Dec 23 Studio watch: AI cavalry faced a new way every few seconds), per AI horse
		-- regiment: move orders, moves to a new place, reversals, settled turns of the front over 45
		-- degrees, seconds alive, riding (marching, charging or moving), standing, standing within
		-- HORSE_NEAR studs (nearest men) of its partner foot.
		horseAlive = 0,
		horseMoves = 0,
		horseJumps = 0,
		horseReverses = 0,
		horseTurns = 0,
		horseRiding = 0,
		horseStanding = 0,
		horseByWard = 0,
		horseCharges = 0,
		horseByWard150 = 0,
		horseNew = {} :: { [string]: number }, -- new waiting places by why
		horseWhy = {} :: { [string]: number }, -- horse move orders by what the slot was for
		-- Light infantry: kills made and men lost by role, men killed by arm (musket, rifle, horse),
		-- regiment-seconds alive by role; horse charges: all, at light and how they ended (broken: the
		-- light left with under BROKE of its men SETTLE s after the impact; held: caught but not broken;
		-- escaped: no impact), and charges that ended on a square (bounced off it).
		kills = {} :: { [string]: number },
		losses = {} :: { [string]: number },
		byArm = {} :: { [string]: number },
		roleSec = {} :: { [string]: number },
		hcAll = 0,
		hcLight = 0,
		hcLightBroken = 0,
		hcLightHeld = 0,
		hcLightEscaped = 0,
		hcSquare = 0,
		hcImpact = 0,
		lightBack = 0, -- light move orders back from foot or horse (HoldPlanner.lightPlace)
	}
	current = m
	local rides: { [number]: any } = {} -- horse regiment -> its charge under way
	local steady: { [number]: any } = {}
	local horseSt: { [number]: any } = {}
	local pairWas: { [string]: any } = {}
	local wasRetreating: { [string]: boolean } = {}
	local callOpen: { [string]: boolean } = {} -- a call under way, not yet answered
	local wasCalling: { [string]: boolean } = {}
	local fired: { [number]: boolean } = {}
	local lead = 0
	local planners = { AIPlanner.new(1, seed), AIPlanner.new(2, seed) }
	local general = AIPlanner.hook(planners)
	-- Who each regiment's partners are (the planners' pairs).
	local function mates(side: number): { [number]: { number } }
		local out: { [number]: { number } } = {}
		for _, b in (planners[side] :: any).brigades or {} do
			if b.kind == "foot" then
				for _, id in b.partners or {} do
					out[id] = out[id] or {}
					for _, o in b.partners do
						if o ~= id then
							table.insert(out[id], o)
						end
					end
				end
			end
		end
		return out
	end
	local function live(id: number): any
		local r = Battle.regiment(s, id) :: any
		return if r and r.strength > 0 then r else nil
	end
	local sent: { [number]: { at: number, heading: number } } = {}
	local goal: { [number]: number } = {}
	local lastTo: { [number]: { number } } = {}
	s.ai = function(state: any)
		local before = #state.orders
		general(state)
		for i = before + 1, #state.orders do
			local q = state.orders[i]
			if TRACE and TRACE.id == q.regimentId and s.time >= TRACE.from and s.time <= TRACE.to then
				local o = q.order :: any
				print(
					string.format(
						"  %6.1f order %s to (%s, %s) facing %s",
						s.time,
						q.kind,
						tostring(o.x and math.floor(o.x)),
						tostring(o.z and math.floor(o.z)),
						tostring(o.facing and math.floor(math.deg(o.facing))) .. (o.formation or "")
					)
				)
			end
			if q.kind == "Move" then
				local r = Battle.regiment(s, q.regimentId) :: any
				local h = RegimentSim.headingTo(r.x, r.z, q.order.x, q.order.z)
				local last = sent[r.id]
				m.moves += 1
				if r.role == "Cavalry" then
					m.horseMoves += 1
					local was = lastTo[r.id]
					if was == nil or RegimentSim.distance(was[1], was[2], q.order.x, q.order.z) > JUMP then
						m.horseJumps += 1
					end
					local pl = planners[r.side] :: any
					local hm = (pl.horse or {})[r.id]
					local act = (pl.memory[r.id] or {}).action
					local why = if act == "Withdraw" or act == "Charge" then act else (hm and hm.why or "?")
					m.horseWhy[why] = (m.horseWhy[why] or 0) + 1
					if HORSE_TRACE then
						local w = if hm and hm.ward then Battle.regiment(s, hm.ward) :: any else nil
						stdio.ewrite(
							string.format(
								"%6.1f h%d %-8s to (%4.0f,%4.0f) f%3.0f from (%4.0f,%4.0f) f%3.0f ward %s (%4.0f,%4.0f) stam %3.0f prey %s\n",
								s.time,
								r.id,
								why,
								q.order.x,
								q.order.z,
								math.deg(q.order.facing or 0) % 360,
								r.x,
								r.z,
								math.deg(r.facing) % 360,
								tostring(hm and hm.ward),
								w and w.x or 0,
								w and w.z or 0,
								r.stamina,
								tostring(hm and hm.prey)
							)
						)
					end
					lastTo[r.id] = { q.order.x, q.order.z }
				else
					m.steadyMoves += 1
					local was0 = lastTo[r.id]
					local fresh = was0 == nil or RegimentSim.distance(was0[1], was0[2], q.order.x, q.order.z) > JUMP
					local lm = ((planners[r.side] :: any).light or {})[r.id]
					if
						fresh
						and r.role == "Light"
						and lm
						and (lm.why == "back" or lm.why == "horse")
						and lm.at
						and lm.at.x == q.order.x
						and lm.at.z == q.order.z
					then
						m.lightBack += 1
					end
					local was = lastTo[r.id]
					if was == nil or RegimentSim.distance(was[1], was[2], q.order.x, q.order.z) > JUMP then
						m.jumps += 1
						-- (by the line of the list its pair is on)
						local stepNow = 0
						local home = ((planners[r.side] :: any).homes or {})[r.id]
						for _, b in (planners[r.side] :: any).brigades or {} do
							if b.id == home then
								stepNow = b.step or 0
							end
						end
						m.jumpsBy[stepNow] = (m.jumpsBy[stepNow] or 0) + 1
					end
					lastTo[r.id] = { q.order.x, q.order.z }
				end
				if last and s.time - last.at <= WITHIN then
					m.reversals += if math.abs(RegimentSim.angleDiff(h, last.heading)) > TURNED_BACK then 1 else 0
				end
				sent[r.id] = { at = s.time, heading = h }
			end
		end
	end
	local function foot(r: any): boolean
		return r.role ~= "Cavalry" and r.role ~= "Artillery" and r.strength > 0
	end
	local function volley(r: any)
		if not foot(r) then
			return
		end
		local beside, near, inLine = false, false, false
		local fx, fz = RegimentSim.forward(r.facing)
		for _, o in s.regiments do
			if o ~= r and o.side == r.side and foot(o) then
				local d = RegimentSim.distance(r.x, r.z, o.x, o.z)
				beside = beside or Charge.gap(r, o) <= BESIDE
				near = near or d <= BESIDE
				inLine = inLine
					or d <= 140
						and math.abs(RegimentSim.angleDiff(r.facing, o.facing)) <= math.rad(35)
						and math.abs((o.x - r.x) * fx + (o.z - r.z) * fz) <= 45
			end
		end
		m.footVolleys += 1
		m.beside += if beside then 1 else 0
		m.near += if near then 1 else 0
		m.inLine += if inLine then 1 else 0
	end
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
				if (Battle.regiment(s, ev.regiment) :: any).role ~= "Cavalry" then
					m.footDead += 1
					m.footShot += if (ev.cause or "volley") == "volley" then 1 else 0
				end
			elseif ev.kind == "Charge" then
				m.charges[ev.what] = (m.charges[ev.what] or 0) + 1
				local cr = Battle.regiment(s, ev.regiment) :: any
				if cr and cr.role == "Cavalry" then
					local ride = rides[cr.id]
					if ev.what == "start" then
						local tg = Battle.regiment(s, ev.target) :: any
						local light = tg ~= nil and tg.role == "Light"
						rides[cr.id] = { target = ev.target, light = light, men = tg and tg.strength or 0 }
						m.hcAll += 1
						m.hcLight += if light then 1 else 0
					elseif ride and ride.impactAt == nil then
						if ev.what == "bounce" then
							local tg = Battle.regiment(s, ride.target) :: any
							m.hcSquare += if tg and (tg.formation == "Square" or tg.formingTo == "Square") then 1 else 0
							m.hcLightEscaped += if ride.light then 1 else 0
							rides[cr.id] = nil
						elseif ev.what == "impact" then
							ride.impactAt = s.time
							m.hcImpact += 1
						elseif
							ev.what == "missed"
							or ev.what == "faltered"
							or ev.what == "end"
							or ev.what == "refused"
						then
							m.hcLightEscaped += if ride.light then 1 else 0
							rides[cr.id] = nil
						end
					end
				end
				local r = live(ev.regiment)
				if ev.what == "start" and r then
					m.footCharges += if foot(r) then 1 else 0
					m.horseCharges += if r.role == "Cavalry" then 1 else 0
					for _, id in mates(r.side)[r.id] or {} do
						local o = live(id)
						if
							o
							and o.move == nil
							and o.targetId ~= nil
							and RegimentSim.distance(r.x, r.z, o.x, o.z) <= PAIRED
						then
							m.pairCharges += 1
							break
						end
					end
				end
			elseif ev.kind == "Volley" then
				m.volleys += 1
				local r = Battle.regiment(s, ev.from) :: any
				volley(r)
				if foot(r) and r.targetId then
					for _, id in mates(r.side)[r.id] or {} do
						local q = live(id)
						if q and foot(q) and q.targetId then
							m.pairVolleys += 1
							m.sameTarget += if q.targetId == r.targetId then 1 else 0
							break
						end
					end
				end
				m.firstShot[r.side] = m.firstShot[r.side] or s.time
				if foot(r) and not fired[r.id] and not back[r.id] then
					table.insert(m.contact, r.stamina)
				end
				fired[r.id] = true
			elseif ev.kind == "Banner" and ev.what == "up" then
				m.raised += 1
			end
		end
		if s.tick % 10 == 0 then
			local tr = TRACE and Battle.regiment(s, TRACE.id) :: any
			if tr and TRACE and s.time >= TRACE.from and s.time <= TRACE.to then
				local mv = tr.move
				print(
					string.format(
						"  %6.1f at (%.0f, %.0f) facing %3.0f %s%s pace %.1f move %s path %s/%d charge %s brawl %s target %s",
						s.time,
						tr.x,
						tr.z,
						math.deg(tr.facing),
						tr.formation,
						if tr.autoColumn then "(auto)" else "",
						tr.pace or 0,
						if mv then string.format("(%.0f, %.0f)", mv.x, mv.z) else "-",
						tostring(tr.pathIndex),
						if tr.path then #tr.path else 0,
						tostring(tr.charge ~= nil),
						tostring(tr.brawl ~= nil),
						tostring(tr.targetId)
					)
				)
				local pl = planners[tr.side] :: any
				local home = (pl.homes or {})[tr.id]
				for _, b in pl.brigades or {} do
					if b.id == home then
						local sl = pl.slots[tr.id]
						print(
							string.format(
								"         step %s phase %s band %s slot %s light %s",
								tostring(b.step),
								tostring(b.phase),
								tostring(b.band),
								if sl then string.format("(%.0f, %.0f)", sl.x, sl.z) else "-",
								tostring(((pl.light or {})[tr.id] or {}).why)
							)
						)
					end
				end
			end
			for _, r in s.regiments do
				if r.strength > 0 then
					m.roleSec[r.role] = (m.roleSec[r.role] or 0) + 1
				end
			end
			for id, ride in rides do
				if ride.impactAt and s.time - ride.impactAt >= SETTLE then
					local tg = Battle.regiment(s, ride.target) :: any
					if ride.light then
						local broken = tg == nil or tg.strength <= BROKE * ride.men or tg.goneAt ~= nil
						m.hcLightBroken += if broken then 1 else 0
						m.hcLightHeld += if broken then 0 else 1
					end
					rides[id] = nil
				end
			end
			for _, r in s.regiments do
				if r.role ~= "Cavalry" or r.strength <= 0 then
					horseSt[r.id] = nil
					continue
				end
				local st = horseSt[r.id]
				if st == nil then
					st = { x = r.x, z = r.z, heads = {}, face = r.facing, ref = r.facing }
					horseSt[r.id] = st
				end
				m.horseAlive += 1
				local hm = ((planners[r.side] :: any).horse or {})[r.id]
				if hm and hm.waiting and hm.waiting ~= st.waiting and hm.waiting.x ~= (st.waiting or {}).x then
					local k = hm.newWhy or "?"
					m.horseNew[k] = (m.horseNew[k] or 0) + 1
				end
				st.waiting = hm and hm.waiting
				local d = RegimentSim.distance(st.x, st.z, r.x, r.z)
				local riding = r.move ~= nil or r.charge ~= nil or d > MOVING
				if riding then
					m.horseRiding += 1
				elseif r.brawl == nil then
					m.horseStanding += 1
					local wardId = HorsePlan.wardOf(planners[r.side] :: any, r)
					local w = if wardId then live(wardId) else nil
					m.horseByWard += if w and Charge.gap(r, w) <= HORSE_NEAR then 1 else 0
					m.horseByWard150 += if w and Charge.gap(r, w) <= 150 then 1 else 0
				end
				if r.charge == nil and r.brawl == nil and d > MOVING then
					local h = RegimentSim.headingTo(st.x, st.z, r.x, r.z)
					local back = false
					for _, e in st.heads do
						back = back
							or (s.time - e[1] <= REVERSE_WITHIN and math.abs(RegimentSim.angleDiff(h, e[2])) > REVERSE)
					end
					if back then
						m.horseReverses += 1
						st.heads = {}
					end
					table.insert(st.heads, { s.time, h })
					while #st.heads > 0 and s.time - st.heads[1][1] > REVERSE_WITHIN do
						table.remove(st.heads, 1)
					end
				end
				if math.abs(RegimentSim.angleDiff(r.facing, st.face)) < math.rad(5) then
					if math.abs(RegimentSim.angleDiff(r.facing, st.ref)) > TURN then
						m.horseTurns += 1
					end
					st.ref = r.facing
				end
				st.x, st.z, st.face = r.x, r.z, r.facing
			end
			for _, r in s.regiments do
				if not foot(r) then
					steady[r.id] = nil
					continue
				end
				local st = steady[r.id]
				if st == nil then
					st = {
						x = r.x,
						z = r.z,
						heads = {},
						face = r.facing,
						ref = r.facing,
						form = r.formation,
						trail = {},
						forms = {},
						auto = r.autoColumn,
					}
					steady[r.id] = st
				end
				m.marching += if r.move ~= nil and r.charge == nil then 1 else 0
				local d = RegimentSim.distance(st.x, st.z, r.x, r.z)
				if r.charge == nil and r.brawl == nil and d > MOVING then
					local h = RegimentSim.headingTo(st.x, st.z, r.x, r.z)
					local back = false
					for _, e in st.heads do
						back = back
							or (s.time - e[1] <= REVERSE_WITHIN and math.abs(RegimentSim.angleDiff(h, e[2])) > REVERSE)
					end
					if back then
						m.reverses += 1
						st.heads = {}
					end
					table.insert(st.heads, { s.time, h })
					while #st.heads > 0 and s.time - st.heads[1][1] > REVERSE_WITHIN do
						table.remove(st.heads, 1)
					end
				end
				if math.abs(RegimentSim.angleDiff(r.facing, st.face)) < math.rad(5) then
					if math.abs(RegimentSim.angleDiff(r.facing, st.ref)) > TURN then
						m.turns += 1
					end
					st.ref = r.facing
				end
				if r.formation ~= st.form then
					if process.env.HOLD_FORMS then
						print(
							string.format(
								"  %6.1f regiment %d %s > %s%s at (%.0f, %.0f) %s",
								s.time,
								r.id,
								st.form,
								r.formation,
								if r.autoColumn then " (auto)" else "",
								r.x,
								r.z,
								if r.move
									then string.format("moving to (%.0f, %.0f)", r.move.x, r.move.z)
									else "standing"
							)
						)
					end
					m.forms += 1
					m.squares += if r.formation == "Square" then 1 else 0
					m.autoForms += if r.autoColumn or st.auto then 1 else 0
					for _, f in st.forms do
						if s.time - f[1] <= FLICK and f[2] == r.formation then
							m.flicks += 1
							break
						end
					end
					table.insert(st.forms, { s.time, st.form })
					while #st.forms > 0 and s.time - st.forms[1][1] > FLICK do
						table.remove(st.forms, 1)
					end
				end
				st.auto = r.autoColumn
				-- Loops: the last LOOP_SECONDS on the march (a charge, a fight or a stop starts it over).
				if r.move ~= nil and r.charge == nil and r.brawl == nil then
					table.insert(st.trail, { s.time, r.x, r.z, r.facing })
					while s.time - st.trail[1][1] > LOOP_SECONDS do
						table.remove(st.trail, 1)
					end
					local turn, walked = 0, 0
					for i = 2, #st.trail do
						local a, b = st.trail[i - 1], st.trail[i]
						turn += math.abs(RegimentSim.angleDiff(b[4], a[4]))
						walked += RegimentSim.distance(a[2], a[3], b[2], b[3])
					end
					local first = st.trail[1]
					if
						turn > LOOP_TURN
						and walked > LOOP_NET
						and RegimentSim.distance(first[2], first[3], r.x, r.z) < LOOP_NET
					then
						m.loops += 1
						table.insert(m.loopList, { s.time, r.id, r.x, r.z, turn, walked })
						st.trail = {}
					end
				else
					st.trail = {}
				end
				if r.targetId and st.target and r.targetId ~= st.target then
					m.switches += 1
				end
				st.x, st.z, st.face, st.form = r.x, r.z, r.facing, r.formation
				st.target = r.targetId or st.target
			end
			for side = 1, 2 do
				for _, b in (planners[side] :: any).brigades or {} do
					local key = side .. ":" .. b.id
					if b.kind == "foot" and #b.members > 0 then
						local w = pairWas[key]
						if w then
							m.bandFlips += if b.band ~= nil and w.band ~= b.band then 1 else 0
							if b.step ~= w.step then
								local k = `{w.step}>{b.step}`
								m.flipsBy[k] = (m.flipsBy[k] or 0) + 1
								m.stepFlips += 1
								m.quickFlips += if s.time - w.at < QUICK then 1 else 0
								w.at = s.time
							end
							w.band, w.step = b.band, b.step
						else
							pairWas[key] = { band = b.band, step = b.step, at = s.time }
						end
					else
						pairWas[key] = nil
					end
				end
			end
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
				local to = ((planners[r.side] :: any).nodes or {})[r.id] or 0
				if r.strength > 0 then
					m.objectives += if goal[r.id] and goal[r.id] ~= to then 1 else 0
					goal[r.id] = to
				else
					goal[r.id], sent[r.id] = nil :: any, nil :: any -- it comes back to new orders
				end
				if foot(r) then
					local closest = math.huge
					for _, o in s.regiments do
						if o ~= r and o.side == r.side and foot(o) then
							closest = math.min(closest, RegimentSim.distance(r.x, r.z, o.x, o.z))
						end
					end
					m.footTime += if closest < math.huge then 1 else 0
					m.alone += if closest < math.huge and closest > ALONE then 1 else 0
					m.apart += if closest < math.huge and closest > APART then 1 else 0
				end
				m.alive += if r.strength > 0 then 1 else 0
				if foot(r) then
					m.footAlive += 1
					m.square += if r.formation == "Square" or r.formingTo == "Square" then 1 else 0
				end
				local slot = planners[r.side].slots[r.id]
				local off = if slot then math.sqrt((slot.x - r.x) ^ 2 + (slot.z - r.z) ^ 2) else 0
				local busy = r.move ~= nil or r.charge ~= nil or r.brawl ~= nil or r.targetId ~= nil or r.strength <= 0
				waiting[r.id] = if busy or off < 30 then 0 else (waiting[r.id] or 0) + 1
				m.stuck += if waiting[r.id] > 15 then 1 else 0
			end
			for side = 1, 2 do
				local pairsOf = mates(side)
				for id, list in pairsOf do
					local r = live(id)
					if r then
						local any, near = false, false
						for _, o in list do
							local q = live(o)
							if q then
								any = true
								near = near or RegimentSim.distance(r.x, r.z, q.x, q.z) <= PAIRED
							end
						end
						m.pairTime += if any then 1 else 0
						m.paired += if any and near then 1 else 0
					end
				end
				local middles: { { number } } = {}
				for _, b in (planners[side] :: any).brigades or {} do
					if b.kind == "foot" then
						local sx, sz, k = 0, 0, 0
						for _, id in b.members do
							local q = live(id)
							if q then
								sx, sz, k = sx + q.x, sz + q.z, k + 1
							end
						end
						if k > 0 then
							table.insert(middles, { sx / k, sz / k, if b.objective then b.objective.node or 0 else 0 })
						end
					end
				end
				if #middles >= 2 then
					m.zoneTime += 1
					local a, c = middles[1], middles[2]
					local d = RegimentSim.distance(a[1], a[2], c[1], c[2])
					m.zoned += if d > ZONES then 1 else 0
					m.zonedNear += if d > NEAR_ZONES then 1 else 0
					m.zoneNodes += if a[3] ~= c[3] then 1 else 0
				end
			end
			for side = 1, 2 do
				local helpedNow: { [number]: boolean } = {}
				for _, b in (planners[side] :: any).brigades or {} do
					if b.kind == "foot" and b.helping then
						helpedNow[b.helping] = true
					end
				end
				for _, b in (planners[side] :: any).brigades or {} do
					local key = side .. ":" .. b.id
					if b.kind == "foot" and #b.members > 0 then
						m.pairSeconds += 1
						if b.step and b.step >= 1 then
							m.steps[b.step] += 1
						end
						m.bands[b.band] = (m.bands[b.band] or 0) + 1
						if b.retreating and not wasRetreating[key] then
							m.retreats += 1
						end
						if b.calling and not wasCalling[key] then
							m.calls += 1
							callOpen[key] = true
						end
						if callOpen[key] and helpedNow[b.id] then
							m.answered += 1
							callOpen[key] = nil
						end
						if not b.calling then
							callOpen[key] = nil
						end
					end
					wasRetreating[key] = b.retreating == true
					wasCalling[key] = b.calling == true
				end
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
			"footDead",
			"footShot",
			"moves",
			"reversals",
			"objectives",
			"footTime",
			"alone",
			"apart",
			"footVolleys",
			"beside",
			"near",
			"inLine",
			"square",
			"footAlive",
			"pairTime",
			"paired",
			"pairCharges",
			"zoneTime",
			"zoned",
			"zonedNear",
			"zoneNodes",
			"pairVolleys",
			"sameTarget",
			"footCharges",
			"steadyMoves",
			"jumps",
			"reverses",
			"turns",
			"forms",
			"squares",
			"autoForms",
			"flicks",
			"loops",
			"switches",
			"marching",
			"bandFlips",
			"stepFlips",
			"quickFlips",
			"pairSeconds",
			"horseAlive",
			"horseMoves",
			"horseJumps",
			"horseReverses",
			"horseTurns",
			"horseRiding",
			"horseStanding",
			"horseByWard",
			"horseCharges",
			"horseByWard150",
			"hcAll",
			"hcLight",
			"hcLightBroken",
			"hcLightHeld",
			"hcLightEscaped",
			"hcSquare",
			"hcImpact",
			"lightBack",
		}
	do
		sum[key] = (sum[key] or 0) + m[key]
	end
	for _, part in { "kills", "losses", "byArm", "roleSec" } do
		for k, v in m[part] or {} do
			sum[part .. ":" .. k] = (sum[part .. ":" .. k] or 0) + v
		end
	end
	sum.lost = (sum.lost or 0) + m.lost[1] + m.lost[2]
	sum.loser = (sum.loser or 0) + math.min(m.points[1], m.points[2])
	local first = math.min(m.firstShot[1] or m.seconds, m.firstShot[2] or m.seconds)
	sum.first = (sum.first or 0) + first
	sum.firstS = (sum.firstS or 0) + (m.firstShot[1] or m.seconds)
	sum.firstN = (sum.firstN or 0) + (m.firstShot[2] or m.seconds)
	for _, v in m.contact do
		sum.contact = (sum.contact or 0) + v
		sum.contacts = (sum.contacts or 0) + 1
		sum.blown = (sum.blown or 0) + if v < 25 then 1 else 0
		sum.lowest = math.min(sum.lowest or 100, v)
	end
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
		"men killed by: musket fire %d%%, charge impact %d%%, hand to hand %d%%; of the foot alone, musket fire %d%%",
		math.round(100 * (de.volley or 0) / math.max(dead, 1)),
		math.round(100 * (de.charge or 0) / math.max(dead, 1)),
		math.round(100 * (de.melee or 0) / math.max(dead, 1)),
		math.round(100 * sum.footShot / math.max(sum.footDead, 1))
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
local minutes = sum.alive / 60
print(
	string.format(
		"erratic: a regiment a minute: %.2f moves ordered, %.2f turned back, %.2f changes of objective",
		sum.moves / minutes,
		sum.reversals / minutes,
		sum.objectives / minutes
	)
)
print(
	string.format(
		"as an army: foot alone %.0f%% of the time (over %d studs from any other: %.0f%%); volleys with a friend's men within %d studs %.0f%% (centre to centre %.0f%%), side by side in line %.0f%%",
		100 * sum.alone / sum.footTime,
		APART,
		100 * sum.apart / sum.footTime,
		BESIDE,
		100 * sum.beside / sum.footVolleys,
		100 * sum.near / sum.footVolleys,
		100 * sum.inLine / sum.footVolleys
	)
)
print(
	string.format(
		"opening: first shot at %s (south's %s, north's %s); foot stamina at its first volley %.0f average, lowest %.0f, under 25 %.0f%%; foot in square %.1f%% of the time",
		clock(sum.first / n),
		clock(sum.firstS / n),
		clock(sum.firstN / n),
		(sum.contact or 0) / math.max(sum.contacts or 0, 1),
		sum.lowest or 0,
		100 * (sum.blown or 0) / math.max(sum.contacts or 0, 1),
		100 * sum.square / math.max(sum.footAlive, 1)
	)
)
print(
	string.format(
		"pairs: a regiment within %d studs of a partner %.0f%% of the time; charges begun beside a partner standing and firing %.1f a match (of %.1f); a side's pairs over %d studs apart %.0f%% of the time (over %d: %.0f%%), on different nodes %.0f%%",
		PAIRED,
		100 * sum.paired / math.max(sum.pairTime, 1),
		sum.pairCharges / n,
		(ch.start or 0) / n,
		NEAR_ZONES,
		100 * sum.zonedNear / math.max(sum.zoneTime, 1),
		ZONES,
		100 * sum.zoned / math.max(sum.zoneTime, 1),
		100 * sum.zoneNodes / math.max(sum.zoneTime, 1)
	)
)
do
	local steps, bands = { 0, 0, 0, 0, 0, 0, 0 }, { Ahead = 0, Even = 0, Behind = 0, Swamped = 0 }
	local total, retreats, calls, answered = 0, 0, 0, 0
	for _, m in matches do
		for i = 1, 7 do
			steps[i] += (m.steps or {})[i] or 0
		end
		for k, v in m.bands or {} do
			bands[k] = (bands[k] or 0) + v
		end
		total += m.pairSeconds or 0
		retreats += m.retreats or 0
		calls += m.calls or 0
		answered += m.answered or 0
	end
	local share = {}
	for i = 1, 7 do
		table.insert(share, string.format("%d: %.0f%%", i, 100 * steps[i] / math.max(total, 1)))
	end
	print("pair list: time on each line " .. table.concat(share, ", "))
	print(
		string.format(
			"odds: Ahead %.0f%%, Even %.0f%%, Behind %.0f%%, Swamped %.0f%% of pair time; fighting retreats %.1f a match; calls for help %.1f a match, %.1f answered",
			100 * bands.Ahead / math.max(total, 1),
			100 * bands.Even / math.max(total, 1),
			100 * bands.Behind / math.max(total, 1),
			100 * bands.Swamped / math.max(total, 1),
			retreats / n,
			calls / n,
			answered / n
		)
	)
end
do
	local fm = sum.footAlive / 60
	local pm = math.max(sum.pairSeconds, 1) / 60
	print(
		string.format(
			"steadiness, a foot regiment a minute: %.2f move orders, %.2f to a new place (over %d studs), %.2f reversals, %.2f turns of the front, %.2f formation changes (%.2f into square), %.2f target switches; marching %.0f%% of the time",
			sum.steadyMoves / fm,
			sum.jumps / fm,
			JUMP,
			sum.reverses / fm,
			sum.turns / fm,
			sum.forms / fm,
			sum.squares / fm,
			sum.switches / fm,
			100 * sum.marching / math.max(sum.footAlive, 1)
		)
	)
	print(
		string.format(
			"  formation changes a foot regiment a minute: %.2f the march's own column in or out, %.2f back within %d s; loops (front round %d degrees in %d s, ending within %d studs): %d in %d matches",
			sum.autoForms / fm,
			sum.flicks / fm,
			FLICK,
			math.deg(LOOP_TURN),
			LOOP_SECONDS,
			LOOP_NET,
			sum.loops,
			#matches
		)
	)
	for _, m in matches do
		for _, l in m.loopList or {} do
			print(
				string.format(
					"    loop: seed %d at %s, regiment %d near (%.0f, %.0f), turned %.0f degrees, walked %.0f studs",
					m.seed,
					clock(l[1]),
					l[2],
					l[3],
					l[4],
					math.deg(l[5]),
					l[6]
				)
			)
		end
	end
	local by, fl = {}, {}
	for _, m in matches do
		for k, v in m.jumpsBy or {} do
			by[k] = (by[k] or 0) + v
		end
		for k, v in m.flipsBy or {} do
			fl[k] = (fl[k] or 0) + v
		end
	end
	local parts = {}
	for k, v in by do
		table.insert(parts, { k, v })
	end
	table.sort(parts, function(a, b)
		return a[2] > b[2]
	end)
	local text = {}
	for _, kv in parts do
		table.insert(text, string.format("%s: %.2f", tostring(kv[1]), kv[2] / fm))
	end
	print("  moves to a new place by the pair's line: " .. table.concat(text, ", "))
	parts, text = {}, {}
	for k, v in fl do
		table.insert(parts, { k, v })
	end
	table.sort(parts, function(a, b)
		return a[2] > b[2]
	end)
	for i = 1, math.min(10, #parts) do
		table.insert(text, string.format("%s %.2f", parts[i][1], parts[i][2] / pm))
	end
	print("  step changes a pair a minute: " .. table.concat(text, ", "))
	print(
		string.format(
			"steadiness, a pair a minute: %.2f band flips, %.2f step changes (%.2f within %d s of the last)",
			sum.bandFlips / pm,
			sum.stepFlips / pm,
			sum.quickFlips / pm,
			QUICK
		)
	)
end
do
	local hm = math.max(sum.horseAlive, 1) / 60
	print(
		string.format(
			"steadiness, a horse regiment a minute: %.2f move orders, %.2f to a new place (over %d studs), %.2f reversals, %.2f turns of the front; riding %.0f%%, standing %.0f%% of the time (by its partner, within %d studs: %.0f%%); horse charges %.1f a match",
			sum.horseMoves / hm,
			sum.horseJumps / hm,
			JUMP,
			sum.horseReverses / hm,
			sum.horseTurns / hm,
			100 * sum.horseRiding / math.max(sum.horseAlive, 1),
			100 * sum.horseStanding / math.max(sum.horseAlive, 1),
			HORSE_NEAR,
			100 * sum.horseByWard / math.max(sum.horseAlive, 1),
			sum.horseCharges / n
		)
	)
	local why = {}
	for _, m in matches do
		for k, v in m.horseWhy or {} do
			why[k] = (why[k] or 0) + v
		end
		for k, v in m.horseNew or {} do
			why["new:" .. k] = (why["new:" .. k] or 0) + v
		end
	end
	local text = {}
	for k, v in why do
		table.insert(text, string.format("%s %.2f", k, v / hm))
	end
	table.sort(text)
	print(
		string.format(
			"  horse move orders by what for: %s; standing within 150 studs of its partner %.0f%% of the time",
			table.concat(text, ", "),
			100 * sum.horseByWard150 / math.max(sum.horseAlive, 1)
		)
	)
end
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
print(
	string.format(
		"foot charges %.1f a match (%.2f a minute); shared fire: of foot volleys with a partner also firing, %.0f%% at the partner's target (%.0f such volleys a match)",
		sum.footCharges / n,
		60 * sum.footCharges / sum.seconds,
		100 * sum.sameTarget / math.max(sum.pairVolleys, 1),
		sum.pairVolleys / n
	)
)
do
	-- Light infantry and the horse's job (Jeremy Dec 23).
	local function per(role: string): (number, number, number)
		local mins = (sum["roleSec:" .. role] or 0) / 60
		return (sum["kills:" .. role] or 0) / math.max(mins, 1e-9),
			(sum["losses:" .. role] or 0) / math.max(mins, 1e-9),
			mins
	end
	local lk, ll, lmins = per("Light")
	local nk, nl = per("Line")
	local hk, hl = per("Cavalry")
	print(
		string.format(
			"light: a regiment a minute kills %.2f, loses %.2f (line %.2f, %.2f; horse %.2f, %.2f); light alive %.0f regiment-minutes a match; %.1f light moves back a match",
			lk,
			ll,
			nk,
			nl,
			hk,
			hl,
			lmins / n,
			sum.lightBack / n
		)
	)
	local all = 0
	for _, arm in { "musket", "rifle", "horse" } do
		all += sum["byArm:" .. arm] or 0
	end
	all = math.max(all, 1)
	print(
		string.format(
			"men killed by arm: musket %.0f%%, rifle %.0f%%, horse %.0f%%",
			100 * (sum["byArm:musket"] or 0) / all,
			100 * (sum["byArm:rifle"] or 0) / all,
			100 * (sum["byArm:horse"] or 0) / all
		)
	)
	local hm = math.max(sum.horseAlive, 1) / 60
	print(
		string.format(
			"horse charges %.1f a match, %.2f move orders a horse a minute; at light %.1f a match (%.0f%% of horse charges): light broken %.1f, held %.1f, escaped %.1f; ended on a square %.1f a match (%.0f%%); impacts %.1f",
			sum.hcAll / n,
			sum.horseMoves / hm,
			sum.hcLight / n,
			100 * sum.hcLight / math.max(sum.hcAll, 1),
			sum.hcLightBroken / n,
			sum.hcLightHeld / n,
			sum.hcLightEscaped / n,
			sum.hcSquare / n,
			100 * sum.hcSquare / math.max(sum.hcAll, 1),
			sum.hcImpact / n
		)
	)
end
