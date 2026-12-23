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
	- Login reward: ClaimReward (once per UTC day, Lobby/Calendar), granted here.
	- Test tools (Studio or Config/Economy TEST_TOOLS): LobbyTest "gold" adds 10,000, "day" moves the
	  player's calendar one day on (in memory only).

	matchEnded(results):
		results = {
			winner = 0 | 1 | 2,                -- 0 a draw
			pointsHeld = { [1] = n, [2] = n }?, -- points each side holds at the end; default: read from
			                                    -- the battle state (Take and Hold nodes)
			battleKey = string?,               -- optional unique id; default: one per battle state
			players = { { player, userId, side, kills } }?, -- MatchService's list: who fought on
			                                   -- which side (used when the tally missed him)
		}
	Kills come from the tally (while he commanded), not from players[].kills.
	Returns { [Player] = { gold, kills, lines } } for the result screen (also sent as BattlePay).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local Objectives = require(ReplicatedStorage.Shared.Sim.Objectives)
local KillTally = require(ReplicatedStorage.Shared.Lobby.KillTally)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local LookRules = require(ReplicatedStorage.Shared.Looks.LookRules)
local Pay = require(ReplicatedStorage.Shared.Lobby.Pay)
local Profile = require(ReplicatedStorage.Shared.Lobby.Profile)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local ProgressionService = {}

local services: { [string]: any } = {}
local tally = KillTally.new()
local tallyState: any = nil -- the battle state the tally belongs to
local battleCount = 0
local paidKey: string? = nil

-- The tally of the battle on now (for the result screen or a check).
function ProgressionService.tally(): KillTally.Tally
	return tally
end

local function onTick(state: any)
	if state ~= tallyState then
		tallyState = state
		tally = KillTally.new()
		battleCount += 1
	end
	if state.deploying then
		return -- Deploy only marches; it isn't part of the battle's length
	end
	local ownerOf: { [number]: number } = {}
	for _, player in Players:GetPlayers() do
		local id = player:GetAttribute("RegimentId")
		if type(id) == "number" then
			ownerOf[id] = player.UserId
		end
	end
	KillTally.step(tally, state.regiments, ownerOf)
end

-- Points each side holds now (Take and Hold), from the battle state; {0, 0} without points.
function ProgressionService.pointsHeld(state: any): { number }
	local held: { number } = { 0, 0 }
	local hold = state and state.hold
	if hold then
		for _, n in hold.nodes do
			local side = Objectives.holder(n)
			if side == 1 or side == 2 then
				held[side] += 1
			end
		end
	end
	return held
end

function ProgressionService.matchEnded(results: { [string]: any }?): { [Player]: { [string]: any } }
	local r: { [string]: any } = results or {}
	local key = if type(r.battleKey) == "string" then r.battleKey else `{game.JobId}:{battleCount}`
	local out: { [Player]: { [string]: any } } = {}
	if paidKey == key then
		return out -- already paid
	end
	paidKey = key
	local winner = if type(r.winner) == "number" then r.winner else 0
	local held: any = if type(r.pointsHeld) == "table"
		then r.pointsHeld
		else ProgressionService.pointsHeld(services.BattleService.current())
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
		if side and data and data.battles[key] == nil then
			local kills = tally.kills[userId] or 0
			local lines = Pay.lines({
				share = KillTally.share(tally, userId),
				kills = kills,
				pointsHeld = if type(held[side]) == "number" then held[side] else 0,
				won = winner == side,
			})
			local gold = Pay.total(lines)
			services.DataService.update(player, function(d: any)
				d.battles[key] = now
				Profile.trim(d.battles, Lobby.SAVE.keepBattles)
				Profile.addKills(d, kills, weekId)
			end)
			if gold > 0 then
				services.EconomyService.grant(player, gold, "battle_pay")
			end
			local session = services.DataService.session(player)
			if session then
				task.spawn(services.DataService.saveNow, session)
			end
			local fresh = services.DataService.get(player)
			if fresh and kills > 0 then
				task.spawn(services.LeaderboardService.submit, userId, fresh.kills.total, fresh.kills.week, weekId)
			end
			out[player] = { gold = gold, kills = kills, lines = lines }
			Remotes.event("BattlePay"):FireClient(player, { gold = gold, kills = kills, lines = lines })
		end
	end
	return out
end

local function claim(player: Player)
	if not LobbyRequests.allow(player, "claim") then
		return
	end
	local data = services.DataService.get(player)
	if data == nil then
		LobbyRequests.reply(player, "claim", false, "loading")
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
	if not LobbyRequests.allow(player, "test") or not services.DataService.testTools() then
		return
	end
	if what == "gold" then
		services.EconomyService.grant(player, Lobby.TEST_GOLD, "test_tools")
		LobbyRequests.reply(player, "test", true, nil, "gold")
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
	Remotes.event("ClaimReward").OnServerEvent:Connect(claim)
	Remotes.event("LobbyTest").OnServerEvent:Connect(test)
end

return ProgressionService
