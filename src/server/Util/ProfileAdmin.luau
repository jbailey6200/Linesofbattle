--!strict
--[[
	ProfileAdmin: erase or restore one player's saved data by user id, for a data request (docs/schema.md
	"Data requests"). For the server console only: no remote reaches it and no other module uses it.

		local Admin = require(game.ServerScriptService.Server.Util.ProfileAdmin)
		print(Admin.open().erase(12345678))
		print(Admin.open().versions(12345678))            -- the backups Roblox keeps, newest first
		print(Admin.open().restore(12345678, "<version>"))

	Each returns true, or false and why. "inUse": a server holds the profile (he is playing, or a server
	crashed within SAVE.lockExpireSeconds); ask him to leave and try again, or it would be written back.
	The rules are pure (ProfileAdmin.new with the stores passed in), so the Lune specs run them.
]]

export type Deps = {
	store: any, -- the profiles
	boards: { any }, -- every kills board
	jobLive: (lock: any) -> boolean, -- does a server hold this lock now?
}

local ProfileAdmin = {}

local function key(userId: any): string
	assert(type(userId) == "number" and userId == math.floor(userId), "user id: a whole number")
	return `Player_{userId}`
end

function ProfileAdmin.new(deps: Deps)
	local function free(userId: number): (boolean, string?)
		local ok, old = pcall(function()
			return deps.store:GetAsync(key(userId))
		end)
		if not ok then
			return false, tostring(old)
		end
		if type(old) == "table" and deps.jobLive(old.lock) then
			return false, "inUse"
		end
		return true, nil
	end

	local admin = {}

	-- Removes his profile and his rows on the kills boards.
	function admin.erase(userId: number): (boolean, string?)
		local fine, why = free(userId)
		if not fine then
			return false, why
		end
		local ok, err = pcall(function()
			deps.store:RemoveAsync(key(userId))
			for _, board in deps.boards do
				board:RemoveAsync(tostring(userId))
			end
		end)
		return ok, if ok then nil else tostring(err)
	end

	-- The versions Roblox still has of his profile: { "<version>  <time>" }, newest first.
	function admin.versions(userId: number): { string }
		local out = {}
		local pages = deps.store:ListVersionsAsync(key(userId), Enum.SortDirection.Descending)
		for _, v in pages:GetCurrentPage() do
			table.insert(out, `{v.Version}  {DateTime.fromUnixTimestampMillis(v.CreatedTime):ToIsoDate()}`)
		end
		return out
	end

	-- Puts one of those versions back as it was (it is migrated when he next joins).
	function admin.restore(userId: number, version: string): (boolean, string?)
		local got, old = pcall(function()
			return (deps.store:GetVersionAsync(key(userId), version))
		end)
		if not got or type(old) ~= "table" then
			return false, if got then "noVersion" else tostring(old)
		end
		local why: string? = nil
		local ok, err = pcall(function()
			deps.store:UpdateAsync(key(userId), function(now: any): any
				if type(now) == "table" and deps.jobLive(now.lock) then
					why = "inUse"
					return nil
				end
				why = nil
				return { data = if old.data ~= nil then old.data else old, lock = nil }
			end)
		end)
		if not ok then
			return false, tostring(err)
		end
		return why == nil, why
	end

	return admin
end

-- The first week the kills board ran (Lobby/Calendar.weekId): Monday 21 December 2026.
ProfileAdmin.FIRST_WEEK = 2973

-- This place's own stores, as DataService and LeaderboardService open them.
function ProfileAdmin.open()
	local DataStoreService = game:GetService("DataStoreService")
	local sharedCode: any = game:GetService("ReplicatedStorage"):WaitForChild("Shared", 10)
	local Calendar = require(sharedCode.Lobby.Calendar) :: any
	local Economy = require(sharedCode.Config.Economy) :: any
	local prefix = if game:GetService("RunService"):IsStudio() then "Dev_" else ""
	local boards = { DataStoreService:GetOrderedDataStore(`{prefix}KillsAllTime`) }
	for week = ProfileAdmin.FIRST_WEEK, Calendar.weekId(os.time()) do
		table.insert(boards, DataStoreService:GetOrderedDataStore(`{prefix}KillsWeek_{week}`))
	end
	return ProfileAdmin.new({
		store = DataStoreService:GetDataStore(prefix .. Economy.SAVE.storeName),
		boards = boards,
		jobLive = function(lock: any): boolean
			return type(lock) == "table"
				and type(lock.at) == "number"
				and os.time() - lock.at < Economy.SAVE.lockExpireSeconds
		end,
	})
end

return ProfileAdmin
