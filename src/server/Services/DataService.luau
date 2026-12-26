--!strict
--[[
	DataService (bible 5.2, docs/lobby-panels.md "Saving", docs/schema.md): one session-locked profile
	per player (Util/SessionStore over a DataStore, key Player_<UserId>), loaded on join, saved every
	AUTO_SAVE seconds, on leave and at shutdown (BindToClose, in parallel, 25 s cap).
	- No DataStore access (a local place file, or Studio with API access off): profiles live in memory
	  (Util/MemoryDataStore) for the session. Said once in the log; never throws.
	- Studio with API access on uses its own store ("Dev_" in front of the name), never the live one.
	- A load that fails in a live server (another server's lock, a DataStore outage): the player gets an
	  empty stand-in that is never saved (Player attribute ProfileReadOnly, ProfileView readOnly and
	  loading), so nothing stored is overwritten. The server goes on trying while he is here, and swaps his
	  real profile in when it loads. Nothing can be bought, claimed or changed on a stand-in (refusal).
	- Ownership is always asked of DataService.owned: it adds what a tester has (Util/Tester).
	- Settings (Config/Settings): SetSetting saves one; all go on the player as Setting<Key> attributes.
	Only the server's services change a profile, through DataService.update (it then sends the player
	his ProfileView and the Gold attribute). Other players never see anyone's profile.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

ReplicatedStorage:WaitForChild("Shared", 10)
local Armoury = require(ReplicatedStorage.Shared.Lobby.Armoury)
local Calendar = require(ReplicatedStorage.Shared.Lobby.Calendar)
local BattleEnd = require(ReplicatedStorage.Shared.Lobby.BattleEnd)
local Catalog = require(ReplicatedStorage.Shared.Config.Catalog)
local Lobby = require(ReplicatedStorage.Shared.Config.Economy)
local Profile = require(ReplicatedStorage.Shared.Lobby.Profile)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Seen = require(ReplicatedStorage.Shared.Lobby.Seen)
local Settings = require(ReplicatedStorage.Shared.Config.Settings)
local Wardrobe = require(ReplicatedStorage.Shared.Lobby.Wardrobe)
local LobbyRequests = require(ServerScriptService.Server.Util.LobbyRequests)
local MemoryDataStore = require(ServerScriptService.Server.Util.MemoryDataStore)
local SessionStore = require(ServerScriptService.Server.Util.SessionStore)
local Tester = require(ServerScriptService.Server.Util.Tester)

local DataService = {}

local SAVE = Lobby.SAVE

local services: { [string]: any } = {}
local manager: SessionStore.Manager? = nil
local memory = false
local sessions: { [Player]: SessionStore.Session } = {}
local loadedHooks: { (Player, any) -> () } = {}
local releasing: { [string]: number } = {} -- saves on leave still being written, by profile key
local dayOffset: { [Player]: number } = {} -- test tools only ("next login day"); never saved
local groupRank: { [Player]: number } = {} -- only when a group owns the place

-- This server's id. Studio has no JobId: one of its own each session, so battle keys never repeat.
local JOB_ID = if game.JobId ~= "" then game.JobId else `studio-{os.time()}-{math.random(1, 1e9)}`

function DataService.jobId(): string
	return JOB_ID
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

-- Is he testing the game with everything open (Economy.TESTER_FREE)?
function DataService.isTester(player: Player): boolean
	return Tester.is(
		{
			on = Lobby.TESTER_FREE,
			studio = RunService:IsStudio(),
			ordinary = workspace:GetAttribute("DevOrdinary") == true,
			creatorType = if game.CreatorType == Enum.CreatorType.Group then "Group" else "User",
			creatorId = game.CreatorId,
		},
		player.UserId,
		function(): number
			return groupRank[player] or 0
		end
	)
end

-- Is that settled? Only a group's place has to ask Roblox first (his rank, while his save loads).
function DataService.testerKnown(player: Player): boolean
	return not Lobby.TESTER_FREE or game.CreatorType ~= Enum.CreatorType.Group or groupRank[player] ~= nil
end

-- What he may use: his own items, or everything for a tester. Every ownership check goes through this;
-- never write to it.
function DataService.owned(player: Player): { [string]: boolean }
	local s = sessions[player]
	return Tester.owned(DataService.isTester(player), if s then s.data.owned else {}, Catalog.ORDER)
end

-- His weapons and which regiments carry them (Lobby/Armoury): every tier of everything for a tester. Never write to it.
function DataService.stock(player: Player): Armoury.Stock
	local s = sessions[player]
	return {
		armoury = if s then s.data.armoury else {},
		looks = if s then s.data.looks else {},
		all = DataService.isTester(player),
	}
end

-- Why nothing may be bought, claimed or changed now ("loading", "readOnly"), or nil when it may.
function DataService.refusal(player: Player): string?
	local s = sessions[player]
	if s == nil or s.loading then
		return "loading"
	end
	return if s.readOnly then "readOnly" else nil
end

-- Calls fn(player, data) for every profile loaded from now on, and for those already loaded. Again for
-- the same player when his real profile takes a stand-in's place.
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
	local has = DataService.owned(player)
	local owned = {}
	for id in has do
		table.insert(owned, id)
	end
	table.sort(owned)
	local trials = {}
	for id, n in data.trials do
		if not has[id] then
			trials[id] = n
		end
	end
	local today = DataService.today(player)
	return {
		gold = data.gold,
		owned = owned,
		unit = services.ShopService.unitOf(player),
		looks = Wardrobe.all(data.looks, has, data.regiments, DataService.stock(player)),
		armoury = data.armoury,
		pity = data.pity,
		fresh = data.fresh,
		seen = data.seen,
		campaigns = data.campaigns,
		restricted = services.ArmouryService.restricted(player),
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
		tester = DataService.isTester(player),
		trials = trials,
		settings = DataService.settings(player),
		firstWinToday = BattleEnd.firstWinOpen(data, today),
		readOnly = s.readOnly,
		loading = s.loading == true,
		memory = memory,
		allOpen = Lobby.ALL_UNITS_OPEN,
		testTools = DataService.testTools(),
	}
end

-- Every setting with his value, or its default.
function DataService.settings(player: Player): { [string]: any }
	local s = sessions[player]
	local out = {}
	for _, def in Settings.LIST do
		local mine = if s then s.data.settings[def.key] else nil
		out[def.key] = if mine == nil then def.default else mine
	end
	return out
end

local function publishSettings(player: Player)
	for key, value in DataService.settings(player) do
		player:SetAttribute(Settings.ATTRIBUTE .. key, value)
	end
end

local function setSetting(player: Player, key: any, value: any)
	if not LobbyRequests.allow(player, "setting") then
		return
	end
	local clean = Settings.clean(key, value)
	if clean == nil then
		LobbyRequests.reply(player, "setting", false, "setting")
		return
	end
	-- (On a stand-in it holds for this visit only.)
	local ok = DataService.update(player, function(data: any)
		data.settings[key] = clean
	end)
	publishSettings(player)
	LobbyRequests.reply(player, "setting", ok, if ok then nil else "loading", key)
end

-- He has looked at these (Lobby/Seen): no "!" on them next time. Nothing to tell him: his screen knows.
local function look(player: Player, ids: any)
	if LobbyRequests.allow(player, "seen") then
		DataService.note(player, function(data: any)
			Seen.look(data, ids)
		end)
	end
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

-- A change he needn't be told about (no ProfileView).
function DataService.note(player: Player, fn: (data: any) -> ())
	local s = sessions[player]
	if s then
		fn(s.data)
	end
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

-- The last write, letting go of the lock. A quick rejoin waits for it (releasing).
local function letGo(m: SessionStore.Manager, s: SessionStore.Session)
	releasing[s.key] = (releasing[s.key] or 0) + 1
	SessionStore.save(m, s, true)
	local left = releasing[s.key] - 1
	releasing[s.key] = if left > 0 then left else nil
end

-- His profile, or a stand-in for it, is here: everyone who waits for it is told.
local function install(player: Player, s: SessionStore.Session)
	sessions[player] = s
	player:SetAttribute("ProfileReadOnly", if s.readOnly then true else nil)
	player:SetAttribute("ProfileLoaded", true)
	publishSettings(player)
	DataService.push(player)
	for _, hook in loadedHooks do
		task.spawn(hook, player, s.data)
	end
end

-- Data from a newer version of the game: defaults on top, never written (the stored data stays whole).
local function newer(s: SessionStore.Session): SessionStore.Session
	s.data = Profile.default(os.time())
	return s
end

-- One more try every few seconds until his profile loads or he leaves (the server that held it has let
-- go, its lock has run out, or the DataStore is back).
local function keepTrying(player: Player, m: SessionStore.Manager, key: string)
	while true do
		local inCamp = services.ShopService.inCamp(player)
		task.wait(if inCamp then SAVE.campRetrySeconds else SAVE.battleRetrySeconds)
		if player.Parent == nil then
			return
		end
		local session, why = SessionStore.load(m, key, 1)
		if session then
			if player.Parent == nil then
				letGo(m, session)
				return
			end
			print(`[DataService] {key} loaded at last.`)
			install(player, if why == "newer" then newer(session) else session)
			return
		end
	end
end

local function load(player: Player)
	local m = manager
	if m == nil then
		return
	end
	local key = `Player_{player.UserId}`
	if Lobby.TESTER_FREE and game.CreatorType == Enum.CreatorType.Group and game.CreatorId > 0 then
		local ok, rank = pcall(function(): number
			return player:GetRankInGroupAsync(game.CreatorId)
		end)
		groupRank[player] = if ok and type(rank) == "number" then rank else 0
	end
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
		if session then
			letGo(m, session)
		end
		return
	end
	if session == nil then
		warn(`[DataService] Could not load {key} ({why}): {player.Name} plays on a stand-in while I keep trying.`)
		install(player, {
			key = key,
			data = Profile.default(os.time()),
			active = false,
			readOnly = true,
			loading = true,
			unsaved = {},
		})
		services.TelemetryService.custom(player, "Load failed", { why })
		keepTrying(player, m, key)
		return
	end
	install(player, if why == "newer" then newer(session) else session)
end

local function release(player: Player)
	local s = sessions[player]
	sessions[player] = nil
	dayOffset[player] = nil
	groupRank[player] = nil
	local m = manager
	if s and m then
		s.data.lastSeen = os.time()
		letGo(m, s)
	end
end

function DataService.init(s: { [string]: any })
	services = s
	local store = openStore()
	memory = store == nil
	manager = SessionStore.new({
		profile = Profile,
		store = store or MemoryDataStore.new(),
		jobId = JOB_ID,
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
	Remotes.event("SetSetting").OnServerEvent:Connect(setSetting)
	Remotes.event("Seen").OnServerEvent:Connect(look)
	if RunService:IsStudio() then
		workspace:GetAttributeChangedSignal("DevOrdinary"):Connect(function()
			for player in sessions do
				DataService.push(player)
			end
		end)
	end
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
