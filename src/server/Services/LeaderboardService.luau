--!strict
--[[
	LeaderboardService (docs/lobby-panels.md "Leaderboard"): the most-kills boards, this week (Monday
	UTC) and all time, over OrderedDataStores (Util/BoardCache). The top 50 of each are read every
	2 minutes and cached; the panel and the camp board get the top 10 and the player's own place, or
	his own count if he is outside the stored list.
	- submit(userId, total, week, weekId): ProgressionService calls it at the end of a battle (one write
	  per board per player per battle, well inside the budget).
	- FetchBoard (C→S, rate limited) answers with BoardView.
	- LeaderboardService.top(): the cached lists, for the camp's most-kills board (the other branch).
	With no DataStore access (DataService.usingMemory) the boards are empty; the player's own count
	still shows.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local BoardCache = require(ServerScriptService.Server.Util.BoardCache)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)

local LeaderboardService = {}

local services: { [string]: any } = {}
local cache: BoardCache.Cache? = nil
local names: { [number]: string } = {}

local function nameOf(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	if player then
		names[userId] = player.DisplayName
	end
	if names[userId] then
		return names[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	names[userId] = if ok and type(name) == "string" then name else "Soldier"
	return names[userId]
end

local function prefix(): string
	return if RunService:IsStudio() then "Dev_" else ""
end

local function ordered(name: string): any?
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore(prefix() .. name)
	end)
	return if ok then store else nil
end

function LeaderboardService.submit(userId: number, total: number, week: number, weekId: number)
	if cache then
		BoardCache.submit(cache, userId, total, week, weekId)
	end
end

-- The cached boards: { week = { rows }, allTime = { rows } } (rows: userId, name, kills; top 10).
function LeaderboardService.top(): { week: { BoardCache.Row }, allTime: { BoardCache.Row } }
	local c = cache
	if c == nil then
		return { week = {}, allTime = {} }
	end
	local v = BoardCache.view(c, 0, 0, 0)
	return { week = v.week.top, allTime = v.allTime.top }
end

local function fetch(player: Player)
	if not LobbyRequests.allow(player, "board") then
		return
	end
	local c = cache
	local data = services.DataService.get(player)
	if c == nil or data == nil then
		LobbyRequests.reply(player, "board", false, "loading")
		return
	end
	local week = if data.kills.weekId == Calendar.weekId(os.time()) then data.kills.week else 0
	local view = BoardCache.view(c, player.UserId, data.kills.total, week)
	Remotes.event("BoardView"):FireClient(player, {
		week = view.week,
		allTime = view.allTime,
		weekEnds = Calendar.weekEnds(Calendar.weekId(os.time())),
		empty = services.DataService.usingMemory(),
	})
end

function LeaderboardService.init(s: { [string]: any })
	services = s
end

function LeaderboardService.start()
	local memory = services.DataService.usingMemory()
	cache = BoardCache.new({
		allTime = if memory then nil else ordered("KillsAllTime"),
		week = if memory
			then nil
			else function(weekId: number): any?
				return ordered(`KillsWeek_{weekId}`)
			end,
		nameOf = nameOf,
		now = function(): number
			return os.time()
		end,
		warn = function(message: string)
			warn(message)
		end,
	}, Lobby.BOARD.stored, Lobby.BOARD.shown)
	Remotes.event("FetchBoard").OnServerEvent:Connect(fetch)
	task.spawn(function()
		while true do
			local c = cache
			if c then
				BoardCache.refresh(c, Calendar.weekId(os.time()))
			end
			task.wait(Lobby.BOARD.refreshSeconds)
		end
	end)
end

return LeaderboardService
