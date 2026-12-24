--!strict
--[[
	DataService (bible 5.2, docs/lobby-panels.md "Saving", docs/schema.md): one session-locked profile
	per player (Util/SessionStore over a DataStore, key Player_<UserId>), loaded on join, saved every
	AUTO_SAVE seconds, on leave and at shutdown (BindToClose, in parallel, 25 s cap).
	- No DataStore access (a local place file, or Studio with API access off): profiles live in memory
	  (Util/MemoryDataStore) for the session. Said once in the log; never throws.
	- Studio with API access on uses its own store ("Dev_" in front of the name), never the live one.
	- A load that fails in a live server: the player plays on a default copy that is never saved
	  (Player attribute ProfileReadOnly), so nothing stored is overwritten.
	Only the server's services change a profile, through DataService.update (it then sends the player
	his ProfileView and the Gold attribute). Other players never see anyone's profile.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Profile = require(ReplicatedStorage.Shared.Lobby.Profile)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MemoryDataStore = require(ServerScriptService.Server.Util.MemoryDataStore)
local SessionStore = require(ServerScriptService.Server.Util.SessionStore)

local DataService = {}

local SAVE = Lobby.SAVE

local manager: SessionStore.Manager? = nil
local memory = false
local sessions: { [Player]: SessionStore.Session } = {}
local loadedHooks: { (Player, any) -> () } = {}
local releasing: { [string]: number } = {} -- saves on leave still being written, by profile key
local dayOffset: { [Player]: number } = {} -- test tools only ("next login day"); never saved

local function jobId(): string
	return if game.JobId ~= "" then game.JobId else `studio-{math.random(1, 1e9)}`
end

-- Picks the store: the real one, Studio's own, or memory.
local function openStore(): any
	if game.PlaceId == 0 then
		warn("[DataService] This place has no place id (a local file): profiles are kept in memory, not saved.")
		return nil
	end
	local studio = RunService:IsStudio()
	local name = if studio then `Dev_{SAVE.storeName}` else SAVE.storeName
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(name)
	end)
	if not ok then
		warn(`[DataService] No DataStore access ({store}): profiles are kept in memory, not saved.`)
		return nil
	end
	if studio then
		-- Studio without "Enable Studio Access to API Services" errors on the first call.
		local probeOk, err = pcall(function()
			return (store :: any):GetAsync("probe")
		end)
		if not probeOk then
			warn(`[DataService] Studio has no DataStore access ({err}): profiles are kept in memory, not saved.`)
			return nil
		end
	end
	return store
end

-- Is the place using memory instead of a DataStore? (LeaderboardService follows it.)
function DataService.usingMemory(): boolean
	return memory
end

-- Today, as a UTC day number (with the player's test offset, if any).
function DataService.today(player: Player): number
	return Calendar.utcDay(os.time()) + (dayOffset[player] or 0)
end

function DataService.addTestDay(player: Player)
	dayOffset[player] = (dayOffset[player] or 0) + 1
end

-- A player's profile data, once loaded (nil before). Read only: change it with update.
function DataService.get(player: Player): any?
	local s = sessions[player]
	return if s then s.data else nil
end

function DataService.session(player: Player): SessionStore.Session?
	return sessions[player]
end

function DataService.sessionByUserId(userId: number): SessionStore.Session?
	local player = Players:GetPlayerByUserId(userId)
	return if player then sessions[player] else nil
end

-- Calls fn(player, data) for every profile loaded from now on, and for those already loaded.
function DataService.onLoaded(fn: (Player, any) -> ())
	table.insert(loadedHooks, fn)
	for player, s in sessions do
		task.spawn(fn, player, s.data)
	end
end

-- What the player's own panels show (bible 6.1 ProfileView: own data only).
function DataService.view(player: Player): { [string]: any }?
	local s = sessions[player]
	if s == nil then
		return nil
	end
	local data = s.data
	local owned = {}
	for id in data.owned do
		table.insert(owned, id)
	end
	table.sort(owned)
	local today = DataService.today(player)
	return {
		gold = data.gold,
		owned = owned,
		unit = data.unit,
		looks = data.looks,
		regiments = data.regiments,
		calendar = {
			day = data.calendar.day,
			canClaim = Calendar.canClaim(data.calendar, today),
			next = Calendar.nextDay(data.calendar),
		},
		kills = {
			total = data.kills.total,
			week = if data.kills.weekId == Calendar.weekId(os.time()) then data.kills.week else 0,
		},
		readOnly = s.readOnly,
		memory = memory,
		allOpen = Lobby.ALL_UNITS_OPEN,
		testTools = DataService.testTools(),
	}
end

-- The test panel's buttons work in Studio, or with Config/Economy TEST_TOOLS.
function DataService.testTools(): boolean
	return RunService:IsStudio() or Lobby.TEST_TOOLS
end

-- Sends the player his ProfileView and sets his Gold attribute (the top-right gold reads it).
function DataService.push(player: Player)
	local view = DataService.view(player)
	if view == nil then
		return
	end
	player:SetAttribute("Gold", view.gold)
	player:SetAttribute("UnitType", view.unit)
	Remotes.event("ProfileView"):FireClient(player, view)
end

-- The only way to change a profile: fn(data) changes it; the player is told. Returns false if his
-- profile isn't loaded. A read-only profile still changes in memory (he plays on), it just never saves.
function DataService.update(player: Player, fn: (data: any) -> ()): boolean
	local s = sessions[player]
	if s == nil then
		return false
	end
	fn(s.data)
	DataService.push(player)
	return true
end

-- Writes now (after a Robux purchase, at the end of a battle). Returns true if written.
function DataService.saveNow(session: SessionStore.Session): boolean
	if manager == nil then
		return false
	end
	return SessionStore.save(manager, session, false)
end

function DataService.save(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and DataService.saveNow(s)
end

local function load(player: Player)
	local m = manager
	if m == nil then
		return
	end
	local key = `Player_{player.UserId}`
	-- Back within a second or two: his last visit's save must land first, or it would write over this one.
	local giveUp = os.clock() + 25
	while releasing[key] and os.clock() < giveUp do
		task.wait(0.1)
	end
	if player.Parent == nil then
		return
	end
	local session, why = SessionStore.load(m, key)
	if player.Parent == nil then
		-- He left while it loaded: let go of the lock straight away.
		if session and session.active then
			SessionStore.save(m, session, true)
		end
		return
	end
	if session == nil then
		warn(`[DataService] Could not load {key} ({why}): {player.Name} plays on a copy that is not saved.`)
		session = {
			key = key,
			data = Profile.default(os.time()),
			active = false,
			readOnly = true,
			unsaved = {},
		}
	end
	local s = session :: SessionStore.Session
	if s.readOnly and why == "newer" then
		-- Data from a newer version: show defaults on top, never write (keeps the stored data whole).
		s.data = Profile.default(os.time())
	end
	sessions[player] = s
	player:SetAttribute("ProfileReadOnly", if s.readOnly then true else nil)
	player:SetAttribute("ProfileLoaded", true)
	DataService.push(player)
	for _, hook in loadedHooks do
		task.spawn(hook, player, s.data)
	end
end

local function release(player: Player)
	local s = sessions[player]
	sessions[player] = nil
	dayOffset[player] = nil
	local m = manager
	if s and m then
		s.data.lastSeen = os.time()
		releasing[s.key] = (releasing[s.key] or 0) + 1
		SessionStore.save(m, s, true)
		local left = releasing[s.key] - 1
		releasing[s.key] = if left > 0 then left else nil
	end
end

function DataService.init(_services: { [string]: any })
	local store = openStore()
	memory = store == nil
	manager = SessionStore.new({
		profile = Profile,
		store = store or MemoryDataStore.new(),
		jobId = jobId(),
		now = function(): number
			return os.time()
		end,
		wait = function(seconds: number)
			task.wait(seconds)
		end,
		warn = function(message: string)
			warn(message)
		end,
	}, {
		lockExpireSeconds = SAVE.lockExpireSeconds,
		loadAttempts = SAVE.loadAttempts,
		loadRetrySeconds = SAVE.loadRetrySeconds,
		callAttempts = SAVE.callAttempts,
	})
end

function DataService.start()
	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(load, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(load, player)
	end
	Players.PlayerRemoving:Connect(release)
	task.spawn(function()
		while true do
			task.wait(SAVE.autoSaveSeconds)
			local m = manager
			for _, s in sessions do
				if s.active and m then
					task.spawn(SessionStore.save, m, s, false)
				end
			end
		end
	end)
	game:BindToClose(function()
		local players = {}
		for player in sessions do
			table.insert(players, player)
		end
		for _, player in players do
			task.spawn(release, player)
		end
		-- Also waits for the saves of players who left just before (the last one out closes the server).
		local deadline = os.clock() + 25
		while next(releasing) ~= nil and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
