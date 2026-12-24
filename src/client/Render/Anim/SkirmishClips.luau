--!strict
--[[
	SkirmishClips (Jeremy Dec 24: "skirmishers may need a slight change (kneeling sometimes perhaps?)"):
	what each light infantryman in loose order is doing, from his own shots. Pure, so Lune tests it.
	- A few men fire each time the regiment does (RegimentView.LOOSE_EVERY). Each loads after his own
	  shot, on his feet, and is loaded for the last part of the wait until his turn comes round again.
	- About two loaded men in five go down on one knee to wait, aim and fire, others the next time.
	  They get up to load, and as soon as they walk.
]]

local SkirmishClips = {}

SkirmishClips.SHARE = 0.4 -- of the loaded men kneel
SkirmishClips.LOADED = 0.75 -- of the time between a man's shots he has loaded
SkirmishClips.DROP = 0.7 -- studs a kneeling man's musket is lower
SkirmishClips.DOWN, SkirmishClips.UP, SkirmishClips.WAIT = 0.7, 1.0, 3.0 -- seconds of the clips
SkirmishClips.AIM, SkirmishClips.FIRE = 0.7, 0.7

-- One man: his last shot, how many he fired, and since when he is down or getting up.
export type Man = { shotAt: number?, shots: number, down: number?, up: number? }

function SkirmishClips.new(): Man
	return { shots = 0 }
end

function SkirmishClips.shot(man: Man, now: number)
	man.shotAt = now
	man.shots += 1
end

-- Does this man take a knee before his next shot?
function SkirmishClips.kneels(slot: number, shots: number): boolean
	return (slot * 0.618034 + shots * 0.41) % 1 < SkirmishClips.SHARE
end

--[[
	His pose between shots, its clock and its length. `turn` is the seconds between two shots of the
	same man; `next` that his turn comes next and the regiment is about to fire.
]]
function SkirmishClips.pose(man: Man, now: number, turn: number, next: boolean): (string, number, number?)
	local at = man.shotAt
	if at then
		local loading = turn * SkirmishClips.LOADED
		if now - at < loading then
			return "reload", now - at, loading
		end
	end
	return if next then "present" else "stand", now, nil
end

--[[
	The kneeling clip and u for a halted man, or nil if he is on his feet. `aimSince`: when he began to
	aim; `fired`: seconds since his shot (pose "fire").
]]
function SkirmishClips.clip(
	man: Man,
	slot: number,
	pose: string,
	now: number,
	aimSince: number?,
	fired: number
): (string?, number)
	local loaded = pose == "stand" or pose == "present" or pose == "makeReady"
	if man.down == nil then
		if not loaded or man.up ~= nil or not SkirmishClips.kneels(slot, man.shots) then
			if man.up and now - man.up < SkirmishClips.UP then
				return "kneel_up", (now - man.up) / SkirmishClips.UP
			end
			man.up = nil
			return nil, 0
		end
		man.down = now
	end
	local down = man.down :: number
	if pose == "fire" then
		return "kneel_fire", math.clamp(fired / SkirmishClips.FIRE, 0, 1)
	elseif pose == "present" or pose == "makeReady" then
		return "kneel_aim", math.clamp((now - (aimSince or now)) / SkirmishClips.AIM, 0, 1)
	elseif loaded then
		local t = now - down
		if t < SkirmishClips.DOWN then
			return "kneel_down", t / SkirmishClips.DOWN
		end
		return "kneel_wait", (t % SkirmishClips.WAIT) / SkirmishClips.WAIT
	end
	man.down, man.up = nil, now
	return "kneel_up", 0
end

-- He walks, fights or is shot: on his feet at once (the clips blend).
function SkirmishClips.stand(man: Man)
	man.down, man.up = nil, nil
end

return SkirmishClips
