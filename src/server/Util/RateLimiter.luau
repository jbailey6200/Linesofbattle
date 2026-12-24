--!strict
--[[
	RateLimiter (bible 6.1, SE-5): per-player, per-remote sliding windows, after the skill's module
	(security-hardening.md). Pure: the caller passes the time and the key (a Player or a user id),
	so it is tested in Lune. A request over the limit is dropped and counts as a violation; enough
	violations inside the violation window ask the caller to kick. A violation is one burst
	over the limit: further drops inside the same window don't add to it.
	Order: 10 per 2.5 s; kick after 5 violations in 5 minutes.
]]

local RateLimiter = {}

export type Config = {
	maxRequests: number,
	windowSeconds: number,
	kickAfterViolations: number?,
	violationWindowSeconds: number?,
}

type Track = { times: { number }, violations: { number } }

export type Limiter = { config: Config, tracks: { [any]: Track } }

RateLimiter.ORDER = {
	maxRequests = 10,
	windowSeconds = 2.5,
	kickAfterViolations = 5,
	violationWindowSeconds = 300,
} :: Config

function RateLimiter.new(config: Config): Limiter
	return { config = config, tracks = {} }
end

local function prune(list: { number }, after: number): { number }
	local out: { number } = {}
	for _, t in list do
		if t > after then
			table.insert(out, t)
		end
	end
	return out
end

-- Returns (allowed, kick, first): first is true for the first request dropped in a burst, the one worth
-- answering.
function RateLimiter.check(limiter: Limiter, key: any, now: number): (boolean, boolean, boolean)
	local config = limiter.config
	local track = limiter.tracks[key]
	if track == nil then
		track = { times = {}, violations = {} }
		limiter.tracks[key] = track
	end
	track.times = prune(track.times, now - config.windowSeconds)
	if #track.times >= config.maxRequests then
		track.violations = prune(track.violations, now - (config.violationWindowSeconds or math.huge))
		-- One burst is one violation: drops inside the same window don't count again.
		local lastViolation = track.violations[#track.violations]
		local first = lastViolation == nil or now - lastViolation >= config.windowSeconds
		if first then
			table.insert(track.violations, now)
		end
		local kick = config.kickAfterViolations ~= nil and #track.violations >= config.kickAfterViolations
		return false, kick, first
	end
	table.insert(track.times, now)
	return true, false, false
end

function RateLimiter.forget(limiter: Limiter, key: any)
	limiter.tracks[key] = nil
end

return RateLimiter
