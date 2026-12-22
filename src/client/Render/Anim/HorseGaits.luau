--!strict
--[[
	HorseGaits (cavalry step 2, Dec 22): the horse's own clips (idle, walk, trot, canter, gallop from
	the pack's KeyframeSequences) played by our pose code, not Roblox's animator.
	- Each clip becomes one track per joint (a joint is named by its Motor6D's Part1): the keyframe
	  times it is posed at and its pose there. Keyframes are sparse; a joint eases between its own.
	- The gait comes from the horse's real speed, with a little hysteresis, and each clip plays at
	  the rate that carries the horse its stride per cycle, so hooves don't slide.
	- Changing gait blends over BLEND seconds. Each horse starts at its own point of the cycle.
	Pure apart from reading the clips (Lune tests the sampling and the gait choice).
]]

local HorseGaits = {}

export type Track = { times: { number }, poses: { CFrame } }
export type Clip = { length: number, tracks: { [string]: Track }, stride: number }

HorseGaits.ORDER = { "idle", "walk", "trot", "canter", "gallop" }
-- Speeds (studs/s, at the horse's drawn scale) where each gait starts; hysteresis of HYST on the way down.
HorseGaits.FROM = { idle = 0, walk = 0.6, trot = 6.5, canter = 11, gallop = 15.5 } :: { [string]: number }
HorseGaits.HYST = 0.8
HorseGaits.BLEND = 0.3
-- Studs covered per cycle at 0.75 scale, from each clip's hoof travel (fallback; Horses measures).
HorseGaits.STRIDE = { idle = 1, walk = 3.6, trot = 5.4, canter = 8.5, gallop = 12 } :: { [string]: number }

-- Reads a KeyframeSequence into tracks (Pose CFrames, translations scaled).
function HorseGaits.read(seq: KeyframeSequence, scale: number): Clip
	local tracks: { [string]: Track } = {}
	local length = 0
	local frames = seq:GetKeyframes()
	table.sort(frames, function(a: Instance, b: Instance): boolean
		return (a :: Keyframe).Time < (b :: Keyframe).Time
	end)
	for _, k in frames do
		local kf = k :: Keyframe
		length = math.max(length, kf.Time)
		for _, pose in kf:GetDescendants() do
			if pose:IsA("Pose") then
				local name = pose.Name
				local track = tracks[name]
				if track == nil then
					track = { times = {}, poses = {} }
					tracks[name] = track
				end
				local cf = pose.CFrame
				table.insert(track.times, kf.Time)
				table.insert(track.poses, cf - cf.Position + cf.Position * scale)
			end
		end
	end
	return { length = math.max(length, 0.05), tracks = tracks, stride = 0 }
end

-- A joint's pose at time t (seconds into a looping clip): eases between its two keyframes.
function HorseGaits.sample(clip: Clip, name: string, t: number): CFrame?
	local track = clip.tracks[name]
	if track == nil then
		return nil
	end
	local times, poses = track.times, track.poses
	local n = #times
	if n == 1 then
		return poses[1]
	end
	t = t % clip.length
	for i = 1, n do
		if times[i] > t then
			if i == 1 then
				-- before the first key: from the last (wrapping round the loop)
				local span = times[1] + clip.length - times[n]
				local u = if span > 0 then (t + clip.length - times[n]) / span else 0
				return poses[n]:Lerp(poses[1], HorseGaits.ease(u))
			end
			local span = times[i] - times[i - 1]
			local u = if span > 0 then (t - times[i - 1]) / span else 0
			return poses[i - 1]:Lerp(poses[i], HorseGaits.ease(u))
		end
	end
	local span = times[1] + clip.length - times[n]
	local u = if span > 0 then (t - times[n]) / span else 0
	return poses[n]:Lerp(poses[1], HorseGaits.ease(u))
end

function HorseGaits.ease(u: number): number
	return u * u * (3 - 2 * u) -- smooth in and out, as the clips' default easing
end

-- The gait for a speed, given the one it is in now (hysteresis: it drops a gait HYST below).
function HorseGaits.gait(speed: number, current: string): string
	local best = "idle"
	for _, g in HorseGaits.ORDER do
		local from = HorseGaits.FROM[g]
		local idx = table.find(HorseGaits.ORDER, g) :: number
		local cur = table.find(HorseGaits.ORDER, current) or 1
		local threshold = if idx <= cur then from - HorseGaits.HYST else from
		if speed >= math.max(threshold, 0) then
			best = g
		end
	end
	return best
end

-- How fast a clip plays (cycles per second of its own length) to cover `speed` studs/s.
function HorseGaits.rate(clip: Clip, gait: string, speed: number): number
	if gait == "idle" then
		return 1
	end
	local stride = if clip.stride > 0 then clip.stride else HorseGaits.STRIDE[gait]
	-- one cycle = clip.length seconds of clip time and `stride` studs on the ground
	return math.clamp(speed * clip.length / stride, 0.3, 3)
end

return HorseGaits
