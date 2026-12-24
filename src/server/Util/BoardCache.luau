--!strict
--[[
	BoardCache (docs/lobby-panels.md "Leaderboard"): the kills boards over two OrderedDataStores, all
	time and this week (a store per week id, so a new week starts empty on Monday UTC). Pure: the stores,
	the name lookup and the clock are passed in (Lune specs use Util/MemoryDataStore).
	- submit: a player's totals, written at the end of a battle (once a battle per player). A total
	  only ever goes up: a lower one (an older copy of his profile) never replaces what is there.
	- refresh: reads the top `stored` of each board; LeaderboardService calls it every refreshSeconds.
	- view: the top `shown`, plus the player's own place if he is in the stored list, else his count.
	With no stores (no DataStore access) every board is empty and view still gives his own count.
]]

export type Row = { userId: number, name: string, kills: number }
export type Board = { rows: { Row }, at: number }
export type Deps = {
	allTime: any?, -- OrderedDataStore-like (UpdateAsync, GetSortedAsync)
	week: ((weekId: number) -> any?)?,
	nameOf: (userId: number) -> string,
	now: () -> number,
	warn: (message: string) -> (),
}
export type Cache = { deps: Deps, stored: number, shown: number, allTime: Board, week: Board, weekId: number }

local BoardCache = {}

function BoardCache.new(deps: Deps, stored: number, shown: number): Cache
	return {
		deps = deps,
		stored = stored,
		shown = shown,
		allTime = { rows = {}, at = -math.huge },
		week = { rows = {}, at = -math.huge },
		weekId = -1,
	}
end

local function weekStore(c: Cache, weekId: number): any?
	local f = c.deps.week
	return if f then f(weekId) else nil
end

-- Writes a player's totals. Returns true if every write went through.
function BoardCache.submit(c: Cache, userId: number, total: number, week: number, weekId: number): boolean
	local ok = true
	local key = tostring(userId)
	local stores = { { c.deps.allTime, total }, { weekStore(c, weekId), week } }
	for _, pair in stores do
		local store, value = pair[1], pair[2]
		if store and value > 0 then
			local fine, err = pcall(function()
				store:UpdateAsync(key, function(old: any): any
					local new = math.floor(value)
					if type(old) == "number" and old >= new then
						return nil -- nothing to write
					end
					return new
				end)
			end)
			if not fine then
				c.deps.warn(`[BoardCache] write {key}: {err}`)
				ok = false
			end
		end
	end
	return ok
end

local function read(c: Cache, store: any?): { Row }?
	if store == nil then
		return {}
	end
	local ok, result = pcall(function()
		local pages = store:GetSortedAsync(false, c.stored)
		return pages:GetCurrentPage()
	end)
	if not ok then
		c.deps.warn(`[BoardCache] read: {result}`)
		return nil
	end
	local rows: { Row } = {}
	for _, entry in result do
		local userId = tonumber(entry.key)
		if userId and type(entry.value) == "number" then
			table.insert(rows, { userId = userId, name = c.deps.nameOf(userId), kills = entry.value })
		end
	end
	return rows
end

-- Reads both boards (a failed read keeps the last good list).
function BoardCache.refresh(c: Cache, weekId: number)
	local now = c.deps.now()
	local all = read(c, c.deps.allTime)
	if all then
		c.allTime = { rows = all, at = now }
	end
	if weekId ~= c.weekId then
		c.week = { rows = {}, at = -math.huge } -- a new week: last week's list is gone
		c.weekId = weekId
	end
	local week = read(c, weekStore(c, weekId))
	if week then
		c.week = { rows = week, at = now }
	end
end

export type View = { top: { Row }, rank: number?, kills: number }

local function viewOf(c: Cache, board: Board, userId: number, own: number): View
	local top: { Row } = {}
	local rank: number? = nil
	for i, row in board.rows do
		if row.userId == userId then
			rank = i
		end
		if i <= c.shown then
			table.insert(top, row)
		end
	end
	return { top = top, rank = rank, kills = own }
end

-- What one player's panel shows. own: his totals from his profile (always the freshest).
function BoardCache.view(c: Cache, userId: number, ownTotal: number, ownWeek: number): { week: View, allTime: View }
	return {
		week = viewOf(c, c.week, userId, ownWeek),
		allTime = viewOf(c, c.allTime, userId, ownTotal),
	}
end

return BoardCache
