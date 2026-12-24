--!strict
--[[
	SessionStore (bible 5.2, SE-1, datastore-persistence.md "Session Locking"): session-locked player
	profiles over a DataStore, written only with UpdateAsync. Pure: the store, the clock, the wait
	and this server's id are passed in, so the Lune specs run it against Util/MemoryDataStore.

	Each key holds { data = <Lobby/Profile data>, lock = { job = <server JobId>, at = <unix time> } }.
	- load: takes the lock unless another server holds a fresh one (younger than lockExpireSeconds); then
	  it waits and tries again (that server saves on leave and lets go). The data is migrated and
	  repaired (Profile.migrate). Data from a newer game version is never written over.
	- save: writes only while this server still holds the lock (else the session is lost and never
	  writes again); release = let go of the lock (on leave and at shutdown).
	- Every DataStore call is retried a few times with a growing wait.
	If a load fails the caller gets nil and the reason; DataService then lets the player play on a
	read-only stand-in that is never saved, and goes on trying (docs/lobby-panels.md "Saving").
]]

-- Profile is passed in (deps.profile = Shared/Lobby/Profile): this module stays server-only and still
-- runs in Lune, where it can't reach ReplicatedStorage.
export type Deps = {
	profile: any, -- Shared/Lobby/Profile: migrate(raw, now) -> (data, ok), valid(data) -> boolean
	store: any, -- DataStore-like: UpdateAsync(key, fn)
	jobId: string,
	now: () -> number,
	wait: (seconds: number) -> (),
	warn: (message: string) -> (),
}

export type Config = {
	lockExpireSeconds: number,
	loadAttempts: number,
	loadRetrySeconds: number,
	callAttempts: number,
}

export type Session = {
	key: string,
	data: any, -- Shared/Lobby/Profile data
	active: boolean, -- holds the lock and may write
	readOnly: boolean, -- never written (a failed load, or data from a newer version)
	unsaved: { [string]: boolean }, -- receipts granted but not yet written (Util/Receipts)
	fresh: boolean?, -- nothing was stored: this load made the profile
	loading: boolean?, -- a stand-in while DataService goes on trying to load the real one (readOnly too)
}

export type Manager = { deps: Deps, config: Config }

local SessionStore = {}

function SessionStore.new(deps: Deps, config: Config): Manager
	return { deps = deps, config = config }
end

-- One DataStore call with retries. Returns (ok, result or error).
local function call(m: Manager, fn: () -> any): (boolean, any)
	local lastErr: any = nil
	for attempt = 1, m.config.callAttempts do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < m.config.callAttempts then
			m.deps.wait(attempt)
		end
	end
	return false, lastErr
end

-- The stored record, whatever shape it is in (nothing yet, an old bare profile, or { data, lock }).
local function record(old: any): { data: any, lock: any }
	if type(old) ~= "table" then
		return { data = nil, lock = nil }
	end
	if old.data == nil and old.dataVersion ~= nil then
		return { data = old, lock = nil } -- an early save without the lock wrapper
	end
	return { data = old.data, lock = old.lock }
end

-- Loads and locks a profile. Returns (session, "ok") or (nil, "locked" | "error" | "newer").
-- A "newer" result also returns a read-only session holding that data untouched.
-- attempts: how many tries (default: the config's).
function SessionStore.load(m: Manager, key: string, attempts: number?): (Session?, string)
	local deps, config = m.deps, m.config
	local tries = attempts or config.loadAttempts
	local reason = "error"
	for attempt = 1, tries do
		local outcome = "error"
		local loaded: any = nil
		local newer: any = nil
		local fresh = false
		local ok, err = call(m, function()
			return deps.store:UpdateAsync(key, function(old: any): any
				local rec = record(old)
				local now = deps.now()
				local lock = rec.lock
				if
					type(lock) == "table"
					and lock.job ~= deps.jobId
					and type(lock.at) == "number"
					and now - lock.at < config.lockExpireSeconds
				then
					outcome = "locked"
					return nil
				end
				local data, fine = deps.profile.migrate(rec.data, now)
				if not fine then
					outcome, newer = "newer", rec.data
					return nil
				end
				data.lastSeen = now
				fresh = rec.data == nil
				outcome, loaded = "ok", data
				return { data = data, lock = { job = deps.jobId, at = now } }
			end)
		end)
		if not ok then
			deps.warn(`[SessionStore] load {key}: {err}`)
			outcome = "error"
		end
		if outcome == "ok" and loaded then
			return { key = key, data = loaded, active = true, readOnly = false, unsaved = {}, fresh = fresh }, "ok"
		elseif outcome == "newer" then
			deps.warn(`[SessionStore] {key} was saved by a newer version: playing read-only`)
			return { key = key, data = newer, active = false, readOnly = true, unsaved = {} }, "newer"
		end
		reason = outcome
		if attempt < tries then
			deps.wait(config.loadRetrySeconds)
		end
	end
	return nil, reason
end

-- Writes the session (and lets go of the lock if release). Returns true if written.
function SessionStore.save(m: Manager, session: Session, release: boolean): boolean
	local deps = m.deps
	if session.readOnly or not session.active then
		return false
	end
	if not deps.profile.valid(session.data) then
		deps.warn(`[SessionStore] {session.key}: data failed the check, not saved`)
		return false
	end
	local outcome = "error"
	local ok, err = call(m, function()
		return deps.store:UpdateAsync(session.key, function(old: any): any
			local rec = record(old)
			local lock = rec.lock
			if type(lock) ~= "table" or lock.job ~= deps.jobId then
				outcome = "lost"
				return nil
			end
			outcome = "ok"
			return { data = session.data, lock = if release then nil else { job = deps.jobId, at = deps.now() } }
		end)
	end)
	if not ok then
		deps.warn(`[SessionStore] save {session.key}: {err}`)
		return false
	end
	if outcome == "lost" then
		deps.warn(`[SessionStore] {session.key}: another server holds this profile now; this copy stops saving`)
		session.active = false
		return false
	end
	if release then
		session.active = false
	end
	return outcome == "ok"
end

return SessionStore
