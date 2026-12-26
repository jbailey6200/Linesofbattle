--!strict
--[[
	CampaignService (Config/Campaigns, Campaign/Scenario; docs/campaigns.md): campaign battles.

	The Campaign remote, from a player in camp: ("start", campaignId, battleId). Checked: he commands
	nothing, the battle is built and he may play it (Campaign/CampaignRules: battle 1 is free; while there
	is no pass to buy, winning a battle opens the next; a tester has every built one: DataService.isTester,
	Economy.TESTER_FREE). On a public server that is all: he may go while the others fight.
	- In Studio, and on a server reserved for a campaign, it is played right here: the camp's loop
	  pauses (MatchService.campaign), the battle's map is built (MapService.use), the battle starts
	  with the scenario's own config (BattleService.startBattle's override) and he commands its player
	  regiments. A battle he shares with somebody is in the way ("busy"); one only bots are still
	  fighting ends for it. In plain Studio nobody can travel between servers, so this is how it is tested.
	- On a live public server it would pause everyone's camp, so it reserves a server of this place
	  and sends him there with the battle in his teleport data; that server plays it when he arrives
	  (and checks him again: teleport data comes from the client). Alone, with no camp.
	The end (Scenario.outcome, every tick): the battle holds still, his Player attribute CampaignResult
	says how it went (JSON: campaign, battle, won, reason, stars, lines), and RESULTS_SECONDS later he is
	back in camp (on a reserved server: back to a public one). From the result he can go at once ("leave"),
	or start this battle again or the next ("start"). Leaving the battle loses it.
	Scenes (Config/CampaignScenes): the fight holds still while his opening plays (Workspace
	CampaignScene = "opening"), until his client says "ready", or the scene's time is long over. Playing
	the same battle again skips it. The ending plays before the result card and adds to its time.
	While it runs: Workspace CampaignEndsAt (server time it is won, or this stage of it ends),
	CampaignName, CampaignGoal, CampaignTimer, CampaignWave (Campaign/Waves), CampaignRefit, CampaignBattle; and
	CampaignFallen, CampaignFallenUntil while the enemy holds a crossing that must be taken back.
	His own regiments carry his line infantry's weapons and stars, and wear its look.
	The result is saved (Lobby/Profile campaigns: won, and the best stars) and paid (ProgressionService.
	campaignEnded) as the battle ends, before the ending scene. Leaving it is neither.
	Not yet: a pass, co-op.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local CampaignBattle = require(ReplicatedStorage.Shared.Campaign.CampaignBattle)
local CampaignScenes = require(ReplicatedStorage.Shared.Config.CampaignScenes)
local CampaignRules = require(ReplicatedStorage.Shared.Campaign.CampaignRules)
local Campaigns = require(ReplicatedStorage.Shared.Config.Campaigns)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Scenario = require(ReplicatedStorage.Shared.Campaign.Scenario)
local Waves = require(ReplicatedStorage.Shared.Campaign.Waves)
local LobbyMode = require(game:GetService("ServerScriptService").Server.Util.LobbyMode)

local CampaignService = {}

CampaignService.RESULTS_SECONDS = 20
CampaignService.RATE = 2 -- seconds between a player's requests
local SETTLE = 5 -- ticks before the battle holds for its opening: the regiments are on every screen by then
local PATIENCE = 8 -- seconds more than the opening takes that the battle waits for the player's word

local services: { [string]: any } = {}
local last: { [Player]: number } = {}

type Run = {
	player: Player,
	campaignId: string,
	battleId: string,
	def: any,
	ctx: Scenario.Ctx?,
	over: boolean,
	opening: boolean?, -- the battle waits for the opening scene
	stage: number?, -- the stage last published
	waves: { Waves.Wave },
	wave: number, -- the attack last published
	left: boolean?, -- back in camp already
}
local run: Run? = nil

-- A server Roblox reserved (TeleportService:ReserveServer), not a player's private server.
local function reserved(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
end

-- Is it played in this server (Studio, a reserved server), or does he go to one of his own?
local function playsHere(): boolean
	return RunService:IsStudio() or reserved()
end

local function refuse(player: Player, why: string)
	Remotes.event("Campaign"):FireClient(player, "refused", why)
end

-- The stage the battle is in: its goal and when it ends (once a stage).
local function publishStage(r: Run, time: number)
	local stage, index = Scenario.stage(r.def, time)
	if r.stage ~= index then
		r.stage = index
		Workspace:SetAttribute("CampaignEndsAt", Workspace:GetServerTimeNow() + stage.till - time)
		Workspace:SetAttribute("CampaignGoal", stage.goal)
		Workspace:SetAttribute("CampaignTimer", stage.timer)
	end
end

-- The attack that has just set out, and where to.
local function publishWave(r: Run, time: number)
	local index = Waves.index(r.waves, time)
	if index ~= r.wave then
		r.wave = index
		Workspace:SetAttribute("CampaignWave", Waves.write(r.waves, index))
	end
end

-- The crossing he must take back, and the server time by which.
local function publishFallen(ctx: Scenario.Ctx, state: any)
	local node, left = Scenario.fallen(ctx, state)
	local name = if node then node.name else nil
	if Workspace:GetAttribute("CampaignFallen") ~= name then
		Workspace:SetAttribute("CampaignFallenUntil", if name then Workspace:GetServerTimeNow() + left else nil)
		Workspace:SetAttribute("CampaignFallen", name)
	end
end

-- May he play this battle at all; why not if not.
local function allowed(player: Player, campaignId: any, battleId: any): (any?, string?)
	if type(campaignId) ~= "string" or type(battleId) ~= "string" then
		return nil, "unknown"
	end
	local campaign = Campaigns.get(campaignId)
	local def, index = Campaigns.battle(campaignId, battleId)
	if campaign == nil or def == nil or index == nil then
		return nil, "unknown"
	end
	local ok, why = CampaignRules.open(
		campaign,
		index,
		services.DataService.isTester(player),
		(services.DataService.get(player) or {} :: any).campaigns
	)
	if not ok then
		return nil, why
	end
	return def, nil
end

-- ... and now.
local function check(player: Player, campaignId: any, battleId: any): (any?, string?)
	local def, why = allowed(player, campaignId, battleId)
	if def == nil then
		return nil, why
	end
	if services.OrderService.regimentOf(player) ~= nil then
		return nil, "inBattle"
	end
	if not LobbyMode.on() or run ~= nil or (playsHere() and not services.MatchService.campaignRoom()) then
		return nil, "busy"
	end
	return def, nil
end

-- Back to camp, whatever happened: the battle gone, its attributes cleared, the camp's loop running.
-- stays: he plays another one here at once (a reserved server doesn't send him back first).
local function leave(r: Run, stays: boolean?)
	if r.left then
		return
	end
	r.left = true
	local player = r.player
	if player.Parent then
		player:SetAttribute("CampaignResult", nil)
		services.OrderService.command(player, nil)
	end
	services.BattleService.stopBattle()
	for name, value in CampaignBattle.leftovers(r.def) do
		Workspace:SetAttribute(name, if value == false then nil else value)
	end
	services.MatchService.campaign(false)
	run = nil
	if reserved() and player.Parent and not stays then
		local ok, err = pcall(function()
			local options = Instance.new("TeleportOptions")
			options.ForcePublicServer = true
			TeleportService:TeleportAsync(game.PlaceId, { player }, options)
		end)
		if not ok then
			warn(`[CampaignService] teleport back failed: {err}`) -- (he is in this server's camp)
		end
	end
end

local function finish(r: Run, won: boolean, reason: string, stars: number, lines: { boolean }, place: string?)
	if r.over then
		return
	end
	r.over = true
	services.BattleService.setRunning(false)
	local left = reason == "left"
	local first = false
	services.TelemetryService.custom(
		r.player,
		"Campaign ended",
		{ r.battleId, if left then "left" elseif won then "won" else "lost", tostring(stars) }
	)
	if r.player.Parent then
		-- Saved now, not when the card closes: he may leave the game on it.
		local got = if left
			then nil
			else services.ProgressionService.campaignEnded(r.player, won, stars, r.campaignId, r.battleId)
		first = got ~= nil and got.first
		r.player:SetAttribute(
			"CampaignResult",
			HttpService:JSONEncode({
				campaign = r.campaignId,
				battle = r.battleId,
				won = won,
				reason = reason,
				stars = stars,
				lines = lines,
				place = place,
				lost = if r.ctx and r.ctx.state then r.ctx.state.lost[1] else nil,
				gold = if got then got.gold else nil,
				xp = if got then got.xp else nil,
				best = if got then got.best else nil,
				first = first, -- (his first win of it: its letter comes, if it has one)
			})
		)
	end
	-- (He left it himself: back to camp almost at once.)
	local key = CampaignScenes.key(r.campaignId, r.battleId)
	local ending = CampaignScenes.ending(key, won, reason, lines[2] ~= true)
	local seconds = CampaignService.RESULTS_SECONDS
		+ CampaignScenes.seconds(ending)
		+ CampaignScenes.letterSeconds(key, first)
	task.delay(if left then 3 else seconds, leave, r, false)
end

-- The opening is over: the battle goes on, its clock from now.
local function ready(r: Run)
	if not r.opening or r.over or run ~= r then
		return
	end
	r.opening = false
	Workspace:SetAttribute("CampaignScene", nil)
	services.MatchService.campaign(true, r.def.seconds)
	r.stage = nil -- (published again, with its new end)
	publishStage(r, (r.ctx :: any).state.time)
	services.BattleService.setRunning(true)
end

-- Builds the ground and starts the battle; false if he left the server meanwhile.
local function begin(r: Run): boolean
	local def, player = r.def, r.player
	services.MapService.use(def.map) -- (yields while the ground is built)
	if not player.Parent then
		return false
	end
	Workspace:SetAttribute("MatchMap", def.map)
	for name, value in CampaignBattle.bare(def) do
		Workspace:SetAttribute(name, value)
	end
	local arms, armTiers = services.ShopService.armsFor(player, "Line")
	local mine = { arms = arms, armTiers = armTiers, stars = services.ProgressionService.starsOf(player, "Line") }
	local override, slot = CampaignBattle.override(def, services.OrderService.isOwned, mine)
	services.BattleService.startBattle({}, os.time(), override)
	local state = services.BattleService.current()
	local ctx = slot.ctx :: Scenario.Ctx
	state.tickets[2] = Scenario.ENEMY_TICKETS
	state.deploying = false
	ctx.state = state
	r.ctx = ctx
	services.OrderService.brigade(player, CampaignBattle.playerRegiments(def))
	services.MatchService.campaign(true, def.seconds) -- its clock, from now
	Workspace:SetAttribute("CampaignName", def.name)
	Workspace:SetAttribute("CampaignRefit", def.refit)
	local key = CampaignScenes.key(r.campaignId, r.battleId)
	Workspace:SetAttribute("CampaignBattle", key)
	local names: { [number]: string } = {}
	for _, n in Scenario.map(def).NODES :: { any } do
		names[n.id] = n.name
	end
	r.waves = Waves.list(def, names)
	publishStage(r, 0)
	local scenes = CampaignScenes.get(key)
	if r.opening and scenes and #scenes.opening > 0 then
		services.ReplicationService.whole() -- (every man, on the reliable channel, before it holds)
		Workspace:SetAttribute("CampaignScene", "opening")
		task.delay(CampaignScenes.seconds(scenes.opening) + PATIENCE, ready, r)
	else
		r.opening = false
	end
	services.BattleService.setRunning(true)
	services.TelemetryService.marchedOut(player, "Line", "Campaign")
	services.TelemetryService.custom(player, "Campaign started", { r.battleId })
	return true
end

-- Plays the battle in this server, for him.
local function play(player: Player, campaignId: string, battleId: string, def: any, again: boolean)
	if not services.MatchService.campaign(true, def.seconds) then
		refuse(player, "busy")
		return
	end
	local r: Run = {
		player = player,
		campaignId = campaignId,
		battleId = battleId,
		def = def,
		ctx = nil,
		over = false,
		opening = not again,
		waves = {},
		wave = 0,
	}
	run = r
	player:SetAttribute("CampaignResult", nil)
	local ok, started = pcall(begin, r)
	if not ok then
		warn(`[CampaignService] {battleId} didn't start: {started}`)
	end
	if not ok or not started then
		r.over = true
		leave(r)
		if player.Parent then
			refuse(player, "failed")
		end
	end
end

local function start(player: Player, campaignId: any, battleId: any)
	-- From the result card: again, or the next one.
	local before = run
	local again = false
	if before and before.over and before.player == player and allowed(player, campaignId, battleId) then
		again = before.campaignId == campaignId and before.battleId == battleId
		leave(before, true)
	end
	local def, why = check(player, campaignId, battleId)
	if def == nil then
		refuse(player, why or "unknown")
		return
	end
	if playsHere() then
		play(player, campaignId, battleId, def, again)
		return
	end
	-- A server of its own (live): reserve one and send him with the battle.
	local ok, err = pcall(function()
		local options = Instance.new("TeleportOptions")
		options.ReservedServerId = HttpService:GenerateGUID(false) -- (a new id opens a new server)
		options:SetTeleportData({ campaign = campaignId, battle = battleId })
		TeleportService:TeleportAsync(game.PlaceId, { player }, options)
	end)
	if not ok then
		warn(`[CampaignService] teleport failed: {err}`)
		refuse(player, "teleport")
	end
end

function CampaignService.current(): Run?
	return run
end

function CampaignService.init(s: { [string]: any })
	services = s
end

function CampaignService.start()
	Remotes.event("Campaign").OnServerEvent:Connect(function(player: Player, action: any, a: any, b: any)
		if action == "ready" then -- (at most one counts, and only while the battle waits for it)
			if run and run.player == player then
				ready(run)
			end
			return
		end
		local t = os.clock()
		if t - (last[player] or -math.huge) < CampaignService.RATE then
			return
		end
		last[player] = t
		if action == "start" then
			task.spawn(start, player, a, b)
		elseif action == "leave" and run and run.over and run.player == player then
			leave(run) -- his result card closed: no need to wait for it
		end
	end)
	services.BattleService.onTick(function(state: any)
		local r = run
		if r == nil or r.over or r.ctx == nil or r.ctx.state ~= state then
			return
		end
		-- He left the battle (or the server): it is lost.
		if not r.player.Parent or services.OrderService.regimentOf(r.player) == nil then
			finish(r, false, "left", 0, { false, false, false })
			return
		end
		if r.opening and state.tick >= SETTLE then
			services.BattleService.setRunning(false)
			return
		end
		if state.tick % 5 == 0 then
			publishStage(r, state.time)
			publishWave(r, state.time)
			publishFallen(r.ctx :: Scenario.Ctx, state)
		end
		local o = Scenario.outcome(r.ctx :: Scenario.Ctx, state)
		if o then
			finish(r, o.won, o.reason, o.stars, o.starLines, o.place)
		end
	end)
	-- The way there failed after it was asked for (full, blocked, no network): he is still in camp.
	TeleportService.TeleportInitFailed:Connect(function(player: Player)
		refuse(player, "teleport")
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		last[player] = nil
	end)
	-- A server reserved for a campaign: the battle in the arriving player's teleport data.
	if reserved() then
		local function arrived(player: Player)
			local data = player:GetJoinData().TeleportData
			if type(data) ~= "table" then
				return
			end
			-- Wait for the camp to be up (MatchService starts last), and to know whether he is a tester.
			local deadline = os.clock() + 30
			while
				(services.MatchService.getState() ~= "Camp" or not services.DataService.testerKnown(player))
				and os.clock() < deadline
			do
				task.wait(0.5)
			end
			last[player] = os.clock()
			start(player, (data :: any).campaign, (data :: any).battle)
		end
		Players.PlayerAdded:Connect(function(player: Player)
			task.spawn(arrived, player)
		end)
		for _, player in Players:GetPlayers() do
			task.spawn(arrived, player)
		end
	end
end

return CampaignService
