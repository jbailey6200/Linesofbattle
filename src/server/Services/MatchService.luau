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
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local MatchRules = require(ReplicatedStorage.Shared.Sim.MatchRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Respawn = require(ReplicatedStorage.Shared.Sim.Respawn)
local RegimentSizes = require(ReplicatedStorage.Shared.Config.RegimentSizes)
local HoldMode = require(game:GetService("ServerScriptService").Server.Util.HoldMode)
local UnitTestMode = require(game:GetService("ServerScriptService").Server.Util.UnitTestMode)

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
	services.ProgressionService.matchEnded({ winner = o.winner })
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
	if game:GetService("RunService"):IsStudio() and type(battleSeconds) == "number" then
		MatchService.setTimers(timers.deploy, battleSeconds, timers.results)
	end
	HoldMode.listen(services)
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
				elseif Workspace:GetAttribute(key) == nil then
					Workspace:SetAttribute(key, now() + back - state.time)
				end
			end
		end
		if matchState == "Battle" and outcome == nil and not UnitTestMode.on() then
			local o = MatchRules.outcome(state, watch)
			if o then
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
