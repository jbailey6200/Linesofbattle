--!strict
--[[
	SoundRules: what plays, how often and how much of it, as plain numbers (Lune tests it). SoundPlayer
	and BattleSound do the playing.
]]

local SoundRules = {}

-- How many sounds may play at once (loops are apart, a handful at most).
SoundRules.VOICES_PC, SoundRules.VOICES_PHONE = 28, 14
SoundRules.PHONE_SHARE = 0.6 -- a phone gets this share of each sound's own `max`
SoundRules.STEAL_AFTER = 0.7 -- seconds a sound is left alone before a newer one may cut its tail

export type Voice = { name: string, rank: number, at: number, till: number }

-- At most how many of one sound at once on this device.
function SoundRules.most(max: number, phone: boolean): number
	return if phone then math.max(1, math.ceil(max * SoundRules.PHONE_SHARE)) else max
end

--[[
	The voice a new sound gets (an index in `voices`), or nil: it isn't played. A voice is free past its
	`till`. Too many of the same sound: the oldest gives way once its attack is over. No voice free: the
	oldest one of the lowest rank does, never one of a higher rank.
]]
function SoundRules.pick(voices: { Voice }, name: string, most: number, rank: number, now: number): number?
	local free: number? = nil
	local same, oldest = 0, nil :: number?
	local weakest: number? = nil
	for i, v in voices do
		if now >= v.till then
			free = free or i
			continue
		end
		if v.name == name then
			same += 1
			if oldest == nil or v.at < voices[oldest].at then
				oldest = i
			end
		end
		if v.rank <= rank and now - v.at >= SoundRules.STEAL_AFTER then
			local w = weakest and voices[weakest]
			if w == nil or v.rank < w.rank or (v.rank == w.rank and v.at < w.at) then
				weakest = i
			end
		end
	end
	if same >= most then
		return if oldest and now - voices[oldest].at >= SoundRules.STEAL_AFTER then oldest else nil
	end
	return free or weakest
end

-- A volume setting (0 to 1) as a sound group's volume; anything else is the default.
function SoundRules.groupVolume(raw: any, default: number): number
	return if type(raw) == "number" and raw == raw then math.clamp(raw, 0, 1) else default
end

-- Cracks to play for a volley of this many men: one for one aimed shot, up to 6 (4 on a phone).
function SoundRules.cracks(men: number, phone: boolean): number
	local n = if men <= 1
		then 1
		elseif men <= 4 then 2
		elseif men <= 9 then 3
		elseif men <= 16 then 4
		elseif men <= 26 then 5
		else 6
	return if phone then math.min(n, 4) else n
end

-- When crack `k` of `n` goes off, in seconds: they spread over the rolling volley's second. roll: 0 to 1.
function SoundRules.crackAt(k: number, n: number, roll: number): number
	if n <= 1 then
		return roll * 0.05
	end
	return (k - 1) * (0.85 / (n - 1)) + roll * 0.1
end

-- Near, mid or far, by the distance from the camera (musketNear, cannonFar, ...). A pistol past 150
-- studs is a musket. A canister shot and a mortar are their own sound till far off.
function SoundRules.band(kind: string, distance: number): string
	if kind == "pistol" and distance >= 150 then
		kind = "musket"
	elseif kind == "canister" or kind == "mortar" or kind == "bombBurst" then
		return if distance < 400 then kind else "cannonFar"
	end
	return kind .. (if distance < 150 then "Near" elseif distance < 400 then "Mid" else "Far")
end

--[[
	Where the player's ears are, as a share of the way from the camera to the ground it looks at. The
	overhead view stands up to 280 studs high, out of reach of everything but muskets, so from above
	the ears hang EARS studs over the field. height: the camera's, over the ground; down: how steeply
	it looks (0 level, 1 straight down).
]]
SoundRules.EARS = 70
function SoundRules.ears(height: number, down: number): number
	if height <= SoundRules.EARS or down < 0.3 then
		return 0
	end
	return 1 - SoundRules.EARS / height
end

-- ── Hand to hand ──

-- What a blow sounds like. roll: 0 to 1.
function SoundRules.blow(mounted: boolean, roll: number): string
	if mounted then
		return "steel"
	end
	return if roll < 0.45 then "steel" elseif roll < 0.75 then "thrust" else "butt"
end

-- Seconds to the next blow heard, with this many men fighting: uneven on purpose, never a beat.
function SoundRules.blowGap(fighting: number, roll: number, phone: boolean): number
	local crowd = math.clamp(fighting / 40, 0, 1)
	local least = 0.35 - 0.25 * crowd
	local spread = 0.9 - 0.55 * crowd
	return (least + spread * roll * roll) * (if phone then 1.5 else 1)
end

-- ── The horse ──

-- The gait's loop for a speed in studs/s (HorseGaits.FROM), or nil at the halt.
function SoundRules.hoof(speed: number): string?
	if speed < 0.6 then
		return nil
	end
	return if speed < 6.5 then "hoofWalk" elseif speed < 11 then "hoofTrot" else "hoofGallop"
end

-- Seconds to the next single hoof beat, while that gait has no loop.
function SoundRules.beatGap(gait: string, roll: number): number
	local every = if gait == "hoofWalk" then 0.34 elseif gait == "hoofTrot" then 0.2 else 0.12
	return every * (0.7 + 0.6 * roll)
end

-- ── The guns' crews ──

-- Seconds after its shot when a gun's crew is heard loading: the round going in, then the rammer.
local WORK = { { 4, "gunLoad" }, { 6.5, "gunRam" }, { 7.3, "gunRam" }, { 8.4, "gunRam" } }

-- What is heard of the loading when the time since the shot goes from `before` to `since`, or nil.
function SoundRules.gunWork(before: number, since: number): string?
	for _, w in WORK do
		if before < (w[1] :: number) and since >= (w[1] :: number) then
			return w[2] :: string
		end
	end
	return nil
end

-- ── Orders ──

local CALLED = { Halt = true, Formation = true, Follow = true, Stakes = true }
local SELF_EVIDENT = { Charge = true, FireNow = true, Target = true } -- these are heard for themselves

-- My order's sound: the drum or the bugle at my regiment, a tap ("uiOrder") for a small one, or nil.
function SoundRules.call(kind: string, role: string?): string?
	if SELF_EVIDENT[kind] then
		return nil
	elseif CALLED[kind] then
		return if role == "Cavalry" or role == "Light" then "callBugle" else "callDrum"
	end
	return "uiOrder"
end

-- ── The match ──

-- The second to tick (5 to 1) when the clock goes from `before` to `left` seconds, or nil.
SoundRules.TICKS = 5
function SoundRules.tick(before: number?, left: number): number?
	local n = math.ceil(left)
	if before == nil or n < 1 or n > SoundRules.TICKS or math.ceil(before) == n then
		return nil
	end
	-- A clock set forward or back isn't a second passing.
	return if before > left and before - left < 2 then n else nil
end

--[[
	What a point's banner did since the last look: whose cloth (0 nobody) and how high (0 to 1), for a
	player on side `mine`. Returns the sounds: flagUp / flagDown at the pole as it starts to move, and
	pointTaken (ours reached the top) or pointLost (ours came off the pole).
]]
SoundRules.FLAG_STEP = 0.03 -- of the pole: less is the server's small corrections, not a new direction
export type Flag = { side: number, up: number, going: number }
function SoundRules.flag(f: Flag, side: number, up: number, mine: number): { string }
	local out: { string } = {}
	if side ~= f.side then
		if f.side == mine then
			table.insert(out, "pointLost")
		end
		f.side, f.up, f.going = side, 0, 0
	end
	if side == 0 then
		return out
	end
	local step = up - f.up
	local top = up >= 1 and f.up < 1
	if math.abs(step) < SoundRules.FLAG_STEP and not top then
		return out
	end
	local going = if step > 0 then 1 else -1
	if going ~= f.going then
		table.insert(out, if going > 0 then "flagUp" else "flagDown")
	end
	if top and side == mine then
		table.insert(out, "pointTaken")
	end
	f.up, f.going = up, going
	return out
end

-- "victory", "defeat", or nil (a draw, or the player took no side).
function SoundRules.result(winner: any, mine: number?): string?
	if type(winner) ~= "number" or winner == 0 or mine == nil then
		return nil
	end
	return if winner == mine then "victory" else "defeat"
end

return SoundRules
