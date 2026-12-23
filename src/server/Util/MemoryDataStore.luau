--!strict
--[[
	MemoryDataStore: a DataStore and an OrderedDataStore that live in memory, with the same methods the
	game calls (UpdateAsync, GetAsync, SetAsync, RemoveAsync, GetSortedAsync). Used by DataService and
	LeaderboardService when the place has no DataStore access (a local file, or Studio with API access
	off): nothing is saved past the session. The Lune specs use it too, with `fail` to make the next
	calls error like a busy DataStore. Values are copied in and out, as a real store serializes them.
	Pure: no Roblox APIs.
]]

local MemoryDataStore = {}

local function deep(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[deep(k)] = deep(x)
	end
	return out
end

export type Store = {
	values: { [string]: any },
	failNext: number, -- this many next calls error
	calls: number,
	UpdateAsync: (self: Store, key: string, fn: (any) -> any) -> any,
	GetAsync: (self: Store, key: string) -> any,
	SetAsync: (self: Store, key: string, value: any) -> (),
	RemoveAsync: (self: Store, key: string) -> (),
	GetSortedAsync: (self: Store, ascending: boolean, pageSize: number) -> any,
}

local function tick(self: Store)
	self.calls += 1
	if self.failNext > 0 then
		self.failNext -= 1
		error("MemoryDataStore: simulated DataStore error")
	end
end

local Methods: { [string]: any } = {}

function Methods.UpdateAsync(self: Store, key: string, fn: (any) -> any): any
	tick(self)
	local new = fn(deep(self.values[key]))
	if new == nil then
		return nil -- the callback cancelled: nothing written
	end
	self.values[key] = deep(new)
	return deep(new)
end

function Methods.GetAsync(self: Store, key: string): any
	tick(self)
	return deep(self.values[key])
end

function Methods.SetAsync(self: Store, key: string, value: any)
	tick(self)
	self.values[key] = deep(value)
end

function Methods.RemoveAsync(self: Store, key: string)
	tick(self)
	self.values[key] = nil
end

-- OrderedDataStore: one page of { key, value }, highest first unless ascending.
function Methods.GetSortedAsync(self: Store, ascending: boolean, pageSize: number): any
	tick(self)
	local list: { { key: string, value: number } } = {}
	for k, v in self.values do
		if type(v) == "number" then
			table.insert(list, { key = k, value = v })
		end
	end
	table.sort(list, function(a: { key: string, value: number }, b: { key: string, value: number }): boolean
		if a.value == b.value then
			return a.key < b.key
		end
		if ascending then
			return a.value < b.value
		end
		return a.value > b.value
	end)
	local page = {}
	for i = 1, math.min(pageSize, #list) do
		page[i] = list[i]
	end
	return {
		GetCurrentPage = function(_self: any)
			return page
		end,
		IsFinished = true,
	}
end

function MemoryDataStore.new(): Store
	local store = { values = {}, failNext = 0, calls = 0 }
	for name, fn in Methods do
		(store :: any)[name] = fn
	end
	return store :: any
end

return MemoryDataStore
