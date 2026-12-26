--!strict
--[[
	MatchService (bible 10.1, 10.4): the server's match loop. Started last.
	M1 (no camp, no slots table yet): Deploy → Battle → Results → Deploy, forever.
	- Deploy (45 s): a new prototype battle is set up with the Sim in deploy mode: players can march
	  their regiment to a start spot on their own side (OrderRules), but nobody fires, fights or is
	  moved by the AI. A player's Ready (the Ready remote, 1 per s) counts; once every player is
	  ready the battle starts after 3 s.
	- Battle: the tick runs; MatchRules says when it is over (tickets, a side routed for 10 s, 15:00).
	  Take and Hold (Util/HoldMode) ends on points or at 25:00 and publishes its score and banners.
	- The unit testing ground (Util/UnitTestMode) has none of this: Battle from the start, no clock,
	  no end; its panel starts and resets the regiments.
	- Results (20 s): the battle is held still while clients show who won and the losses.
	The state goes to clients as Workspace attributes (they replicate, and late joiners get them):
	MatchState, MatchEndsAt (server time), MatchRound, and at Results MatchWinner (0 draw, 1, 2),
	MatchReason, MatchLosses1, MatchLosses2, MatchSeconds.

	The field camp (Take and Hold, LobbyMode; docs/lobby-design.md) runs its own loop instead,
	Sim/LobbyRules: Camp (60 s, the vote, the last result for its first 10 s; it waits while the
	server is empty) → march out (everyone in camp gets a regiment, balanced) → Battle (5 v 5 with
	SimpleBots, up to 25:00) → everyone back to camp. MatchState is "Camp" or "Battle"; also
	MatchWaiting, MatchResultsUntil, MatchMode and MatchMap (the vote's winner), VoteOpen and
	Vote<id> (the counts). At the end each player who fought gets BattleKills and BattleSide, and
	ProgressionService.matchEnded(results) is called if it exists (results: winner, reason, mode,
	seconds, players = { { player, userId, side, kills } }).
	Also there: "march now" (WantsMarch, MarchVotes, MarchNeeded: when everyone in camp wants to, 5 s are
	left), the warning to a player with a panel open (MarchSoon), friends on one side (SocialService),
	and idle players (Lobby/Idle): after a minute of nothing a bot gets the regiment, and he is in camp.
	Player attribute Side: 1 or 2 while he commands a regiment.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BattleMode = require(ReplicatedStorage.Shared.Sim.BattleMode)
local MatchRules = require(ReplicatedStorage.Shared.Sim.MatchRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Respawn = require(ReplicatedStorage.Shared.Sim.Respawn)
local RegimentSizes = require(ReplicatedStorage.Shared.Config.RegimentSizes)
local HoldMode = require(game:GetService("ServerScriptService").Server.Util.HoldMode)
local UnitTestMode = require(game:GetService("ServerScriptService").Server.Util.UnitTestMode)
local LobbyMode = require(game:GetService("ServerScriptService").Server.Util.LobbyMode)
local Lobby = require(ReplicatedStorage.Shared.Config.Lobby)
local LobbyRules = require(ReplicatedStorage.Shared.Sim.LobbyRules)
local Map = require(ReplicatedStorage.Shared.Maps.Current)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Idle = require(ReplicatedStorage.Shared.Lobby.Idle)
local LobbyRequests = require(game:GetService("ServerScriptService").Server.Util.LobbyRequests)

local MatchService = {}

local READY_LEAD = 3 -- seconds from "everyone ready" to the first tick

local services: { [string]: any } = {}
local matchState: MatchRules.MatchState = "Deploy"
local endsAt = 0
local round = 0
local ready: { [Player]: boolean } = {}
local lastReady: { [Player]: number } = {}
local outcome: MatchRules.Outcome? = nil
-- Round lengths; tests shorten them (setTimers), the bible's "debug setting" (10.3).
local timers = {
	deploy = MatchRules.DEPLOY_SECONDS,
	battle = HoldMode.battleSeconds() or MatchRules.BATTLE_SECONDS,
	results = MatchRules.RESULTS_SECONDS,
}
local timersSet = false -- a check shortened them: every mode then runs timers.battle
local watch = MatchRules.newWatch()

function MatchService.getState(): MatchRules.MatchState
	return matchState
end

local function publish()
	Workspace:SetAttribute("MatchState", matchState)
	Workspace:SetAttribute("MatchEndsAt", endsAt)
	Workspace:SetAttribute("MatchRound", round)
end

local function now(): number
	return Workspace:GetServerTimeNow()
end

local regimentSize = RegimentSizes.DEFAULT -- the battle's infantry size, both sides (Jeremy Dec 21)
local lastSize: { [Player]: number } = {}
-- The test scene's quick stat tier per side (Jeremy Dec 22): every stat at that tier.
local tiers = { 1, 1 }
local lastTier: { [Player]: number } = {}
-- One human in the server: Deploy waits for him to press Ready (Dec 22: 10 s was too short to pick
-- a size and tiers); it starts a short lead after. A second player joining puts the normal clock on.
local SOLO_WAIT = 3600

-- ── The field camp's loop (LobbyMode) ────────────────────────────────────────────────────────

local lobbyRules: any = table.clone(Lobby :: any) -- Studio checks may shorten campSeconds
local loop: LobbyRules.Loop? = nil
local votes: { [Player]: number } = {}
local busy: { [Player]: boolean } = {} -- a panel open at the march out: he stays in camp
local battleKills: { [Player]: number } = {}
local battleSide: { [Player]: number } = {}
local sideNow: { [number]: number } = {} -- by user id: the side he fought on in the battle now on
local wants: { [Player]: boolean } = {} -- pressed "march now"
local idle: { [Player]: Idle.Watch } = {}
local touches: { [Player]: number } = {} -- his spyglass and where-to-come-back choices, as signs of life
local seenKills: { [number]: number } = {}
local voteOpen = false
local rng = Random.new()

local RESULT_KEYS = { "MatchWinner", "MatchReason", "MatchLosses1", "MatchLosses2", "MatchSeconds" }

-- The loop's state, for LobbyService (Play, the vote) and checks.
function MatchService.lobby(): LobbyRules.Loop?
	return loop
end

function MatchService.lobbyRules(): any
	return lobbyRules
end

local offers: { LobbyRules.Choice } = {} -- what this camp votes on
local function draw(n: number): number
	return rng:NextInteger(1, n)
end
-- A new camp: three choices drawn afresh.
local function newOffer()
	offers = LobbyRules.offer(Lobby.choices :: any, Lobby.offers, Workspace:GetAttribute("MatchMap") :: any, draw)
	-- Studio checks only: these choices instead ("3,5,9").
	local dev = Workspace:GetAttribute("DevVoteOffer")
	if RunService:IsStudio() and type(dev) == "string" then
		offers = {}
		for _, c in Lobby.choices :: any do
			if table.find(string.split(dev, ","), tostring(c.id)) then
				table.insert(offers, c)
			end
		end
	end
	local ids = {}
	for _, c in offers do
		table.insert(ids, tostring(c.id))
	end
	Workspace:SetAttribute("VoteOffer", table.concat(ids, ","))
end

local function publishLobby()
	local l = loop :: LobbyRules.Loop
	Workspace:SetAttribute("MatchWaiting", l.waiting)
	Workspace:SetAttribute("MatchResultsUntil", l.resultsUntil)
	Workspace:SetAttribute("VoteOpen", voteOpen)
	for id, n in LobbyRules.tally(votes, offers) do
		Workspace:SetAttribute(`Vote{id}`, n)
	end
	publish()
end

-- A campaign battle (CampaignService) in this server: the camp's clock and vote stop, MatchState is
-- Battle and MatchMode "Campaign", and the camp's own end of battle, idle and kill checks leave it
-- alone. On again while it is on: its clock starts now (the map was being built). Off: back to camp
-- with a fresh countdown. A battle nobody is in any more ends for it (those who fought in it are paid).
-- False if the camp isn't running or somebody is in a battle.
local campaignOn = false
local marching = false -- the march out has begun (it waits for the map): no campaign may start under it
local endForCampaign: () -> () = function() end -- ends a battle nobody is in (below)
local decided: any = nil -- the vote's winner, from its close to the march out
function MatchService.campaign(on: boolean, seconds: number?): boolean
	local l = loop
	if l == nil then
		return false
	end
	if on then
		if campaignOn then
			endsAt = now() + (seconds or 0)
			publish()
			return true
		end
		endForCampaign()
		if matchState ~= "Camp" or marching then
			return false
		end
		campaignOn = true
		voteOpen = false
		decided = nil
		table.clear(votes)
		table.clear(wants)
		for _, p in Players:GetPlayers() do
			p:SetAttribute("WantsMarch", nil)
			p:SetAttribute("MarchSoon", nil)
			p:SetAttribute("Vote", nil)
			p:SetAttribute("BattleKills", nil)
			p:SetAttribute("BattleSide", nil)
		end
		Workspace:SetAttribute("MarchVotes", nil)
		Workspace:SetAttribute("MarchNeeded", nil)
		for _, key in RESULT_KEYS do
			Workspace:SetAttribute(key, nil) -- (or camp would show the last battle's result again after it)
		end
		Workspace:SetAttribute("MatchMode", "Campaign")
		matchState = "Battle"
		endsAt = now() + (seconds or 0)
	else
		if not campaignOn then
			return false
		end
		campaignOn = false
		LobbyRules.battleOver(l, now(), lobbyRules)
		Workspace:SetAttribute("MatchMode", nil)
		matchState = "Camp"
		newOffer()
		endsAt = l.endsAt
	end
	publishLobby()
	return true
end

function MatchService.inCampaign(): boolean
	return campaignOn
end

-- A vote (LobbyService checked the request's rate and shape). True if it counts.
function MatchService.vote(player: Player, choice: any): boolean
	local l = loop
	if l == nil then
		return false
	end
	if LobbyRules.vote(votes, player, choice, offers, voteOpen) then
		player:SetAttribute("Vote", choice)
		publishLobby()
		return true
	end
	return false
end

-- A player in camp with a panel open (shop, designer) when the countdown ends stays in camp.
function MatchService.setBusy(player: Player, on: boolean)
	busy[player] = if on then true else nil
end

-- A player has a regiment of this type on this side now (march out, Play): his kills count from here.
function MatchService.joined(player: Player, side: number, unit: string)
	battleSide[player] = side
	sideNow[player.UserId] = side
	battleKills[player] = battleKills[player] or 0
	idle[player] = nil
	player:SetAttribute("IdleAt", nil)
	services.ShopService.marchedOut(player, unit)
	services.TelemetryService.marchedOut(player, unit, Workspace:GetAttribute("MatchMode") or "")
end

-- The side he has fought on in the battle now on, if any (also when he left the server and came back).
function MatchService.sideOf(player: Player): number?
	return sideNow[player.UserId]
end

-- He wants to march now, or no longer. True if it counts (in camp, before the march out).
function MatchService.march(player: Player, on: boolean): boolean
	if loop == nil or matchState ~= "Camp" then
		return false
	end
	wants[player] = if on then true else nil
	player:SetAttribute("WantsMarch", wants[player])
	return true
end

-- In camp, four times a second: who wants to march, and a word to those with a panel open. True if the
-- countdown dropped.
local function campStep(l: LobbyRules.Loop): boolean
	local players = Players:GetPlayers()
	local votesNow, needed = LobbyRules.marchVotes(players, wants)
	Workspace:SetAttribute("MarchVotes", votesNow)
	Workspace:SetAttribute("MarchNeeded", needed)
	local dropped = LobbyRules.marchNow(l, now(), votesNow, needed, lobbyRules)
	local soon = LobbyRules.marchSoon(l, now(), lobbyRules.warnSeconds)
	for _, p in players do
		p:SetAttribute("MarchSoon", if soon and busy[p] then true else nil)
	end
	return dropped
end

-- Twice a second in a battle: a player who has done nothing for a minute gives his regiment to a bot.
local function idleStep(state: any)
	if RunService:IsStudio() and Workspace:GetAttribute("DevNoIdle") == true then
		return -- Studio checks only: watch a battle for as long as you like
	end
	for _, r in state.regiments do
		local p = services.OrderService.ownerOf(r.id)
		if p then
			local officer = services.OfficerService.officerOf(p)
			local at = if officer then officer.root.Position else nil
			local seen: Idle.Seen = {
				orders = (touches[p] or 0) + (p:GetAttribute("OrdersAccepted") or 0) + (p:GetAttribute(
					"OrdersRejected"
				) or 0) + (p:GetAttribute("OrdersDropped") or 0),
				x = at and at.X,
				z = at and at.Z,
				down = r.goneAt ~= nil or officer == nil, -- nothing he could do
			}
			local w = idle[p] or Idle.new(state.time, seen)
			idle[p] = w
			local quiet = Idle.step(w, state.time, seen)
			local left = Economy.IDLE.seconds - quiet
			if left <= 0 then
				idle[p] = nil
				p:SetAttribute("IdleAt", nil)
				services.ProgressionService.idle(p, quiet)
				services.OrderService.command(p, nil)
				LobbyRequests.reply(p, "camp", false, "idle")
				services.TelemetryService.custom(p, "Idle")
			elseif left > Economy.IDLE.warnSeconds then
				p:SetAttribute("IdleAt", nil)
			elseif p:GetAttribute("IdleAt") == nil then
				p:SetAttribute("IdleAt", now() + left)
			end
		end
	end
end

-- The Player attribute Side follows the regiment he commands.
local function publishSide(player: Player)
	local id = player:GetAttribute("RegimentId")
	local side: number? = nil
	if type(id) == "number" then
		side = if id % 2 == 1 then 1 else 2 -- (every roster's rule)
		local state = services.BattleService.current()
		for _, r in if state then state.regiments else {} do
			if r.id == id then
				side = r.side
			end
		end
	else
		idle[player] = nil
		player:SetAttribute("IdleAt", nil)
	end
	player:SetAttribute("Side", side)
end

-- Kills made by each player's regiment while he commands it (twice a second, and at the end).
local function creditKills(state: any)
	local tally = state.kills or {}
	for _, r in state.regiments do
		local k = tally[r.id] or 0
		local d = k - (seenKills[r.id] or 0)
		if d > 0 then
			seenKills[r.id] = k
			local owner = services.OrderService.ownerOf(r.id)
			if owner then
				battleKills[owner] = (battleKills[owner] or 0) + d
			end
		end
	end
end

local function decide(): any
	return LobbyRules.winner(votes, offers, draw)
end

local function marchOut()
	local l = loop :: LobbyRules.Loop
	local choice = decided or decide()
	decided = nil
	services.MapService.use(choice.map) -- built already, unless everyone marched at once
	for p, id in votes do
		for _, c in Lobby.choices :: any do
			if c.id == id then
				services.TelemetryService.custom(p, "Mode voted", { c.mode })
			end
		end
	end
	table.clear(votes)
	table.clear(wants)
	table.clear(sideNow)
	voteOpen = false
	Workspace:SetAttribute("MarchVotes", nil)
	Workspace:SetAttribute("MarchNeeded", nil)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("WantsMarch", nil)
		p:SetAttribute("MarchSoon", nil)
		p:SetAttribute("Vote", nil)
		p:SetAttribute("BattleKills", nil)
		p:SetAttribute("BattleSide", nil)
	end
	Workspace:SetAttribute("MatchMode", choice.mode)
	Workspace:SetAttribute("MatchMap", choice.map)
	if choice.mode == "Standard" then
		-- No banners in Standard: every pole bare (the clients hang what Node<id> says).
		for _, n in Map.NODES or {} do
			Workspace:SetAttribute(`Node{n.id}`, "0,0,0,0,0,0")
		end
	end
	round += 1
	for _, key in RESULT_KEYS do
		Workspace:SetAttribute(key, nil)
	end
	table.clear(battleKills)
	table.clear(battleSide)
	table.clear(seenKills)
	outcome = nil
	watch = MatchRules.newWatch()
	local battleSeconds = if timersSet then timers.battle else BattleMode.seconds(choice.mode, timers.battle)
	watch.battleSeconds = battleSeconds
	-- Who goes where is settled first, so each player's regiment is built as his own unit type.
	local going = {}
	for _, p in Players:GetPlayers() do
		if not busy[p] then
			table.insert(going, p)
		else
			LobbyRequests.reply(p, "camp", false, "busy") -- he had a panel open: he can press Play
		end
	end
	local seats = {}
	for k = 1, lobbyRules.regimentsPerSide do
		for side = 1, 2 do
			table.insert(seats, { id = (k - 1) * 2 + side, side = side })
		end
	end
	local roles, stars, arms = {}, {}, {}
	local places = LobbyRules.marchOut(going, seats, lobbyRules, services.SocialService.linked)
	for p, id in places do
		local unit = services.ShopService.unitOf(p)
		roles[id] = unit
		stars[id] = services.ProgressionService and services.ProgressionService.starsOf(p, unit)
		local carried, tiers_ = services.ShopService.armsFor(p, unit)
		arms[id] = if carried then { arms = carried, tiers = tiers_ or {} } else nil
	end
	HoldMode.lobbyRoles, HoldMode.lobbyTiers, HoldMode.lobbyArms = roles, stars, arms
	services.BattleService.startPrototype(os.time() + round, regimentSize, tiers)
	HoldMode.lobbyRoles, HoldMode.lobbyTiers, HoldMode.lobbyArms = nil, nil, nil
	local state = services.BattleService.current()
	state.deploying = false
	watch.startTime = state.time
	services.BattleService.setRunning(true)
	matchState = "Battle"
	LobbyRules.marchedOut(l, now(), battleSeconds)
	endsAt = l.endsAt
	for p, id in places do
		services.OrderService.command(p, id)
		MatchService.joined(p, if id % 2 == 1 then 1 else 2, roles[id]) -- (seats: odd ids are side 1)
	end
	publishLobby()
end

-- atOnce: not from the battle's own tick, so it can be cleared away now.
local function endBattle(o: MatchRules.Outcome, state: any, atOnce: boolean?)
	local l = loop :: LobbyRules.Loop
	outcome = o
	services.BattleService.setRunning(false)
	creditKills(state)
	local losses = MatchRules.losses(state)
	Workspace:SetAttribute("MatchWinner", o.winner)
	Workspace:SetAttribute("MatchReason", o.reason)
	Workspace:SetAttribute("MatchLosses1", losses[1])
	Workspace:SetAttribute("MatchLosses2", losses[2])
	Workspace:SetAttribute("MatchSeconds", math.round(state.time - watch.startTime))
	local results = {
		winner = o.winner,
		reason = o.reason,
		mode = Workspace:GetAttribute("MatchMode"),
		seconds = math.round(state.time - watch.startTime),
		round = round,
		players = {} :: { any },
	}
	for _, p in Players:GetPlayers() do
		local side = battleSide[p]
		if side then
			local k = battleKills[p] or 0
			p:SetAttribute("BattleKills", k)
			p:SetAttribute("BattleSide", side)
			table.insert(results.players, { player = p, userId = p.UserId, side = side, kills = k })
		end
		services.OrderService.command(p, nil) -- back to camp
		p:SetAttribute("IdleAt", nil)
	end
	table.clear(idle)
	LobbyRules.battleOver(l, now(), lobbyRules)
	matchState = "Camp"
	newOffer()
	endsAt = l.endsAt
	publishLobby()
	local progression = services.ProgressionService
	if progression and type(progression.matchEnded) == "function" then
		task.spawn(function()
			local ok, err = pcall(progression.matchEnded, results)
			if not ok then
				warn(`[MatchService] ProgressionService.matchEnded failed: {err}`)
			end
		end)
	end
	if atOnce then
		services.BattleService.stopBattle()
	else
		-- Not inside the tick that ended it: BattleService is still stepping this state.
		task.defer(services.BattleService.stopBattle)
	end
end

-- A battle only bots are fighting any more (everyone in it has gone back to camp).
local function botsOnly(): boolean
	local state = services.BattleService.current()
	if matchState ~= "Battle" or campaignOn or outcome ~= nil or marching or state == nil then
		return false
	end
	for _, r in state.regiments do
		if services.OrderService.ownerOf(r.id) then
			return false
		end
	end
	return true
end

-- May a campaign battle start in this server now: in camp, or over a battle nobody is in.
function MatchService.campaignRoom(): boolean
	return loop ~= nil and not campaignOn and not marching and (matchState == "Camp" or botsOnly())
end

endForCampaign = function()
	if botsOnly() then
		endBattle({ winner = 0, reason = "abandoned" } :: any, services.BattleService.current(), true)
	end
end

local function startLobby()
	local seconds = Workspace:GetAttribute("DevCampSeconds")
	if RunService:IsStudio() and type(seconds) == "number" and seconds > 0 then
		lobbyRules.campSeconds = seconds -- Studio checks only: a shorter countdown
	end
	loop = LobbyRules.new(now(), lobbyRules)
	local l = loop :: LobbyRules.Loop
	matchState = "Camp"
	endsAt = l.endsAt
	Workspace:SetAttribute("MatchMode", nil)
	newOffer()
	publishLobby()
	Players.PlayerRemoving:Connect(function(player: Player)
		votes[player] = nil
		busy[player] = nil
		wants[player] = nil
		idle[player] = nil
		touches[player] = nil
		battleKills[player] = nil
		battleSide[player] = nil
		if voteOpen then
			publishLobby()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			if matchState == "Camp" then
				local dropped = campStep(l)
				local ev = LobbyRules.step(l, now(), #Players:GetPlayers(), lobbyRules)
				local open = LobbyRules.voteOpen(l, now(), lobbyRules.voteClosesAt)
				if ev == "marchOut" then
					marching = true
					marchOut()
					marching = false
				elseif ev == "changed" or dropped or open ~= voteOpen then
					if voteOpen and not open and l.endsAt > now() then
						-- The vote is closed: its map is built while the last seconds run.
						decided = decide()
						task.spawn(services.MapService.use, decided.map)
					end
					voteOpen = open
					endsAt = l.endsAt
					publishLobby()
				end
			end
		end
	end)
end

local function enterDeploy()
	round += 1
	matchState = "Deploy"
	local deploy = timers.deploy
	if #Players:GetPlayers() <= 1 then
		deploy = SOLO_WAIT
	end
	endsAt = now() + deploy
	table.clear(ready)
	outcome = nil
	watch = MatchRules.newWatch()
	watch.battleSeconds = timers.battle
	for _, key in { "MatchWinner", "MatchReason", "MatchLosses1", "MatchLosses2", "MatchSeconds" } do
		Workspace:SetAttribute(key, nil)
	end
	Workspace:SetAttribute("RegimentSize", regimentSize)
	Workspace:SetAttribute("Tier1", tiers[1])
	Workspace:SetAttribute("Tier2", tiers[2])
	services.BattleService.startPrototype(os.time() + round, regimentSize, tiers)
	services.BattleService.current().deploying = true
	services.BattleService.setRunning(true)
	publish()
end

local function enterBattle()
	matchState = "Battle"
	endsAt = now() + timers.battle
	local state = services.BattleService.current()
	state.deploying = false
	watch.startTime = state.time
	publish()
end

local function enterResults(o: MatchRules.Outcome, state: any)
	matchState = "Results"
	endsAt = now() + timers.results
	services.BattleService.setRunning(false)
	local losses = MatchRules.losses(state)
	Workspace:SetAttribute("MatchWinner", o.winner)
	Workspace:SetAttribute("MatchReason", o.reason)
	Workspace:SetAttribute("MatchLosses1", losses[1])
	Workspace:SetAttribute("MatchLosses2", losses[2])
	Workspace:SetAttribute("MatchSeconds", math.round(state.time - watch.startTime))
	publish()
	-- Battle pay, kills and the kills boards (docs/lobby-panels.md "Gold"): once per battle.
	services.ProgressionService.matchEnded({
		winner = o.winner,
		reason = o.reason,
		mode = if HoldMode.on() then "TakeAndHold" else "Standard",
		seconds = math.round(state.time - watch.startTime),
	})
end

-- Every player ready: start in 3 s (clients are told the new start time).
local function checkReady()
	if matchState ~= "Deploy" then
		return
	end
	local players = Players:GetPlayers()
	if #players == 0 then
		return
	end
	for _, p in players do
		if not ready[p] then
			return
		end
	end
	local startAt = now() + READY_LEAD
	if startAt < endsAt then
		endsAt = startAt
		publish()
	end
end

-- Shorter rounds for Studio checks (they take effect from the next round, or now in Deploy).
function MatchService.setTimers(deploy: number, battle: number, results: number)
	timers = { deploy = deploy, battle = battle, results = results }
	timersSet = true
	watch.battleSeconds = battle
	if matchState == "Deploy" then
		endsAt = math.min(endsAt, now() + deploy)
		publish()
	end
end

function MatchService.round(): number
	return round
end

function MatchService.init(s: { [string]: any })
	services = s
end

function MatchService.start()
	-- Studio checks only: workspace DevBattleSeconds = n shortens the battle clock (to reach Results).
	local battleSeconds = Workspace:GetAttribute("DevBattleSeconds")
	if RunService:IsStudio() and type(battleSeconds) == "number" then
		MatchService.setTimers(timers.deploy, battleSeconds, timers.results)
	end
	HoldMode.listen(services)
	for _, name in { "Spyglass", "RespawnAt" } do
		Remotes.event(name :: any).OnServerEvent:Connect(function(player: Player)
			touches[player] = (touches[player] or 0) + 1
		end)
	end
	local function follow(player: Player)
		player:GetAttributeChangedSignal("RegimentId"):Connect(function()
			publishSide(player)
		end)
		publishSide(player)
	end
	Players.PlayerAdded:Connect(follow)
	for _, player in Players:GetPlayers() do
		follow(player)
	end
	Remotes.event("Ready").OnServerEvent:Connect(function(player: Player)
		local t = os.clock()
		if t - (lastReady[player] or -math.huge) < 1 then
			return
		end
		lastReady[player] = t
		if matchState == "Deploy" then
			ready[player] = true
			player:SetAttribute("Ready", true)
			checkReady()
		end
	end)
	-- A player alone picks the regiment size on the Deploy screen: the scene restarts at that size.
	Remotes.event("RegimentSize").OnServerEvent:Connect(function(player: Player, size: any)
		local t = os.clock()
		if t - (lastSize[player] or -math.huge) < 1 then
			return
		end
		lastSize[player] = t
		if matchState ~= "Deploy" or #Players:GetPlayers() > 1 or not RegimentSizes.valid(size) then
			return
		end
		if size ~= regimentSize then
			regimentSize = size
			enterDeploy()
		end
	end)
	-- ... and each side's stat tier, 1 (new) to 5 (maxed): the scene restarts with it.
	Remotes.event("RegimentTier").OnServerEvent:Connect(function(player: Player, side: any, tier: any)
		local t = os.clock()
		if t - (lastTier[player] or -math.huge) < 0.3 then
			return
		end
		lastTier[player] = t
		if matchState ~= "Deploy" or #Players:GetPlayers() > 1 then
			return
		end
		if (side ~= 1 and side ~= 2) or type(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or tier > 5 then
			return
		end
		if tiers[side] ~= tier then
			tiers[side] = tier
			enterDeploy()
		end
	end)
	Players.PlayerAdded:Connect(function()
		-- Someone joined a solo Deploy that was waiting for Ready: the normal clock from now.
		if matchState == "Deploy" and #Players:GetPlayers() > 1 and endsAt - now() > timers.deploy then
			endsAt = now() + timers.deploy
			publish()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		ready[player] = nil
		lastReady[player] = nil
		lastSize[player] = nil
		lastTier[player] = nil
		checkReady()
	end)
	services.BattleService.onTick(function(state: any)
		if state.tick % 5 == 0 then
			-- Tickets for the HUD's top bar (twice a second).
			Workspace:SetAttribute("Tickets1", state.tickets[1])
			Workspace:SetAttribute("Tickets2", state.tickets[2])
			Workspace:SetAttribute("TicketsFull", state.ticketsFull)
			HoldMode.publish(state)
			-- When each wiped-out regiment is back (server time), for its player's banner.
			for _, r in state.regiments do
				local s = r.stakes
				local row = if s then string.format("%.1f,%.1f,%.3f,%.1f", s.x, s.z, s.facing, s.half) else nil
				if Workspace:GetAttribute(`Stakes{r.id}`) ~= row then
					Workspace:SetAttribute(`Stakes{r.id}`, row)
				end
				local work = r.staking
				local doing = if work then (if work.on then "on" else "off") else nil
				if Workspace:GetAttribute(`Staking{r.id}`) ~= doing then
					Workspace:SetAttribute(`Staking{r.id}`, doing)
				end
				local back = Respawn.backAt(state, r)
				local key = `RegimentBack{r.id}`
				if back == nil then
					Workspace:SetAttribute(key, nil)
				else
					local was = Workspace:GetAttribute(key)
					local at = now() + back - state.time
					if type(was) ~= "number" or math.abs(was - at) > 1 then
						Workspace:SetAttribute(key, at)
					end
				end
				-- Fresh men are joining it at its camp.
				Workspace:SetAttribute(`RegimentFresh{r.id}`, if r.refillAt then true else nil)
				-- It has sat whole in its camp too long: no spawn protection until it leaves (a deathmatch).
				Workspace:SetAttribute(`RegimentLapsed{r.id}`, r.lapsed)
			end
			local l = loop
			if l and matchState == "Battle" and outcome == nil and not campaignOn then
				local left = watch.battleSeconds - (state.time - watch.startTime)
				local real = LobbyRules.resync(endsAt, now(), left)
				if real ~= endsAt then
					endsAt, l.endsAt = real, real
					publish()
				end
			end
		end
		if LobbyMode.on() and matchState == "Battle" and outcome == nil and not campaignOn and state.tick % 5 == 0 then
			creditKills(state)
			idleStep(state)
		end
		if matchState == "Battle" and outcome == nil and not UnitTestMode.on() and not campaignOn then
			local o = MatchRules.outcome(state, watch)
			if o and LobbyMode.on() then
				endBattle(o, state)
			elseif o then
				outcome = o
				enterResults(o, state)
			end
		end
	end)
	if UnitTestMode.on() then
		-- The unit testing ground: one endless Battle with no clock; its panel starts and resets it.
		round = 1
		matchState = "Battle"
		endsAt = 0
		publish()
		UnitTestMode.start(services)
		return
	end
	if LobbyMode.on() then
		startLobby()
		return
	end
	enterDeploy()
	task.spawn(function()
		while true do
			task.wait(0.25)
			if now() >= endsAt then
				if matchState == "Deploy" then
					enterBattle()
				elseif matchState == "Results" then
					for _, p in Players:GetPlayers() do
						p:SetAttribute("Ready", nil)
					end
					enterDeploy()
				end
			end
		end
	end)
end

return MatchService
