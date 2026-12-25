--!strict
--[[
	LobbyRules (docs/lobby-design.md, step 1): the field camp's server loop and who goes where. Pure,
	so Lune tests it; MatchService and LobbyService run it.

	Camp (60 s; the first 10 s show the last result; with nobody on the server it waits) → march
	out: everyone in camp gets a regiment, balanced by players a side → Battle (Take and Hold, up to
	25:00) → everyone back to camp, the next countdown starts. No Deploy, no Ready.
	- Always 5 regiments a side; bots play every one no player commands. At most 4 players a side.
	- Friends (and players who joined together) march on the same side, as long as neither side has more
	  than 4 players or 2 more than the other.
	- When everyone in camp has asked to march now, the countdown drops to 5 s.
	- Play (in camp during a battle): back to the side he fought on, else his friends' side, else the one
	  with fewer players; a fresh regiment at that side's camp in place of a bot, a wiped-out one or
	  the weakest first. Not in the last 2 minutes of the clock.
	- Leave: back to camp; a bot takes over the regiment where it stands. Play in the same battle
	  opens again after the respawn time (playAgainAt).
]]

local LobbyRules = {}

export type State = "Camp" | "Battle"
export type Loop = {
	state: State,
	endsAt: number, -- server time: the countdown's end in Camp, the 25:00 limit in Battle
	resultsUntil: number, -- Camp: the last result shows until then (0: none)
	waiting: boolean, -- Camp with nobody on the server: the countdown waits
	round: number,
}
export type Rules = {
	campSeconds: number,
	resultsSeconds: number,
	lastPlaySeconds: number,
	regimentsPerSide: number,
	maxPerSide: number,
	maxLead: number?, -- players a side may have over the other for friends' sake (2)
	marchSeconds: number?, -- what is left of the countdown once everyone wants to march (5)
}
export type Spot = { x: number, z: number, facing: number }

function LobbyRules.new(now: number, rules: Rules): Loop
	return { state = "Camp", endsAt = now + rules.campSeconds, resultsUntil = 0, waiting = false, round = 0 }
end

--[[
	Four times a second. Returns "marchOut" when the countdown is over and someone is there to
	march; MatchService then starts the battle and calls marchedOut. In Camp with nobody on the
	server the countdown waits (endsAt keeps a full countdown ahead) and starts afresh when someone
	comes. Returns "changed" when what clients see changed (waiting began or ended).
]]
function LobbyRules.step(loop: Loop, now: number, players: number, rules: Rules): ("marchOut" | "changed")?
	if loop.state ~= "Camp" then
		return nil
	end
	if players <= 0 then
		loop.endsAt = now + rules.campSeconds
		if not loop.waiting then
			loop.waiting = true
			loop.resultsUntil = 0
			return "changed"
		end
		return nil
	end
	if loop.waiting then
		loop.waiting = false
		loop.endsAt = now + rules.campSeconds
		return "changed"
	end
	if now >= loop.endsAt then
		return "marchOut"
	end
	return nil
end

function LobbyRules.marchedOut(loop: Loop, now: number, battleSeconds: number)
	loop.state = "Battle"
	loop.round += 1
	loop.endsAt = now + battleSeconds
	loop.resultsUntil = 0
end

--[[
	The battle's end on the wall clock, `left` seconds of battle being left: `endsAt` as it was unless the two
	have drifted a second apart (BattleService drops time after a hitch, so the battle ran on past a clock at 0:00).
]]
function LobbyRules.resync(endsAt: number, now: number, left: number): number
	local real = now + math.max(left, 0)
	return if math.abs(real - endsAt) > 1 then real else endsAt
end

-- The battle is over: everyone back to camp, the result shows for 10 s of the 60 s countdown.
function LobbyRules.battleOver(loop: Loop, now: number, rules: Rules)
	loop.state = "Camp"
	loop.endsAt = now + rules.campSeconds
	loop.resultsUntil = now + rules.resultsSeconds
end

-- The side with fewer players (side 1 on a tie), or nil when both have maxPerSide.
function LobbyRules.sideFor(humans: { number }, rules: Rules): number?
	local a, b = humans[1] or 0, humans[2] or 0
	local room1, room2 = a < rules.maxPerSide, b < rules.maxPerSide
	if room1 and (a <= b or not room2) then
		return 1
	elseif room2 then
		return 2
	end
	return nil
end

-- The side a late joiner takes: the one he fought on in this battle, else the one with more of his
-- friends, when a player more there is allowed; else the side with fewer players (sideFor).
function LobbyRules.joinSide(humans: { number }, rules: Rules, last: number?, friends: { number }?): number?
	local function room(side: number): boolean
		local here, there = humans[side] or 0, humans[3 - side] or 0
		return here < rules.maxPerSide and here + 1 - there <= (rules.maxLead or 2)
	end
	if last and room(last) then
		return last
	end
	local f1, f2 = 0, 0
	if friends then
		f1, f2 = friends[1] or 0, friends[2] or 0
	end
	local with = if f1 > f2 then 1 elseif f2 > f1 then 2 else nil
	if with and room(with) then
		return with
	end
	return LobbyRules.sideFor(humans, rules)
end

-- How much of a regiment is left: 0 wiped out, 1 whole (or not in a battle yet).
local function left(r: any): number
	if r.goneAt ~= nil then
		return 0
	end
	return if r.strength and (r.startingStrength or 0) > 0 then r.strength / r.startingStrength else 1
end

-- The bot a player takes over on this side: a wiped-out one, else the one with the smallest part of its
-- men left, else the lowest id. nil: no bot there.
function LobbyRules.botFor(regiments: { any }, side: number, isHuman: (number) -> boolean): number?
	local best: number? = nil
	local bestLeft = math.huge
	for _, r in regiments do
		if r.side == side and not isHuman(r.id) then
			local part = left(r)
			if best == nil or part < bestLeft or (part == bestLeft and r.id < best :: number) then
				best, bestLeft = r.id, part
			end
		end
	end
	return best
end

-- Players a side among these regiments.
function LobbyRules.humans(regiments: { any }, isHuman: (number) -> boolean): { number }
	local out = { 0, 0 }
	for _, r in regiments do
		if isHuman(r.id) and out[r.side] then
			out[r.side] += 1
		end
	end
	return out
end

--[[
	Can a player in camp press Play now? Returns his side, or nil and why: "notBattle", "inBattle"
	(he already commands a regiment), "late" (the last 2 minutes), "full" (4 players on both sides,
	or no bot left on the side).
]]
function LobbyRules.canPlay(
	loop: Loop,
	now: number,
	regiments: { any },
	isHuman: (number) -> boolean,
	inBattle: boolean,
	rules: Rules,
	last: number?, -- the side he fought on in this battle
	friends: { number }? -- his friends on each side
): (number?, string?)
	if loop.state ~= "Battle" then
		return nil, "notBattle"
	end
	if inBattle then
		return nil, "inBattle"
	end
	if loop.endsAt - now <= rules.lastPlaySeconds then
		return nil, "late"
	end
	local side = LobbyRules.joinSide(LobbyRules.humans(regiments, isHuman), rules, last, friends)
	if side == nil or LobbyRules.botFor(regiments, side, isHuman) == nil then
		return nil, "full"
	end
	return side, nil
end

--[[
	Leaving a battle and pressing Play again must not be quicker than coming back from a wipe-out (it
	was an instant fresh regiment until Dec 24). Server time from which a player who left at leftAt
	may press Play again in the same battle; nil when he may at once (another battle, or never left).
]]
function LobbyRules.playAgainAt(leftAt: number?, leftRound: number?, round: number, seconds: number): number?
	return if leftAt and leftRound == round then leftAt + seconds else nil
end

-- Is Play offered at all right now (for the strip: the state and the clock only)?
function LobbyRules.playOpen(loop: Loop, now: number, rules: Rules): boolean
	return loop.state == "Battle" and loop.endsAt - now > rules.lastPlaySeconds
end

--[[
	Sides for the march out when some of the players are friends: linked(a, b). Every way of dealing them
	out is tried (8 players at most, so 256) within 4 a side and 2 more than the other, and the best
	taken: most players with a friend beside them, then most pairs together, then the most even, then
	the earliest players on side 1. Returns a side per player, or nil when nobody is linked.
]]
function LobbyRules.friendSides<T>(players: { T }, rules: Rules, linked: (T, T) -> boolean): { number }?
	local n = math.min(#players, rules.maxPerSide * 2)
	local pairs_: { { number } } = {}
	for i = 1, n do
		for j = i + 1, n do
			if linked(players[i], players[j]) then
				table.insert(pairs_, { i, j })
			end
		end
	end
	if #pairs_ == 0 then
		return nil
	end
	local best: { number }? = nil
	local bestScore = -math.huge
	for mask = 0, 2 ^ n - 1, 2 do -- (the first player is always on side 1)
		local sides, on2 = {}, 0
		for i = 1, n do
			local two = bit32.btest(mask, bit32.lshift(1, i - 1))
			sides[i] = if two then 2 else 1
			on2 += if two then 1 else 0
		end
		local lead = math.abs(n - 2 * on2)
		if math.max(on2, n - on2) <= rules.maxPerSide and lead <= (rules.maxLead or 2) then
			local together, beside = 0, {}
			for _, p in pairs_ do
				if sides[p[1]] == sides[p[2]] then
					together += 1
					beside[p[1]], beside[p[2]] = true, true
				end
			end
			local accompanied = 0
			for _ in beside do
				accompanied += 1
			end
			local score = accompanied * 1000 + together * 10 - lead
			if score > bestScore then
				best, bestScore = sides, score
			end
		end
	end
	return best
end

--[[
	March out: each player (in this order) gets a regiment, on the side with fewer players or beside
	his friends (linked, friendSides), the lowest-id bot there. Players past 4 a side (more than 8 on
	the server) stay in camp. Returns player -> regiment id.
]]
function LobbyRules.marchOut<T>(
	players: { T },
	regiments: { any },
	rules: Rules,
	linked: ((T, T) -> boolean)?
): { [T]: number }
	local sides = if linked then LobbyRules.friendSides(players, rules, linked) else nil
	local taken: { [number]: boolean } = {}
	local function isHuman(id: number): boolean
		return taken[id] == true
	end
	local out: { [T]: number } = {}
	for i, p in players do
		local side = if sides then sides[i] else LobbyRules.sideFor(LobbyRules.humans(regiments, isHuman), rules)
		local id = if side then LobbyRules.botFor(regiments, side, isHuman) else nil
		if id then
			taken[id] = true
			out[p] = id
		end
	end
	return out
end

--[[
	The battle's regiments: always regimentsPerSide a side, line infantry unless roles gives a
	player's own unit type for that id, at the map's start spots
	(starts[side][k]). Ids run 1, 3, 5... on side 1 and 2, 4, 6... on side 2.
]]
function LobbyRules.roster(
	starts: { { Spot } },
	strength: number,
	tiers: { number },
	rules: Rules,
	roles: { [number]: string }?,
	horseStrength: number?
): { any }
	local specs = {}
	for k = 1, rules.regimentsPerSide do
		for side = 1, 2 do
			local at = starts[side][k]
			local id = (k - 1) * 2 + side
			local role = roles and roles[id] or "Line" -- a player's own pick (Jeremy Dec 23), bots line
			table.insert(specs, {
				id = id,
				side = side,
				role = role,
				strength = if role == "Cavalry" then horseStrength or strength else strength,
				x = at.x,
				z = at.z,
				facing = at.facing,
				tier = tiers[side] or 1,
			})
		end
	end
	return specs
end

-- ── March now ──

-- How many of the players in camp want to march now, and of how many. Everyone (and at least one):
-- the countdown drops to marchSeconds.
function LobbyRules.marchVotes<T>(players: { T }, wants: { [T]: boolean }): (number, number)
	local n = 0
	for _, p in players do
		if wants[p] then
			n += 1
		end
	end
	return n, #players
end

-- True if the countdown changed.
function LobbyRules.marchNow(loop: Loop, now: number, votes: number, needed: number, rules: Rules): boolean
	local at = now + (rules.marchSeconds or 5)
	if loop.state ~= "Camp" or loop.waiting or needed < 1 or votes < needed or loop.endsAt <= at then
		return false
	end
	loop.endsAt = at
	return true
end

-- Should a player with a panel open be warned now (the last warnSeconds of the countdown)?
function LobbyRules.marchSoon(loop: Loop, now: number, warnSeconds: number): boolean
	return loop.state == "Camp" and not loop.waiting and loop.endsAt - now <= warnSeconds
end

-- ── The vote ─────────────────────────────────────────────────────────────────────────────────

export type Choice = { id: number, mode: string, map: string }

--[[
	What this camp may vote for: `count` of the choices, each on another map and none on `last` (the
	map just fought on) while there are others, with one Take and Hold at least. pick(n) gives 1..n.
]]
function LobbyRules.offer(choices: { Choice }, count: number, last: string?, pick: (n: number) -> number): { Choice }
	local maps: { string } = {}
	for _, c in choices do
		if c.map ~= last and not table.find(maps, c.map) then
			table.insert(maps, c.map)
		end
	end
	if #maps == 0 and last then
		maps = { last }
	end
	local out: { Choice } = {}
	local hold = false
	while #out < count and #maps > 0 do
		local map = table.remove(maps, math.clamp(pick(#maps), 1, #maps)) :: string
		local its: { Choice } = {}
		local mustHold = not hold and (#out == count - 1 or #maps == 0)
		for _, c in choices do
			if c.map == map and (not mustHold or c.mode == "TakeAndHold") then
				table.insert(its, c)
			end
		end
		local c = its[math.clamp(pick(#its), 1, #its)]
		if c then
			hold = hold or c.mode == "TakeAndHold"
			table.insert(out, c)
		end
	end
	return out
end

-- Is the vote open (Camp, more than voteClosesAt seconds left, someone there)?
function LobbyRules.voteOpen(loop: Loop, now: number, closesAt: number): boolean
	return loop.state == "Camp" and not loop.waiting and loop.endsAt - now > closesAt
end

-- A player's vote: a known choice's id while the vote is open. One each, changeable. True if taken.
function LobbyRules.vote<T>(votes: { [T]: number }, who: T, choice: any, choices: { Choice }, open: boolean): boolean
	if not open or type(choice) ~= "number" then
		return false
	end
	for _, c in choices do
		if c.id == choice then
			votes[who] = choice
			return true
		end
	end
	return false
end

-- Votes for each choice, by id (every choice there, 0 when none).
function LobbyRules.tally<T>(votes: { [T]: number }, choices: { Choice }): { [number]: number }
	local counts: { [number]: number } = {}
	for _, c in choices do
		counts[c.id] = 0
	end
	for _, id in votes do
		if counts[id] then
			counts[id] += 1
		end
	end
	return counts
end

-- The winner: most votes; a tie (or nobody voting) is drawn among the tied. pick(n) gives 1..n.
function LobbyRules.winner<T>(votes: { [T]: number }, choices: { Choice }, pick: (n: number) -> number): Choice
	local counts = LobbyRules.tally(votes, choices)
	local most = -1
	local tied: { Choice } = {}
	for _, c in choices do
		local n = counts[c.id]
		if n > most then
			most, tied = n, { c }
		elseif n == most then
			table.insert(tied, c)
		end
	end
	return tied[math.clamp(pick(#tied), 1, #tied)]
end

return LobbyRules
