--!strict
--[[
	ProgressionService (bible 11.1, docs/lobby-panels.md "Gold", "Login reward", "Leaderboard"):
	- Kills: every battle tick it feeds Lobby/KillTally with each regiment's kills and who commands it
	  (the Player attribute RegimentId), so a player is credited only with what his regiment killed
	  while he commanded it.
	- Battle pay: the round loop calls ProgressionService.matchEnded(results) once when a battle is
	  over. Each player who commanded a regiment in it is paid (Lobby/Pay) through EconomyService, his
	  kills are added to his profile (all time and this week), his profile is written, the kills boards
	  are told (LeaderboardService.submit), and he gets a BattlePay message with his lines. Paying is
	  idempotent per battle: calling it twice pays once.
	- A share: what he commanded of the battle, less any idle time (idle). Under two minutes pays nothing.
	  A private server pays half and never writes to the kills boards. Nor does a profile that isn't saved.
	- Campaign battles: campaignEnded, from CampaignService: the record, and pay by CampaignRules.
	- Experience: the regiment type he commanded gains it with the pay (Lobby/Experience). PlaceStar
	  puts an earned star on a skill, in camp only; MatchService reads starsOf when a battle is built.
	- Login reward: ClaimReward (once per UTC day, Lobby/Calendar), granted here.
	- Test tools (Studio or Config/Economy TEST_TOOLS): LobbyTest "gold" adds 10,000, "day" moves the
	  player's calendar one day on (in memory only).

	matchEnded(results):
		results = {
			winner = 0 | 1 | 2,                -- 0 a draw
			reason = string?, mode = string?, seconds = number?, -- for the result screen (BattlePay.result)
			battleKey = string?,               -- optional unique id; default: one per battle state
			players = { { player, userId, side, kills } }?, -- MatchService's list: who fought on
			                                   -- which side (used when the tally missed him)
		}
	Kills come from the tally (while he commanded), not from players[].kills.
	Returns { [Player] = { gold, kills, lines, xp, unit, result } } for the result screen (also sent as BattlePay).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

ReplicatedStorage:WaitForChild("Shared", 10)
local BattleEnd = require(ReplicatedStorage.Shared.Lobby.BattleEnd)
local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local CampaignRules = require(ReplicatedStorage.Shared.Campaign.CampaignRules)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Experience = require(ReplicatedStorage.Shared.Lobby.Experience)
local KillTally = require(ReplicatedStorage.Shared.Lobby.KillTally)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Ranks = require(ReplicatedStorage.Shared.Lobby.Ranks)
local Roll = require(ReplicatedStorage.Shared.Lobby.Roll)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local ProgressionService = {}

local services: { [string]: any } = {}
local tally = KillTally.new()
local tallyState: any = nil -- the battle state the tally belongs to
local unitOf: { [number]: string } = {} -- user id -> the unit type he last commanded in it
local battleCount = 0
local paidKey: string? = nil

-- The tally of the battle on now (for the result screen or a check).
function ProgressionService.tally(): KillTally.Tally
	return tally
end

-- The player list's numbers (Lobby/Roll), once a second and at the end: each regiment's commander, unit, kills
-- and casualties while he had it.
local ROLL_EVERY = 10 -- ticks
local rollIds: { [number]: boolean } = {}
local rollOwner: { [number]: number } = {} -- who had each regiment at the last count (0: a bot)
-- final: the battle is over and everyone's regiment already taken from him; the last count's owners stand.
local function publishRoll(state: any, final: boolean?)
	local now: { [number]: boolean } = {}
	for _, r in state.regiments do
		local userId = 0
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("RegimentId") == r.id then
				userId = player.UserId
			end
		end
		if final then
			userId = rollOwner[r.id] or 0
		end
		rollOwner[r.id] = userId
		local key = if userId ~= 0 then userId else Roll.botKey(r.id)
		now[r.id] = true
		Workspace:SetAttribute(
			`Roll{r.id}`,
			Roll.write({ unit = r.role, kills = tally.kills[key] or 0, lost = tally.lost[key] or 0, userId = userId })
		)
	end
	for id in rollIds do
		if not now[id] then
			Workspace:SetAttribute(`Roll{id}`, nil)
		end
	end
	rollIds = now
end

-- His rank (Lobby/Ranks) and the experience it comes from, on the Player for everyone's list and name plates.
local function publishRank(player: Player, data: any)
	local xp = Ranks.total(data.regiments)
	player:SetAttribute("OfficerXp", xp)
	player:SetAttribute("OfficerRank", Ranks.of(xp))
end

local function onTick(state: any)
	if state ~= tallyState then
		tallyState = state
		tally = KillTally.new()
		unitOf = {}
		battleCount += 1
		publishRoll(state)
	end
	if state.deploying then
		return -- Deploy only marches; it isn't part of the battle's length
	end
	local ownerOf: { [number]: number } = {}
	for _, r in state.regiments do
		local player = services.OrderService.ownerOf(r.id) -- (every regiment of his: a campaign battle gives him several)
		local owner = if player then player.UserId else nil
		if owner then
			ownerOf[r.id] = owner
			unitOf[owner] = r.role
		else
			ownerOf[r.id] = Roll.botKey(r.id) -- (the player list counts the bots' too)
		end
	end
	KillTally.step(tally, state.regiments, ownerOf, state)
	if state.tick % ROLL_EVERY == 0 then
		publishRoll(state)
	end
end

-- He did nothing for this long and lost his regiment to a bot (MatchService): it isn't commanding.
function ProgressionService.idle(player: Player, seconds: number)
	KillTally.discount(tally, player.UserId, seconds)
end

-- Someone's own private server (a reserved server has no owner).
local function private(): boolean
	return game.PrivateServerId ~= "" and game.PrivateServerOwnerId ~= 0
end

function ProgressionService.matchEnded(results: { [string]: any }?): { [Player]: { [string]: any } }
	local r: { [string]: any } = results or {}
	local key = if type(r.battleKey) == "string" then r.battleKey else `{services.DataService.jobId()}:{battleCount}`
	local out: { [Player]: { [string]: any } } = {}
	if paidKey == key then
		return out -- already paid
	end
	paidKey = key
	if tallyState then
		publishRoll(tallyState, true)
	end
	local winner = if type(r.winner) == "number" then r.winner else 0
	local now = os.time()
	local weekId = Calendar.weekId(now)
	local listed: { [number]: number } = {}
	if type(r.players) == "table" then
		for _, p in r.players do
			if type(p) == "table" and type(p.userId) == "number" and (p.side == 1 or p.side == 2) then
				listed[p.userId] = p.side
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		local side = tally.side[userId] or listed[userId]
		local data = services.DataService.get(player)
		if side and data then
			local kills = tally.kills[userId] or 0
			local result: BattleEnd.Result? = nil
			services.DataService.update(player, function(d: any)
				result = BattleEnd.settle(d, {
					key = key,
					now = now,
					weekId = weekId,
					today = services.DataService.today(player),
					share = KillTally.share(tally, userId),
					seconds = KillTally.seconds(tally, userId),
					kills = kills,
					killsBy = tally.by[userId],
					won = winner == side,
					draw = winner == 0,
					rate = if private() then Lobby.PAY.privateRate else 1,
					mode = r.mode,
					battleSeconds = r.seconds,
					reason = r.reason,
					lost = tally.lost[userId],
					bestVolley = tally.bestVolley[userId],
					pointsTaken = if r.mode == "TakeAndHold" then tally.points[userId] or 0 else nil,
					commanded = unitOf[userId],
				})
			end)
			local paid = result
			if paid == nil then
				continue -- this battle is already in his profile
			end
			local extra = 0
			for _, line in paid.lines do
				extra += if line.reason == "firstWin" then line.amount else 0
			end
			services.EconomyService.grant(player, paid.gold - extra, "battle_pay") -- (0: grants nothing)
			services.EconomyService.grant(player, extra, "first_win")
			services.TelemetryService.step(player, "Battle finished")
			local session = services.DataService.session(player)
			if session then
				task.spawn(services.DataService.saveNow, session)
			end
			local fresh = services.DataService.get(player)
			if fresh then
				publishRank(player, fresh)
			end
			-- Never from a session that isn't saved (his data didn't load): its count starts at 0 and would
			-- replace his real place on the board.
			if fresh and kills > 0 and session and not session.readOnly and not private() then
				task.spawn(services.LeaderboardService.submit, userId, fresh.kills.total, fresh.kills.week, weekId)
			end
			out[player] = paid :: any
			Remotes.event("BattlePay"):FireClient(player, paid)
		end
	end
	return out
end

-- A campaign battle is over (CampaignService): its result goes into his record and he is paid, all of it the
-- first time he wins it or for a loss, part of it for winning it again (CampaignRules.REPLAY_RATE). Its
-- kills pay but don't count for the kills boards. What he got, for the result card.
function ProgressionService.campaignEnded(
	player: Player,
	won: boolean,
	stars: number,
	campaignId: string,
	battleId: string
): { gold: number, xp: number, first: boolean, best: number }?
	local userId = player.UserId
	local now = os.time()
	local paid: BattleEnd.Result? = nil
	local first, best = false, 0
	services.DataService.update(player, function(d: any)
		local record, new, rate = CampaignRules.record(d.campaigns, campaignId, battleId, won, stars)
		d.campaigns = record
		first, best = new, record[campaignId][battleId].stars
		paid = BattleEnd.settle(d, {
			key = `{services.DataService.jobId()}:{battleCount}`,
			now = now,
			weekId = Calendar.weekId(now),
			today = services.DataService.today(player),
			share = KillTally.share(tally, userId),
			seconds = KillTally.seconds(tally, userId),
			kills = tally.kills[userId] or 0,
			killsBy = tally.by[userId],
			won = won,
			rate = rate,
			mode = "Campaign",
			commanded = unitOf[userId],
			offBoards = true,
		})
	end)
	local result = paid
	if result == nil then
		return nil
	end
	services.EconomyService.grant(player, result.gold, "campaign_pay")
	services.TelemetryService.step(player, "Battle finished")
	local session = services.DataService.session(player)
	if session then
		task.spawn(services.DataService.saveNow, session)
		publishRank(player, session.data)
	end
	return { gold = result.gold, xp = result.xp, first = first, best = best }
end

-- The stars of a player's regiment, skill by skill, for the battle being built (Sim/Stats tiers).
function ProgressionService.starsOf(player: Player, unit: string): { [string]: number }?
	local data = services.DataService.get(player)
	return if data then table.clone(data.regiments[unit].stars) else nil
end

local function placeStar(player: Player, unit: any, stat: any)
	if not LobbyRequests.allow(player, "star") then
		return
	end
	local why: string? = services.DataService.refusal(player)
	if why then
		LobbyRequests.reply(player, "star", false, why)
		return
	elseif not Catalog.isUnit(unit) then
		why = "unit"
	elseif not services.ShopService.unitOpen(player, unit) then
		why = "unitLocked"
	elseif not services.ShopService.inCamp(player) then
		why = "battle"
	end
	if why then
		LobbyRequests.reply(player, "star", false, why)
		return
	end
	local ok, reason = false, nil :: string?
	services.DataService.update(player, function(d: any)
		ok, reason = Experience.place(d.regiments[unit], unit, stat)
	end)
	LobbyRequests.reply(player, "star", ok, reason, stat)
end

local function claim(player: Player)
	if not LobbyRequests.allow(player, "claim") then
		return
	end
	local data = services.DataService.get(player)
	local wait_ = services.DataService.refusal(player)
	if data == nil or wait_ then
		LobbyRequests.reply(player, "claim", false, wait_ or "loading")
		return
	end
	local today = services.DataService.today(player)
	local function owns(id: string): boolean
		return LookRules.owns(data.owned, id)
	end
	-- Worked out first, then written in one update: nothing is granted unless the calendar moves.
	local cal = { day = data.calendar.day, lastClaim = data.calendar.lastClaim }
	local reward, why = Calendar.claim(cal, today, owns)
	if reward == nil then
		LobbyRequests.reply(player, "claim", false, why)
		return
	end
	local got = reward :: Calendar.Reward
	services.DataService.update(player, function(d: any)
		d.calendar.day, d.calendar.lastClaim = cal.day, cal.lastClaim
		if got.item then
			d.owned[got.item] = true
		end
	end)
	if got.gold > 0 then
		services.EconomyService.grant(player, got.gold, "login_reward")
	end
	LobbyRequests.reply(player, "claim", true, nil, { day = got.day, gold = got.gold, item = got.item })
end

local function test(player: Player, what: any)
	if not LobbyRequests.allow(player, "test") then
		return
	end
	if not services.DataService.testTools() or services.DataService.get(player) == nil then
		LobbyRequests.reply(player, "test", false, "test")
		return
	end
	if what == "gold" then
		services.EconomyService.grant(player, Lobby.TEST_GOLD, "test_tools")
		LobbyRequests.reply(player, "test", true, nil, "gold")
	elseif what == "xp" then
		services.DataService.update(player, function(d: any)
			d.regiments[d.unit].xp += Lobby.TEST_XP
			publishRank(player, d)
		end)
		LobbyRequests.reply(player, "test", true, nil, "xp")
	elseif what == "day" then
		services.DataService.addTestDay(player)
		services.DataService.push(player)
		LobbyRequests.reply(player, "test", true, nil, "day")
	end
end

function ProgressionService.init(s: { [string]: any })
	services = s
end

function ProgressionService.start()
	services.BattleService.onTick(onTick)
	services.DataService.onLoaded(publishRank)
	Remotes.event("ClaimReward").OnServerEvent:Connect(claim)
	Remotes.event("PlaceStar").OnServerEvent:Connect(placeStar)
	Remotes.event("LobbyTest").OnServerEvent:Connect(test)
end

return ProgressionService
