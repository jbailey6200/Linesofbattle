--!strict
--[[
	Odds (docs/ai-decision-tree.md, Step 1): how bold an AI pair is. Odds = our power / their power,
	counting every regiment within Balance.ai.odds.radius (260) of the pair. Pure Luau.

	A regiment's power = men alive x skill x command x state:
	- worth: r.stats.worth, under 1 for the levies of a regiment grown by Size stars.
	- skill: 1 + tierStep x (average stat tier - 1), from r.stats.tiers (Config/StatTiers' tiers,
	  not their multipliers); tier 5 counts x1.4.
	- command: x person (1.2) if a person commands it (state.isHuman(id), set from
	  OrderService.isOwned); x streak (1.4) instead while that person is on a streak: kills over
	  streakRatio x losses AND at least streakMin kills in the last streakSeconds (the tally).
	- state: stamina under blownBelow x blown (0.6); in Column or marching x column (0.7); in Square
	  x square (0.5) when `against` has foot (or `against` is not given); horse x horse (1.5) unless
	  every foot in `against` is in square (with no `against`, always).
	Foot means Line and Light; guns are neither foot nor horse.

	The tally: kills made and men lost per regiment, in 12 buckets each streakSeconds / 12 long,
	recorded where every hit lands (Battle's applyHits -> Odds.record). Odds.recent sums them.
]]

local RegimentSim = require("./RegimentSim")
local SimTypes = require("./SimTypes")

type Regiment = SimTypes.Regiment
type BattleState = SimTypes.BattleState

export type Band = "Ahead" | "Even" | "Behind" | "Swamped"

local Odds = {}

local BUCKETS = 12

local function rules(state: BattleState): any
	return state.balance.ai.odds
end

local function window(state: BattleState): number
	local o = (state.balance :: any).ai
	o = o and o.odds
	return ((o and o.streakSeconds) or 120) / BUCKETS
end

local function isFoot(r: Regiment): boolean
	return r.role == "Line" or r.role == "Light"
end

local function fights(r: Regiment): boolean
	return r.strength > 0 and r.goneAt == nil and r.moraleState ~= "Broken" and r.moraleState ~= "Spent"
end

local function add(tally: SimTypes.Tally, list: { number }, stamp: number, n: number)
	local i = stamp % BUCKETS + 1
	if tally.stamp[i] ~= stamp then
		tally.stamp[i] = stamp
		tally.kills[i] = 0
		tally.losses[i] = 0
	end
	list[i] += n
end

-- `kills` men of `target` fell to `attacker` just now.
function Odds.record(state: BattleState, attacker: Regiment, target: Regiment, kills: number)
	if kills <= 0 then
		return
	end
	local stamp = math.floor(state.time / window(state))
	local a, t = attacker.tally, target.tally
	if a then
		add(a, a.kills, stamp, kills)
	end
	if t then
		add(t, t.losses, stamp, kills)
	end
end

-- Kills made and men lost in the last streakSeconds (to the bucket).
function Odds.recent(r: Regiment, state: BattleState): (number, number)
	local tally = r.tally
	if tally == nil then
		return 0, 0
	end
	local now = math.floor(state.time / window(state))
	local kills, losses = 0, 0
	for i = 1, BUCKETS do
		local stamp = tally.stamp[i]
		if stamp and stamp > now - BUCKETS then
			kills += tally.kills[i]
			losses += tally.losses[i]
		end
	end
	return kills, losses
end

local function averageTier(r: Regiment): number
	local tiers = r.stats and r.stats.tiers
	local sum, n = 0, 0
	if tiers then
		for _, tier in tiers do
			sum += tier
			n += 1
		end
	end
	return if n > 0 then sum / n else 1
end

function Odds.power(r: Regiment, state: BattleState, against: { Regiment }?): number
	local o = rules(state)
	local p = r.strength * (r.stats and r.stats.worth or 1) * (1 + o.tierStep * (averageTier(r) - 1))
	local isHuman = state.isHuman
	if isHuman and isHuman(r.id) then
		local kills, losses = Odds.recent(r, state)
		p *= if kills >= o.streakMin and kills > o.streakRatio * losses then o.streak else o.person
	end
	if r.stamina < o.blownBelow then
		p *= o.blown
	end
	if r.formation == "Column" or r.marching then
		p *= o.column
	end
	local foot, footOpen = against == nil, against == nil
	if against then
		for _, e in against do
			if isFoot(e) then
				foot = true
				if e.formation ~= "Square" then
					footOpen = true
				end
			end
		end
		if not foot then
			footOpen = true -- no foot to square against the horse
		end
	end
	if r.formation == "Square" and foot then
		p *= o.square
	end
	if r.role == "Cavalry" and footOpen then
		p *= o.horse
	end
	return p
end

-- The band against these limits (Balance.ai.odds' ahead, even and behind).
local function bandWith(ratio: number, o: any): Band
	if ratio >= o.ahead then
		return "Ahead"
	elseif ratio >= o.even then
		return "Even"
	elseif ratio >= o.behind then
		return "Behind"
	end
	return "Swamped"
end

-- Ahead >= 1.5, Even 0.75..1.5, Behind 0.5..0.75, Swamped under 0.5. The limits come from
-- state.balance.ai.odds when a state is given; without one, the same values as Balance ships.
local SHIPPED = table.freeze({ ahead = 1.5, even = 0.75, behind = 0.5 })
function Odds.band(ratio: number, state: BattleState?): Band
	return bandWith(ratio, if state then rules(state) else SHIPPED)
end

-- ratio, band, our power, their power round `members` (of side `side`).
function Odds.compute(
	state: BattleState,
	members: { Regiment },
	side: number,
	radius: number?
): (number, Band, number, number)
	local o = rules(state)
	local reach = radius or o.radius
	local centres: { { x: number, z: number } } = {}
	for _, m in members do
		local cx, cz = RegimentSim.center(m)
		table.insert(centres, { x = cx, z = cz })
	end
	local ours: { Regiment }, theirs: { Regiment } = {}, {}
	for _, r in state.regiments do
		if fights(r) then
			local near = table.find(members, r) ~= nil
			if not near then
				local rx, rz = RegimentSim.center(r)
				for _, c in centres do
					if RegimentSim.distance(rx, rz, c.x, c.z) <= reach then
						near = true
						break
					end
				end
			end
			if near then
				table.insert(if r.side == side then ours else theirs, r)
			end
		end
	end
	local our, their = 0, 0
	for _, r in ours do
		our += Odds.power(r, state, theirs)
	end
	for _, r in theirs do
		their += Odds.power(r, state, ours)
	end
	if their <= 0 then
		return math.huge, "Ahead", our, their
	end
	local ratio = our / their
	return ratio, bandWith(ratio, o), our, their
end

return Odds
