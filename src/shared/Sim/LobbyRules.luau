--!strict
--[[
	LobbyRules (docs/lobby-design.md, step 1): the field camp's server loop and who goes where. Pure,
	so Lune tests it; MatchService and LobbyService run it.

	Camp (60 s; the first 10 s show the last result; with nobody on the server it waits) → march
	out: everyone in camp gets a regiment, balanced by players a side → Battle (Take and Hold, up to
	25:00) → everyone back to camp, the next countdown starts. No Deploy, no Ready.
	- Always 5 regiments a side; bots play every one no player commands. At most 4 players a side.
	- Play (in camp during a battle): the side with fewer players, a fresh regiment at that side's
	  camp in place of a bot. Not in the last 2 minutes of the clock.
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

-- The bot a player takes over on this side: the lowest id no player commands, or nil.
function LobbyRules.botFor(regiments: { any }, side: number, isHuman: (number) -> boolean): number?
	local best: number? = nil
	for _, r in regiments do
		if r.side == side and not isHuman(r.id) and (best == nil or r.id < best) then
			best = r.id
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
	rules: Rules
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
	local side = LobbyRules.sideFor(LobbyRules.humans(regiments, isHuman), rules)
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
	March out: each player (in this order) gets a regiment, on the side with fewer players, the
	lowest-id bot there. Players past 4 a side (more than 8 on the server) stay in camp. Returns
	player -> regiment id.
]]
function LobbyRules.marchOut<T>(players: { T }, regiments: { any }, rules: Rules): { [T]: number }
	local taken: { [number]: boolean } = {}
	local function isHuman(id: number): boolean
		return taken[id] == true
	end
	local out: { [T]: number } = {}
	for _, p in players do
		local side = LobbyRules.sideFor(LobbyRules.humans(regiments, isHuman), rules)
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

-- ── The vote ─────────────────────────────────────────────────────────────────────────────────

export type Choice = { id: number, mode: string, map: string }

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
